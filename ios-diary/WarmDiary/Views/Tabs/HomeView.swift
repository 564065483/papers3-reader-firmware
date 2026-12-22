import SwiftUI
import SwiftData

struct HomeView: View {
    var open: (DiaryEntry) -> Void

    @Environment(\.modelContext) private var context
    @Query(sort: \DiaryEntry.date, order: .reverse) private var storedEntries: [DiaryEntry]
    private var entries: [DiaryEntry] { storedEntries.filter(\.isAlive) }

    @State private var search = ""
    @State private var moodFilter: Mood?
    @State private var favoritesOnly = false
    @State private var pendingDelete: DiaryEntry?
    @State private var shareItem: ShareText?

    private var filtered: [DiaryEntry] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return entries.filter { e in
            (moodFilter == nil || e.mood == moodFilter)
                && (!favoritesOnly || e.isFavorite)
                && (q.isEmpty || e.searchableText.lowercased().contains(q))
        }
    }

    private var groups: [(month: String, items: [DiaryEntry])] {
        var result: [(String, [DiaryEntry])] = []
        for e in filtered {
            let key = e.date.yearMonth
            if result.last?.0 == key {
                result[result.count - 1].1.append(e)
            } else {
                result.append((key, [e]))
            }
        }
        return result.map { (month: $0.0, items: $0.1) }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                header
                searchField
                filterRow

                if filtered.isEmpty {
                    if entries.isEmpty {
                        EmptyState()
                    } else {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 40, weight: .bold))
                            .foregroundStyle(Theme.cocoaSoft)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 50)
                    }
                } else {
                    ForEach(groups, id: \.month) { group in
                        Text(group.month)
                            .font(Theme.font(14, .bold))
                            .foregroundStyle(Theme.cocoaSoft)
                            .padding(.top, 6)
                        ForEach(group.items) { entry in
                            EntryCard(entry: entry)
                                .onTapGesture { open(entry) }
                                .contextMenu { menu(for: entry) }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(Theme.cream.ignoresSafeArea())
        .confirmationDialog("", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("删除这篇日记", role: .destructive) {
                if let e = pendingDelete { MediaStore.deleteEntry(e, in: context) }
                pendingDelete = nil
            }
        }
        .sheet(item: $shareItem) { item in
            ActivityView(items: [item.text]).presentationDetents([.medium, .large])
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 8) {
                Text(Date().monthDay)
                    .font(Theme.font(30, .heavy))
                    .foregroundStyle(Theme.cocoa)
                HStack(spacing: 8) {
                    Label("\(streak)", systemImage: "flame.fill")
                        .labelStyle(StatLabelStyle(color: Theme.peach))
                        .accessibilityLabel("连续 \(streak) 天")
                    Label("\(entries.count)", systemImage: "book.fill")
                        .labelStyle(StatLabelStyle(color: Theme.mint))
                        .accessibilityLabel("共 \(entries.count) 篇")
                }
            }
            Spacer()
            BearMascot(size: 86)
        }
        .padding(.top, 8)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .bold))
            TextField("", text: $search, prompt: Text("搜索").foregroundStyle(Theme.cocoaSoft))
                .font(Theme.font(16))
                .submitLabel(.search)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .accessibilityLabel("清除")
            }
        }
        .foregroundStyle(Theme.cocoa)
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Capsule().fill(Theme.paper))
        .overlay(Capsule().stroke(Theme.cocoa, lineWidth: 2))
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    withAnimation { favoritesOnly.toggle() }
                } label: {
                    Image(systemName: favoritesOnly ? "heart.fill" : "heart")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(favoritesOnly ? Theme.pink : Theme.cocoa)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Theme.paper))
                        .overlay(Circle().stroke(Theme.cocoa, lineWidth: 1.5))
                }
                .accessibilityLabel("只看收藏")
                ForEach(Mood.allCases) { mood in
                    Button {
                        withAnimation(.spring(response: 0.3)) { moodFilter = moodFilter == mood ? nil : mood }
                    } label: {
                        MoodFace(mood: mood, size: 34)
                            .opacity(moodFilter == nil || moodFilter == mood ? 1 : 0.35)
                            .scaleEffect(moodFilter == mood ? 1.12 : 1)
                    }
                    .buttonStyle(BouncyButtonStyle())
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 2)
        }
    }

    @ViewBuilder
    private func menu(for entry: DiaryEntry) -> some View {
        Button {
            entry.isFavorite.toggle()
            try? context.save()
        } label: {
            Label(entry.isFavorite ? "取消收藏" : "收藏", systemImage: entry.isFavorite ? "heart.slash" : "heart")
        }
        Button { shareItem = ShareText(text: entry.shareText) } label: {
            Label("分享", systemImage: "square.and.arrow.up")
        }
        Button(role: .destructive) { pendingDelete = entry } label: {
            Label("删除", systemImage: "trash")
        }
    }

    /// 连续写日记的天数（今天没写则从昨天往前算）。
    private var streak: Int {
        let cal = Calendar.current
        let days = Set(entries.map { cal.startOfDay(for: $0.date) })
        var day = cal.startOfDay(for: .now)
        if !days.contains(day) { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }
        var count = 0
        while days.contains(day) {
            count += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = prev
        }
        return count
    }
}

struct ShareText: Identifiable {
    let id = UUID()
    let text: String
}

struct StatLabelStyle: LabelStyle {
    var color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title.monospacedDigit()
        }
        .font(Theme.font(14, .bold))
        .foregroundStyle(Theme.cocoa)
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(Capsule().fill(color))
        .overlay(Capsule().stroke(Theme.cocoa, lineWidth: 1.5))
    }
}
