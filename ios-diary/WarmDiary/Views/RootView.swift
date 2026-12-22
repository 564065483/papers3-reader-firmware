import SwiftUI
import SwiftData

enum QuickAction: String, CaseIterable, Identifiable {
    case write, voice, draw, photo, camera
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .write: return "square.and.pencil"
        case .voice: return "mic.fill"
        case .draw: return "scribble.variable"
        case .photo: return "photo.fill"
        case .camera: return "camera.fill"
        }
    }

    var color: Color {
        switch self {
        case .write: return Theme.butter
        case .voice: return Theme.pink
        case .draw: return Theme.mint
        case .photo: return Theme.sky
        case .camera: return Theme.lilac
        }
    }

    var label: String {
        switch self {
        case .write: return "写日记"
        case .voice: return "语音日记"
        case .draw: return "手写"
        case .photo: return "照片"
        case .camera: return "拍照"
        }
    }

    static var available: [QuickAction] {
        allCases.filter { $0 != .camera || CameraPicker.isAvailable }
    }
}

enum Tab: CaseIterable {
    case diary, calendar, gallery, me

    var symbol: String {
        switch self {
        case .diary: return "book.closed.fill"
        case .calendar: return "calendar"
        case .gallery: return "photo.on.rectangle.angled"
        case .me: return "pawprint.fill"
        }
    }

    var label: String {
        switch self {
        case .diary: return "日记"
        case .calendar: return "日历"
        case .gallery: return "相册"
        case .me: return "我的"
        }
    }
}

struct EditorRequest: Identifiable {
    let id = UUID()
    let entry: DiaryEntry
    let action: QuickAction?
    let isNew: Bool
}

struct RootView: View {
    @Environment(AppLock.self) private var lock
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context

    @State private var tab: Tab = .diary
    @State private var showAdd = false
    @State private var editor: EditorRequest?

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.cream.ignoresSafeArea()

            Group {
                switch tab {
                case .diary: HomeView(open: open)
                case .calendar: CalendarTab(open: open, create: { create(.write, date: $0) })
                case .gallery: GalleryView(open: open)
                case .me: ProfileView()
                }
            }

            if showAdd {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture { toggleAdd() }
                    .transition(.opacity)
                QuickAddFan { action in
                    toggleAdd()
                    create(action)
                }
                .padding(.bottom, 96)
                .transition(.scale(scale: 0.3, anchor: .bottom).combined(with: .opacity))
            }

            TabBar(tab: $tab, isOpen: showAdd, onAdd: toggleAdd)
        }
        .lockable()
        .fullScreenCover(item: $editor) { request in
            EditorView(entry: request.entry, initialAction: request.action, isNew: request.isNew)
                .lockable()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: lock.lockIfNeeded()
            case .active: if lock.isLocked { Task { await lock.unlock() } }
            default: break
            }
        }
        .task {
            removeEmptyDrafts()
            #if DEBUG
            runDemo()
            #endif
            if lock.isLocked { await lock.unlock() }
        }
    }

    #if DEBUG
    private func runDemo() {
        guard let screen = Demo.screen else { return }
        Demo.seedIfNeeded(context)
        switch screen {
        case "calendar": tab = .calendar
        case "gallery": tab = .gallery
        case "me": tab = .me
        case "add": showAdd = true
        case "voice", "review": create(.voice)
        case "draw": create(.draw)
        case "selftest": Task { await Demo.selfTest(entries: (try? context.fetch(FetchDescriptor<DiaryEntry>())) ?? []) }
        case "editor":
            var latest = FetchDescriptor<DiaryEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
            latest.predicate = #Predicate { $0.title != "" }
            if let entry = try? context.fetch(latest).first { open(entry) }
        default: break
        }
    }
    #endif

    /// 新建后还没写内容 App 就被关掉时，会留下空白日记，下次启动时清掉。
    private func removeEmptyDrafts() {
        guard editor == nil, let all = try? context.fetch(FetchDescriptor<DiaryEntry>()) else { return }
        for entry in all where entry.isEmpty { context.delete(entry) }
        try? context.save()
    }

    private func toggleAdd() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { showAdd.toggle() }
    }

    private func open(_ entry: DiaryEntry) {
        editor = EditorRequest(entry: entry, action: nil, isNew: false)
    }

    private func create(_ action: QuickAction?, date: Date = .now) {
        let entry = DiaryEntry(date: date)
        context.insert(entry)
        editor = EditorRequest(entry: entry, action: action == .write ? nil : action, isNew: true)
    }
}

// MARK: - 底部卡通导航栏

struct TabBar: View {
    @Binding var tab: Tab
    var isOpen: Bool
    var onAdd: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item(.diary)
            item(.calendar)
            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 30, weight: .heavy))
                    .foregroundStyle(Theme.cocoa)
                    .rotationEffect(.degrees(isOpen ? 45 : 0))
                    .frame(width: 68, height: 68)
                    .background(Circle().fill(Theme.peach))
                    .overlay(Circle().stroke(Theme.cocoa, lineWidth: 2.5))
                    .background(Circle().fill(Theme.cocoa).offset(y: 4))
            }
            .buttonStyle(BouncyButtonStyle())
            .offset(y: -18)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("新建")
            item(.gallery)
            item(.me)
        }
        .frame(height: 64)
        .background {
            ZStack {
                Capsule().fill(Theme.cocoa).offset(y: 4)
                Capsule().fill(Theme.paper)
                Capsule().stroke(Theme.cocoa, lineWidth: 2)
            }
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 6)
        .background(alignment: .bottom) {
            LinearGradient(colors: [Theme.cream.opacity(0), Theme.cream], startPoint: .top, endPoint: .center)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }

    private func item(_ t: Tab) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { tab = t }
        } label: {
            Image(systemName: t.symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Theme.cocoa)
                .frame(width: 48, height: 48)
                .background(Circle().fill(tab == t ? Theme.butter : .clear))
                .overlay(Circle().stroke(Theme.cocoa, lineWidth: tab == t ? 2 : 0))
        }
        .buttonStyle(BouncyButtonStyle())
        .frame(maxWidth: .infinity)
        .accessibilityLabel(t.label)
        .accessibilityAddTraits(tab == t ? .isSelected : [])
    }
}

// MARK: - 「+」展开的快捷入口

struct QuickAddFan: View {
    var onPick: (QuickAction) -> Void

    var body: some View {
        let actions = QuickAction.available
        HStack(alignment: .bottom, spacing: 14) {
            ForEach(Array(actions.enumerated()), id: \.element) { index, action in
                let middle = Double(actions.count - 1) / 2
                let lift = (middle - abs(Double(index) - middle)) * 22
                Button { onPick(action) } label: {
                    RoundIcon(systemName: action.symbol, color: action.color, size: 58)
                }
                .buttonStyle(BouncyButtonStyle())
                .offset(y: -lift)
                .accessibilityLabel(action.label)
            }
        }
        .padding(.top, 50)
    }
}
