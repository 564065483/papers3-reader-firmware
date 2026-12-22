import SwiftUI
import UIKit

// MARK: - 缩略图（异步加载 + 内存缓存）

final class ThumbCache {
    static let shared = NSCache<NSString, UIImage>()
}

struct ThumbImage: View {
    let name: String
    var corner: CGFloat = 14

    @State private var image: UIImage?

    var body: some View {
        // 图片放在 overlay 里，避免 scaledToFill 撑大布局。
        Theme.cream
        .overlay {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(Theme.cocoaSoft)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).stroke(Theme.cocoa, lineWidth: 1.5))
        .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .task(id: name) {
            if let cached = ThumbCache.shared.object(forKey: name as NSString) {
                image = cached
                return
            }
            let loaded = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                MediaStore.image(name)
            }.value
            if let loaded {
                ThumbCache.shared.setObject(loaded, forKey: name as NSString)
            }
            image = loaded
        }
    }
}

// MARK: - 心情选择

struct MoodPicker: View {
    @Binding var selection: Mood
    var size: CGFloat = 40

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Mood.allCases) { mood in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { selection = mood }
                    } label: {
                        MoodFace(mood: mood, size: size)
                            .scaleEffect(selection == mood ? 1.18 : 0.92)
                            .opacity(selection == mood ? 1 : 0.55)
                            .padding(4)
                    }
                    .buttonStyle(BouncyButtonStyle())
                    .accessibilityAddTraits(selection == mood ? .isSelected : [])
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 2)
        }
    }
}

// MARK: - 语音卡片

struct VoiceCard: View {
    let attachment: Attachment
    var onInsert: (() -> Void)?
    var onDelete: (() -> Void)?

    @Environment(AudioPlayer.self) private var player
    @State private var showTranscript = false

    private var isPlaying: Bool { player.playingName == attachment.fileName }

    var body: some View {
        if attachment.isAlive { card }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    player.toggle(attachment.fileName)
                } label: {
                    RoundIcon(systemName: isPlaying ? "pause.fill" : "play.fill", color: Theme.pink, size: 46)
                }
                .buttonStyle(BouncyButtonStyle())
                .accessibilityLabel(isPlaying ? "暂停" : "播放")

                ZStack(alignment: .leading) {
                    StaticWave(seed: attachment.fileName.hashValue, color: Theme.cocoa.opacity(0.25))
                    StaticWave(seed: attachment.fileName.hashValue, color: Theme.cocoa)
                        .mask(alignment: .leading) {
                            GeometryReader { geo in
                                Rectangle().frame(width: geo.size.width * (isPlaying ? player.progress : 0))
                            }
                        }
                }
                .frame(height: 30)

                Text(formatDuration(attachment.duration))
                    .font(Theme.font(13, .bold).monospacedDigit())
                    .foregroundStyle(Theme.cocoaSoft)

                Menu {
                    if let onInsert, !attachment.summary.isEmpty {
                        Button { onInsert() } label: { Label("写入正文", systemImage: "text.insert") }
                    }
                    if !attachment.transcript.isEmpty {
                        Button { UIPasteboard.general.string = attachment.transcript } label: { Label("复制原文", systemImage: "doc.on.doc") }
                    }
                    if let onDelete {
                        Button(role: .destructive) { onDelete() } label: { Label("删除", systemImage: "trash") }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Theme.cocoa)
                        .frame(width: 32, height: 44)
                }
            }

            if !attachment.summary.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(Theme.peach)
                    Text(attachment.summary)
                        .font(Theme.font(15))
                        .foregroundStyle(Theme.cocoa)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !attachment.transcript.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showTranscript.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "text.quote")
                        Image(systemName: showTranscript ? "chevron.up" : "chevron.down")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.cocoaSoft)
                }
                .accessibilityLabel("原文")
                if showTranscript {
                    Text(attachment.transcript)
                        .font(Theme.font(14))
                        .foregroundStyle(Theme.cocoaSoft)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .sticker(Color(hex: 0xFFF0F3))
    }
}

// MARK: - 日记卡片

struct EntryCard: View {
    let entry: DiaryEntry

    var body: some View {
        if entry.isAlive { card }
    }

    @ViewBuilder
    private var card: some View {
        let visuals = entry.sortedAttachments.filter { $0.kind != .voice }
        let voices = entry.media(.voice)

        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 2) {
                Text(entry.date.dayNumber)
                    .font(Theme.font(28, .heavy))
                Text(entry.date.weekdayShort)
                    .font(Theme.font(12, .semibold))
                    .foregroundStyle(Theme.cocoaSoft)
                MoodFace(mood: entry.mood, size: 30)
                    .padding(.top, 4)
            }
            .frame(width: 48)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    if !entry.title.isEmpty {
                        Text(entry.title)
                            .font(Theme.font(17, .bold))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if entry.isFavorite {
                        Image(systemName: "heart.fill").foregroundStyle(Theme.pink)
                    }
                    Image(systemName: entry.weather.symbol)
                        .symbolRenderingMode(.multicolor)
                }

                if !entry.previewText.isEmpty {
                    Text(entry.previewText)
                        .font(Theme.font(15))
                        .foregroundStyle(Theme.cocoa.opacity(0.85))
                        .lineLimit(3)
                }

                if !visuals.isEmpty || !voices.isEmpty {
                    HStack(spacing: 8) {
                        ForEach(visuals.prefix(3)) { a in
                            ThumbImage(name: a.thumbName.isEmpty ? a.fileName : a.thumbName, corner: 12)
                                .frame(width: 56, height: 56)
                        }
                        if visuals.count > 3 {
                            Text("+\(visuals.count - 3)")
                                .font(Theme.font(14, .bold))
                                .frame(width: 44, height: 56)
                        }
                        if !voices.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "waveform")
                                Text(formatDuration(voices.reduce(0) { $0 + $1.duration }))
                                    .monospacedDigit()
                            }
                            .font(Theme.font(13, .bold))
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background(Capsule().fill(Theme.pink.opacity(0.35)))
                            .overlay(Capsule().stroke(Theme.cocoa, lineWidth: 1.5))
                        }
                    }
                }

                if !entry.tags.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(entry.tags.prefix(3), id: \.self) { Chip(text: "#" + $0, color: Theme.mint.opacity(0.6)) }
                    }
                }
            }
        }
        .foregroundStyle(Theme.cocoa)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sticker(entry.paper.color)
        .contentShape(Rectangle())
    }
}

// MARK: - 空状态

struct EmptyState: View {
    var body: some View {
        VStack(spacing: 14) {
            BearMascot(size: 120, sleepy: true)
            Text("写下今天吧")
                .font(Theme.font(17, .bold))
                .foregroundStyle(Theme.cocoaSoft)
            Image(systemName: "arrow.down")
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(Theme.peach)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

// MARK: - 锁屏

struct LockView: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            Theme.cream.ignoresSafeArea()
            VStack(spacing: 28) {
                BearMascot(size: 140, sleepy: true)
                Button {
                    Task { await lock.unlock() }
                } label: {
                    RoundIcon(systemName: "faceid", color: Theme.butter, size: 72)
                }
                .buttonStyle(BouncyButtonStyle())
                .accessibilityLabel("解锁")
            }
        }
    }
}

struct LockOverlay: ViewModifier {
    @Environment(AppLock.self) private var lock

    func body(content: Content) -> some View {
        content.overlay {
            if lock.isLocked {
                LockView().transition(.opacity)
            }
        }
    }
}

extension View {
    func lockable() -> some View { modifier(LockOverlay()) }
}

// MARK: - UIKit 桥接

struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// 全屏看图，双指缩放。
struct PhotoViewer: View {
    let fileName: String
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let image = MediaStore.image(fileName) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { scale = max(1, lastScale * $0) }
                            .onEnded { _ in lastScale = scale }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation { scale = scale > 1 ? 1 : 2.5; lastScale = scale }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button { dismiss() } label: {
                RoundIcon(systemName: "xmark", color: Theme.paper, size: 44)
            }
            .padding()
            .accessibilityLabel("关闭")
        }
    }
}

/// 让 String 可以作为 sheet(item:) 的参数。
struct IdentifiedName: Identifiable {
    let id: String
}
