import SwiftUI
import SwiftData
import PhotosUI
import PencilKit

struct EditorView: View {
    @Bindable var entry: DiaryEntry
    var initialAction: QuickAction?
    var isNew: Bool
    var onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AudioPlayer.self) private var player

    @State private var showVoice = false
    @State private var showDrawing = false
    @State private var drawingToEdit: Attachment?
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var viewingPhoto: IdentifiedName?
    @State private var confirmDelete = false
    @State private var shareItem: ShareText?
    @State private var newTag = ""
    @State private var moodTouched = false
    @State private var didRunInitial = false
    @FocusState private var bodyFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    metaRow
                    MoodPicker(selection: Binding(get: { entry.mood }, set: { entry.mood = $0; moodTouched = true }))
                    TextField("", text: $entry.title, prompt: Text("标题").foregroundStyle(Theme.cocoaSoft.opacity(0.7)), axis: .vertical)
                        .font(Theme.font(26, .heavy))
                        .foregroundStyle(Theme.cocoa)
                    bodyEditor
                    voices
                    drawings
                    photos
                    tagRow
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(entry.paper.color.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { bottomBar }
            .toolbar { toolbar }
            .toolbarBackground(entry.paper.color, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(Theme.cocoa)
        .sheet(isPresented: $showVoice) {
            VoiceNoteView(onSave: addVoice)
                .presentationDetents([.large])
                .lockable()
        }
        .fullScreenCover(isPresented: $showDrawing) {
            DrawingView(paper: entry.paper) { drawing, image in addDrawing(drawing, image, replacing: nil) }
                .lockable()
        }
        .fullScreenCover(item: $drawingToEdit) { attachment in
            DrawingView(initial: loadDrawing(attachment), paper: entry.paper) { drawing, image in
                addDrawing(drawing, image, replacing: attachment)
            }
            .lockable()
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in addPhoto(image) }
                .ignoresSafeArea()
        }
        .fullScreenCover(item: $viewingPhoto) { item in
            PhotoViewer(fileName: item.id)
        }
        .sheet(item: $shareItem) { item in
            ActivityView(items: [item.text]).presentationDetents([.medium, .large])
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItems, maxSelectionCount: 9, matching: .images)
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        addPhoto(image)
                    }
                }
                photoItems = []
            }
        }
        .confirmationDialog("", isPresented: $confirmDelete) {
            Button("删除这篇日记", role: .destructive) {
                player.stop()
                onDelete()
            }
        }
        .onAppear(perform: runInitialAction)
        .onChange(of: entry.isEmpty) { _, empty in
            if !empty { ensureInserted() }
        }
    }

    // MARK: - 头部：日期 + 天气

    private var metaRow: some View {
        HStack(spacing: 10) {
            DatePicker("", selection: $entry.date, displayedComponents: [.date, .hourAndMinute])
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "zh_CN"))
            Spacer()
            Menu {
                Picker("", selection: $entry.weather) {
                    ForEach(Weather.allCases) { w in
                        Label(w.name, systemImage: w.symbol).tag(w)
                    }
                }
            } label: {
                Image(systemName: entry.weather.symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 22))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.paper))
                    .overlay(Circle().stroke(Theme.cocoa, lineWidth: 1.5))
            }
            .accessibilityLabel("天气")
        }
    }

    // MARK: - 正文

    private var bodyEditor: some View {
        ZStack(alignment: .topLeading) {
            if entry.body.isEmpty {
                Image(systemName: "pencil.line")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.cocoaSoft.opacity(0.45))
                    .padding(.top, 10)
                    .padding(.leading, 6)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $entry.body)
                .font(Theme.font(17))
                .lineSpacing(6)
                .foregroundStyle(Theme.cocoa)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 200)
                .focused($bodyFocused)
        }
        .sticker(Theme.paper)
    }

    // MARK: - 附件

    @ViewBuilder
    private var voices: some View {
        ForEach(entry.media(.voice)) { a in
            VoiceCard(
                attachment: a,
                onInsert: { insertText(a.summary) },
                onDelete: {
                    if player.playingName == a.fileName { player.stop() }
                    MediaStore.deleteAttachment(a, in: context)
                }
            )
        }
    }

    @ViewBuilder
    private var drawings: some View {
        ForEach(entry.media(.drawing)) { a in
            Button { drawingToEdit = a } label: {
                ThumbImage(name: a.thumbName, corner: 20)
                    .aspectRatio(0.75, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: "pencil.tip")
                            .font(.system(size: 14, weight: .bold))
                            .padding(8)
                            .background(Circle().fill(Theme.mint))
                            .overlay(Circle().stroke(Theme.cocoa, lineWidth: 1.5))
                            .padding(10)
                    }
            }
            .buttonStyle(BouncyButtonStyle())
            .contextMenu {
                Button(role: .destructive) { MediaStore.deleteAttachment(a, in: context) } label: {
                    Label("删除", systemImage: "trash")
                }
            }
            .accessibilityLabel("手写")
        }
    }

    @ViewBuilder
    private var photos: some View {
        let list = entry.media(.photo)
        if !list.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: list.count == 1 ? 1 : 3), spacing: 10) {
                ForEach(list) { a in
                    Button { viewingPhoto = IdentifiedName(id: a.fileName) } label: {
                        ThumbImage(name: list.count == 1 ? a.fileName : a.thumbName, corner: 16)
                            .aspectRatio(list.count == 1 ? 4.0 / 3.0 : 1, contentMode: .fit)
                    }
                    .buttonStyle(BouncyButtonStyle())
                    .contextMenu {
                        Button(role: .destructive) { MediaStore.deleteAttachment(a, in: context) } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                    .accessibilityLabel("照片")
                }
            }
        }
    }

    // MARK: - 标签

    private var tagRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Image(systemName: "number")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Theme.cocoaSoft)
                ForEach(entry.tags, id: \.self) { tag in
                    Button {
                        withAnimation { entry.tags.removeAll { $0 == tag } }
                    } label: {
                        HStack(spacing: 4) {
                            Text(tag)
                            Image(systemName: "xmark").font(.system(size: 9, weight: .heavy))
                        }
                        .font(Theme.font(13, .semibold))
                        .foregroundStyle(Theme.cocoa)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.mint))
                        .overlay(Capsule().stroke(Theme.cocoa, lineWidth: 1.5))
                    }
                }
                TextField("", text: $newTag, prompt: Text("标签").foregroundStyle(Theme.cocoaSoft.opacity(0.7)))
                    .font(Theme.font(14))
                    .frame(width: 90)
                    .submitLabel(.done)
                    .onSubmit(addTag)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - 底部工具条

    private var bottomBar: some View {
        HStack(spacing: 14) {
            toolButton(.voice) { showVoice = true }
            toolButton(.draw) { showDrawing = true }
            toolButton(.photo) { showPhotoPicker = true }
            if CameraPicker.isAvailable {
                toolButton(.camera) { showCamera = true }
            }
            Spacer(minLength: 0)
            Button {
                let all = Paper.allCases
                let i = all.firstIndex(of: entry.paper) ?? 0
                withAnimation(.easeInOut(duration: 0.25)) { entry.paper = all[(i + 1) % all.count] }
            } label: {
                RoundIcon(systemName: "paintpalette.fill", color: entry.paper.color, size: 46)
            }
            .accessibilityLabel("换纸张颜色")
            if bodyFocused {
                Button { bodyFocused = false } label: {
                    RoundIcon(systemName: "keyboard.chevron.compact.down", color: Theme.paper, size: 46)
                }
                .accessibilityLabel("收起键盘")
            }
        }
        .buttonStyle(BouncyButtonStyle())
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            Theme.cream
                .overlay(alignment: .top) { Rectangle().fill(Theme.cocoa).frame(height: 2) }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func toolButton(_ action: QuickAction, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            RoundIcon(systemName: action.symbol, color: action.color, size: 46)
        }
        .accessibilityLabel(action.label)
    }

    // MARK: - 顶部工具栏

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(action: close) {
                Image(systemName: "chevron.down").font(.system(size: 17, weight: .bold))
            }
            .accessibilityLabel("返回")
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { entry.isFavorite.toggle() }
            } label: {
                Image(systemName: entry.isFavorite ? "heart.fill" : "heart")
                    .foregroundStyle(entry.isFavorite ? Theme.pink : Theme.cocoa)
            }
            .accessibilityLabel("收藏")
            Menu {
                Button { shareItem = ShareText(text: entry.shareText) } label: {
                    Label("分享", systemImage: "square.and.arrow.up")
                }
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label("删除", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            Button(action: close) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 22))
            }
            .accessibilityLabel("完成")
        }
    }

    // MARK: - 动作

    private func runInitialAction() {
        guard !didRunInitial else { return }
        didRunInitial = true
        switch initialAction {
        case .voice: showVoice = true
        case .draw: showDrawing = true
        case .photo: showPhotoPicker = true
        case .camera: showCamera = true
        case .write: bodyFocused = true
        case .none: if isNew { bodyFocused = true }
        }
    }

    private func close() {
        player.stop()
        if entry.isEmpty && isNew {
            onDelete()
            return
        }
        entry.updatedAt = .now
        ensureInserted()
        try? context.save()
        dismiss()
    }

    /// 新日记第一次有内容时才存进数据库，这样不会留下空白日记。
    private func ensureInserted() {
        if entry.modelContext == nil { context.insert(entry) }
    }

    private func attach(_ attachment: Attachment) {
        ensureInserted()
        context.insert(attachment)
        if entry.attachments == nil { entry.attachments = [] }
        withAnimation { entry.attachments?.append(attachment) }
        try? context.save()
    }

    private func addPhoto(_ image: UIImage) {
        guard let saved = try? MediaStore.savePhoto(image) else { return }
        attach(Attachment(kind: .photo, fileName: saved.file, thumbName: saved.thumb))
    }

    private func addVoice(_ result: VoiceResult) {
        let a = Attachment(kind: .voice, fileName: result.fileName, duration: result.duration)
        a.transcript = result.transcript
        a.summary = result.summary.summary
        attach(a)

        if entry.title.trimmingCharacters(in: .whitespaces).isEmpty {
            entry.title = result.summary.title
        }
        if Settings.autoInsertSummary {
            insertText(result.summary.summary)
        }
        if let mood = result.summary.mood, !moodTouched, isNew {
            entry.mood = mood
        }
        for tag in result.summary.tags where !entry.tags.contains(tag) && entry.tags.count < 6 {
            entry.tags.append(tag)
        }
    }

    private func insertText(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !entry.body.contains(t) else { return }
        entry.body = entry.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? t : entry.body + "\n\n" + t
    }

    private func loadDrawing(_ a: Attachment) -> PKDrawing {
        guard let data = MediaStore.data(a.fileName), let d = try? PKDrawing(data: data) else { return PKDrawing() }
        return d
    }

    private func addDrawing(_ drawing: PKDrawing, _ image: UIImage, replacing old: Attachment?) {
        let thumb = image.resized(maxSide: 1000)
        guard let png = thumb.pngData(),
              let file = try? MediaStore.save(drawing.dataRepresentation(), ext: "drawing"),
              let thumbName = try? MediaStore.save(png, ext: "png") else { return }
        if let old {
            ThumbCache.shared.removeObject(forKey: old.thumbName as NSString)
            old.deleteFiles()
            old.fileName = file
            old.thumbName = thumbName
            try? context.save()
        } else {
            attach(Attachment(kind: .drawing, fileName: file, thumbName: thumbName))
        }
    }

    private func addTag() {
        let t = newTag.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        newTag = ""
        guard !t.isEmpty, !entry.tags.contains(t) else { return }
        withAnimation { entry.tags.append(t) }
    }
}
