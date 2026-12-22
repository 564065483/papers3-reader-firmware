import SwiftUI
import SwiftData

struct ProfileView: View {
    @Environment(AppLock.self) private var lock
    @Environment(\.openURL) private var openURL
    @Query(sort: \DiaryEntry.date) private var storedEntries: [DiaryEntry]
    private var entries: [DiaryEntry] { storedEntries.filter(\.isAlive) }
    @Query private var storedAttachments: [Attachment]
    private var attachments: [Attachment] { storedAttachments.filter(\.isAlive) }

    @State private var speechLocale = Settings.speechLocale
    @State private var autoInsert = Settings.autoInsertSummary
    @State private var aiEnabled = Settings.aiEnabled
    @State private var apiKey = ""
    @State private var keySaved = Keychain.read(Settings.apiKeyAccount)?.isEmpty == false
    @State private var exportURL: ExportFile?
    @State private var exportFailed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    BearMascot(size: 110)
                    Spacer()
                }
                .padding(.top, 8)
                stats
                settings
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Theme.cream.ignoresSafeArea())
        .sheet(item: $exportURL) { file in
            ActivityView(items: [file.url]).presentationDetents([.medium, .large])
        }
        .alert("导出失败", isPresented: $exportFailed) { Button("好") {} }
    }

    // MARK: 统计

    private var stats: some View {
        let words = entries.reduce(0) { $0 + $1.body.count + $1.title.count }
        let voiceMinutes = Int((attachments.filter { $0.kind == .voice }.reduce(0) { $0 + $1.duration } / 60).rounded())
        let photos = attachments.filter { $0.kind == .photo }.count
        let drawings = attachments.filter { $0.kind == .drawing }.count
        let tiles: [(String, String, Color, String)] = [
            ("book.fill", "\(entries.count)", Theme.butter, "日记"),
            ("character.cursor.ibeam", "\(words)", Theme.mint, "字数"),
            ("mic.fill", "\(voiceMinutes)′", Theme.pink, "语音分钟"),
            ("photo.fill", "\(photos)", Theme.sky, "照片"),
            ("scribble.variable", "\(drawings)", Theme.lilac, "手写"),
            ("calendar", "\(Set(entries.map { Calendar.current.startOfDay(for: $0.date) }).count)", Theme.peach, "记录天数"),
        ]
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            ForEach(tiles.indices, id: \.self) { i in
                let tile = tiles[i]
                VStack(spacing: 6) {
                    Image(systemName: tile.0)
                        .font(.system(size: 20, weight: .bold))
                    Text(tile.1)
                        .font(Theme.font(20, .heavy).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .foregroundStyle(Theme.cocoa)
                .frame(maxWidth: .infinity)
                .sticker(tile.2, radius: 18, padding: 12, shadow: 3)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(tile.3) \(tile.1)")
            }
        }
    }

    // MARK: 设置

    private var settings: some View {
        VStack(spacing: 0) {
            row("faceid", Theme.butter, "面容锁") {
                Toggle("", isOn: Binding(get: { lock.enabled }, set: { lock.setEnabled($0) }))
                    .labelsHidden()
                    .disabled(!lock.canUseBiometrics && !lock.enabled)
            }
            divider
            row("waveform", Theme.pink, "识别语言") {
                Picker("", selection: $speechLocale) {
                    ForEach(Transcriber.languages, id: \.id) { Text($0.name).tag($0.id) }
                }
                .labelsHidden()
                .tint(Theme.cocoa)
                .onChange(of: speechLocale) { _, v in Settings.speechLocale = v }
            }
            divider
            row("text.insert", Theme.mint, "总结写入正文") {
                Toggle("", isOn: $autoInsert)
                    .labelsHidden()
                    .onChange(of: autoInsert) { _, v in Settings.autoInsertSummary = v }
            }
            divider
            row("sparkles", Theme.peach, "AI 总结") {
                Toggle("", isOn: $aiEnabled)
                    .labelsHidden()
                    .onChange(of: aiEnabled) { _, v in Settings.aiEnabled = v }
            }
            if aiEnabled {
                HStack(spacing: 8) {
                    Image(systemName: keySaved ? "key.fill" : "key")
                        .foregroundStyle(keySaved ? Theme.cocoa : Theme.cocoaSoft)
                    SecureField("", text: $apiKey, prompt: Text(keySaved ? "已保存 · 可替换" : "Claude API Key").foregroundStyle(Theme.cocoaSoft))
                        .font(Theme.font(15))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !apiKey.isEmpty {
                        Button {
                            Keychain.save(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), account: Settings.apiKeyAccount)
                            apiKey = ""
                            keySaved = true
                        } label: { RoundIcon(systemName: "checkmark", color: Theme.mint, size: 34) }
                        .accessibilityLabel("保存")
                    } else if keySaved {
                        Button {
                            Keychain.delete(Settings.apiKeyAccount)
                            keySaved = false
                        } label: { RoundIcon(systemName: "trash", color: Theme.paper, size: 34) }
                        .accessibilityLabel("删除 Key")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.cream))
                .padding(.vertical, 6)
            }
            divider
            row("square.and.arrow.up", Theme.sky, "导出全部") {
                Button { export() } label: {
                    Image(systemName: "chevron.right").font(.system(size: 16, weight: .bold))
                }
            }
            divider
            row("folder.fill", Theme.lilac, "本地文件夹") {
                Button {
                    let path = URL.documentsDirectory.path(percentEncoded: true)
                    if let url = URL(string: "shareddocuments://" + path) { openURL(url) }
                } label: {
                    Image(systemName: "arrow.up.right").font(.system(size: 16, weight: .bold))
                }
            }
        }
        .foregroundStyle(Theme.cocoa)
        .tint(Theme.peach)
        .sticker(Theme.paper)
    }

    private var divider: some View {
        Rectangle().fill(Theme.cocoa.opacity(0.1)).frame(height: 1).padding(.leading, 48)
    }

    private func row<Trailing: View>(_ symbol: String, _ color: Color, _ title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            RoundIcon(systemName: symbol, color: color, size: 36)
            Text(title).font(Theme.font(16, .semibold))
            Spacer()
            trailing()
        }
        .frame(minHeight: 54)
    }

    private func export() {
        do {
            exportURL = ExportFile(url: try Exporter.markdown(entries))
        } catch {
            exportFailed = true
        }
    }
}

struct ExportFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// 导出为 Markdown，图片和录音以相对路径引用 Media 目录。
enum Exporter {
    static func markdown(_ entries: [DiaryEntry]) throws -> URL {
        var md = "# 暖暖日记\n\n"
        for e in entries.sorted(by: { $0.date < $1.date }) {
            md += "## \(e.date.monthDay) \(e.date.timeShort) · \(e.mood.name) · \(e.weather.name)\(e.isFavorite ? " · ♥" : "")\n\n"
            if !e.title.isEmpty { md += "### \(e.title)\n\n" }
            if !e.body.isEmpty { md += e.body + "\n\n" }
            for a in e.sortedAttachments {
                switch a.kind {
                case .photo, .drawing:
                    let name = a.kind == .drawing ? a.thumbName : a.fileName
                    md += "![](Media/\(name))\n\n"
                case .voice:
                    md += "🎙 [录音 \(formatDuration(a.duration))](Media/\(a.fileName))\n\n"
                    if !a.summary.isEmpty { md += "> \(a.summary)\n\n" }
                    if !a.transcript.isEmpty { md += "<details><summary>原文</summary>\n\n\(a.transcript)\n\n</details>\n\n" }
                }
            }
            if !e.tags.isEmpty { md += e.tags.map { "#\($0)" }.joined(separator: " ") + "\n\n" }
            md += "---\n\n"
        }
        let url = URL.documentsDirectory.appending(path: "暖暖日记导出.md")
        try md.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
