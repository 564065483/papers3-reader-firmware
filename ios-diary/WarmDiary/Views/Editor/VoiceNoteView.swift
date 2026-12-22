import SwiftUI

struct VoiceResult {
    var fileName: String
    var duration: TimeInterval
    var transcript: String
    var summary: SummaryResult
}

/// 录音 → 本机转文字 → 总结 → 确认保存。
struct VoiceNoteView: View {
    var onSave: (VoiceResult) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AudioPlayer.self) private var player

    private enum Phase { case idle, recording, working, review, denied }

    @State private var phase: Phase = .idle
    @State private var recorder = AudioRecorder()
    @State private var transcriber = Transcriber()
    @State private var fileName = ""
    @State private var duration: TimeInterval = 0
    @State private var transcript = ""
    @State private var summary = SummaryResult.empty
    @State private var usedAI = false
    @State private var notice: String?
    @State private var showTranscript = false
    @State private var saved = false
    @State private var locale = Settings.speechLocale

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 0)
            switch phase {
            case .idle: idle
            case .recording: recording
            case .working: working
            case .review: review
            case .denied: denied
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(Theme.cream.ignoresSafeArea())
        .foregroundStyle(Theme.cocoa)
        .interactiveDismissDisabled(phase != .idle && phase != .denied)
        .onDisappear(perform: cleanUp)
        #if DEBUG
        .task {
            guard Demo.screen == "review" else { return }
            transcript = Demo.transcript
            duration = 42
            await runSummary()
            phase = .review
        }
        #endif
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: { RoundIcon(systemName: "xmark", color: Theme.paper, size: 40) }
                .buttonStyle(BouncyButtonStyle())
                .accessibilityLabel("关闭")
            Spacer()
            if phase == .idle {
                Menu {
                    Picker("", selection: $locale) {
                        ForEach(Transcriber.languages, id: \.id) { Text($0.name).tag($0.id) }
                    }
                } label: {
                    Chip(text: Transcriber.languages.first { $0.id == locale }?.name ?? locale, color: Theme.butter)
                }
                .onChange(of: locale) { _, v in Settings.speechLocale = v }
            }
        }
    }

    // MARK: 各阶段

    private var idle: some View {
        VStack(spacing: 36) {
            BearMascot(size: 130)
            Button(action: startRecording) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(Theme.cocoa)
                    .frame(width: 120, height: 120)
                    .background(Circle().fill(Theme.pink))
                    .overlay(Circle().stroke(Theme.cocoa, lineWidth: 3))
                    .background(Circle().fill(Theme.cocoa).offset(y: 6))
            }
            .buttonStyle(BouncyButtonStyle())
            .accessibilityLabel("开始录音")
        }
    }

    private var recording: some View {
        VStack(spacing: 30) {
            WaveBars(levels: recorder.levels, color: Theme.pink, count: 32)
                .frame(height: 110)
                .padding(.horizontal, 8)
            Text(formatDuration(recorder.elapsed))
                .font(Theme.font(48, .heavy).monospacedDigit())
            Button(action: stopRecording) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.cocoa)
                    .frame(width: 38, height: 38)
                    .frame(width: 110, height: 110)
                    .background(Circle().fill(Theme.pink))
                    .overlay(Circle().stroke(Theme.cocoa, lineWidth: 3))
                    .background(Circle().fill(Theme.cocoa).offset(y: 6))
            }
            .buttonStyle(BouncyButtonStyle())
            .accessibilityLabel("停止录音")
        }
    }

    private var working: some View {
        VStack(spacing: 24) {
            BearMascot(size: 130)
            ThinkingDots()
        }
    }

    private var denied: some View {
        VStack(spacing: 24) {
            Image(systemName: "mic.slash.fill")
                .font(.system(size: 60, weight: .bold))
                .foregroundStyle(Theme.cocoaSoft)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                RoundIcon(systemName: "gearshape.fill", color: Theme.butter, size: 60)
            }
            .buttonStyle(BouncyButtonStyle())
            .accessibilityLabel("打开设置")
        }
    }

    private var review: some View {
        VStack(spacing: 16) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 回放
                    HStack(spacing: 12) {
                        Button { player.toggle(fileName) } label: {
                            RoundIcon(systemName: player.playingName == fileName ? "pause.fill" : "play.fill", color: Theme.pink, size: 50)
                        }
                        .buttonStyle(BouncyButtonStyle())
                        StaticWave(seed: fileName.hashValue)
                            .frame(height: 32)
                        Text(formatDuration(duration))
                            .font(Theme.font(14, .bold).monospacedDigit())
                    }
                    .sticker(Color(hex: 0xFFF0F3))

                    // 总结
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            if let mood = summary.mood { MoodFace(mood: mood, size: 34) }
                            TextField("", text: $summary.title, prompt: Text("标题").foregroundStyle(Theme.cocoaSoft))
                                .font(Theme.font(20, .heavy))
                            Image(systemName: usedAI ? "sparkles" : "leaf.fill")
                                .foregroundStyle(usedAI ? Theme.peach : Theme.mint)
                                .accessibilityLabel(usedAI ? "AI 总结" : "本机总结")
                        }
                        TextEditor(text: $summary.summary)
                            .font(Theme.font(16))
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 110)
                        if !summary.tags.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(summary.tags, id: \.self) { Chip(text: "#" + $0) }
                            }
                        }
                    }
                    .sticker(Theme.paper)

                    if let notice {
                        Label(notice, systemImage: "exclamationmark.triangle.fill")
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.cocoaSoft)
                    }

                    // 原文（可修改后重新总结）
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            withAnimation { showTranscript.toggle() }
                        } label: {
                            HStack {
                                Image(systemName: "text.quote")
                                Spacer()
                                Image(systemName: showTranscript ? "chevron.up" : "chevron.down")
                            }
                            .font(.system(size: 16, weight: .bold))
                        }
                        .accessibilityLabel("原文")
                        if showTranscript {
                            TextEditor(text: $transcript)
                                .font(Theme.font(15))
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 140)
                        }
                    }
                    .sticker(Theme.paper)
                }
                .padding(.top, 12)
                .padding(.horizontal, 2)
            }
            .scrollDismissesKeyboard(.interactively)

            HStack(spacing: 28) {
                Button { discard() } label: { RoundIcon(systemName: "trash.fill", color: Theme.paper, size: 58) }
                    .accessibilityLabel("丢弃")
                Button { Task { await resummarize() } } label: { RoundIcon(systemName: "arrow.triangle.2.circlepath", color: Theme.butter, size: 58) }
                    .accessibilityLabel("重新总结")
                    .disabled(transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button { save() } label: { RoundIcon(systemName: "checkmark", color: Theme.mint, size: 70) }
                    .accessibilityLabel("保存")
            }
            .buttonStyle(BouncyButtonStyle())
        }
    }

    // MARK: 动作

    private func startRecording() {
        Task {
            guard await recorder.requestPermission() else {
                phase = .denied
                return
            }
            do {
                try recorder.start()
                withAnimation { phase = .recording }
            } catch {
                notice = error.localizedDescription
            }
        }
    }

    private func stopRecording() {
        guard let result = recorder.stop() else { return }
        fileName = result.fileName
        duration = result.duration
        withAnimation { phase = .working }
        Task {
            do {
                transcript = try await transcriber.transcribe(fileName: fileName, localeID: locale)
            } catch {
                transcript = ""
                notice = error.localizedDescription
            }
            if transcript.isEmpty {
                showTranscript = true
            } else {
                await runSummary()
            }
            withAnimation { phase = .review }
        }
    }

    private func runSummary() async {
        let outcome = await Summarizer.summarize(transcript)
        summary = outcome.result
        usedAI = outcome.usedAI
        if let err = outcome.aiError { notice = err }
    }

    private func resummarize() async {
        notice = nil
        withAnimation { phase = .working }
        await runSummary()
        withAnimation { phase = .review }
    }

    private func save() {
        player.stop()
        saved = true
        if summary.summary.isEmpty && !transcript.isEmpty {
            summary.summary = transcript
        }
        onSave(VoiceResult(fileName: fileName, duration: duration, transcript: transcript, summary: summary))
        dismiss()
    }

    private func discard() {
        player.stop()
        MediaStore.delete(fileName)
        fileName = ""
        dismiss()
    }

    private func cleanUp() {
        transcriber.cancel()
        if recorder.isRecording { recorder.cancel() }
        guard !saved, !fileName.isEmpty else { return }
        player.stop()
        MediaStore.delete(fileName)
    }
}

/// 三个跳动的小圆点。
struct ThinkingDots: View {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<3) { i in
                Circle()
                    .fill([Theme.pink, Theme.butter, Theme.mint][i])
                    .overlay(Circle().stroke(Theme.cocoa, lineWidth: 2))
                    .frame(width: 18, height: 18)
                    .offset(y: on && !reduceMotion ? -10 : 0)
                    .animation(.easeInOut(duration: 0.45).repeatForever().delay(Double(i) * 0.15), value: on)
            }
        }
        .onAppear { on = true }
        .accessibilityLabel("处理中")
    }
}
