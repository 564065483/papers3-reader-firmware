import SwiftUI
import SwiftData

struct CalendarTab: View {
    var open: (DiaryEntry) -> Void
    var create: (Date) -> Void

    @Query(sort: \DiaryEntry.date) private var storedEntries: [DiaryEntry]
    private var entries: [DiaryEntry] { storedEntries.filter(\.isAlive) }
    @State private var month: Date = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    @State private var selected: Date = Calendar.current.startOfDay(for: .now)

    private var cal: Calendar {
        var c = Calendar.current
        c.locale = Locale(identifier: "zh_CN")
        return c
    }

    private var byDay: [Date: [DiaryEntry]] {
        Dictionary(grouping: entries) { cal.startOfDay(for: $0.date) }
    }

    /// 本月格子：前面用 nil 补齐星期偏移。
    private var cells: [Date?] {
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = cal.component(.weekday, from: month)
        let offset = (weekday - cal.firstWeekday + 7) % 7
        let days: [Date?] = range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: month) }
        return Array(repeating: nil, count: offset) + days
    }

    private var weekdaySymbols: [String] {
        let s = cal.veryShortStandaloneWeekdaySymbols
        let i = cal.firstWeekday - 1
        return Array(s[i...] + s[..<i])
    }

    private var monthEntries: [DiaryEntry] {
        entries.filter { cal.isDate($0.date, equalTo: month, toGranularity: .month) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                monthHeader
                grid
                moodStats
                dayList
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .background(Theme.cream.ignoresSafeArea())
    }

    private var monthHeader: some View {
        HStack {
            Button { shift(-1) } label: { RoundIcon(systemName: "chevron.left", color: Theme.paper, size: 40) }
                .accessibilityLabel("上个月")
            Spacer()
            Text(month.yearMonth)
                .font(Theme.font(24, .heavy))
                .foregroundStyle(Theme.cocoa)
                .onTapGesture {
                    withAnimation {
                        month = cal.dateInterval(of: .month, for: .now)?.start ?? .now
                        selected = cal.startOfDay(for: .now)
                    }
                }
            Spacer()
            Button { shift(1) } label: { RoundIcon(systemName: "chevron.right", color: Theme.paper, size: 40) }
                .accessibilityLabel("下个月")
        }
        .buttonStyle(BouncyButtonStyle())
        .padding(.top, 8)
    }

    private var grid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(weekdaySymbols, id: \.self) { s in
                Text(s)
                    .font(Theme.font(13, .bold))
                    .foregroundStyle(Theme.cocoaSoft)
            }
            ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                if let day {
                    dayCell(day)
                } else {
                    Color.clear.frame(height: 52)
                }
            }
        }
        .sticker(Theme.paper)
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { v in
                if v.translation.width < -40 { shift(1) }
                if v.translation.width > 40 { shift(-1) }
            }
        )
    }

    private func dayCell(_ day: Date) -> some View {
        let list = byDay[day] ?? []
        let isSelected = cal.isDate(day, inSameDayAs: selected)
        let isToday = cal.isDateInToday(day)
        return Button {
            withAnimation(.spring(response: 0.3)) { selected = day }
        } label: {
            VStack(spacing: 2) {
                Text(day.dayNumber)
                    .font(Theme.font(12, isToday ? .heavy : .semibold))
                    .foregroundStyle(isToday ? Color(hex: 0xC8324B) : Theme.cocoa)
                if let last = list.last {
                    MoodFace(mood: last.mood, size: 26)
                } else {
                    Circle().fill(Theme.cream).frame(width: 26, height: 26)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(isSelected ? Theme.butter : .clear))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.cocoa, lineWidth: isSelected ? 1.5 : 0))
        }
        .buttonStyle(BouncyButtonStyle())
        .accessibilityLabel(day.monthDay + (list.isEmpty ? "" : "，\(list.count) 篇"))
    }

    @ViewBuilder
    private var moodStats: some View {
        let counts = Mood.allCases
            .map { m in MoodCount(mood: m, count: monthEntries.filter { $0.mood == m }.count) }
            .filter { $0.count > 0 }
        if !counts.isEmpty {
            let maxCount = counts.map(\.count).max() ?? 1
            VStack(alignment: .leading, spacing: 8) {
                ForEach(counts) { item in
                    let mood = item.mood
                    let count = item.count
                    HStack(spacing: 10) {
                        MoodFace(mood: mood, size: 28)
                        GeometryReader { geo in
                            Capsule()
                                .fill(mood.color)
                                .overlay(Capsule().stroke(Theme.cocoa, lineWidth: 1.5))
                                .frame(width: max(18, geo.size.width * CGFloat(count) / CGFloat(maxCount)))
                        }
                        .frame(height: 18)
                        Text("\(count)")
                            .font(Theme.font(14, .bold).monospacedDigit())
                            .foregroundStyle(Theme.cocoa)
                            .frame(width: 28, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(mood.name) \(count) 篇")
                }
            }
            .sticker(Theme.paper)
        }
    }

    private var dayList: some View {
        let list = (byDay[selected] ?? []).sorted { $0.date > $1.date }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(selected.monthDay)
                    .font(Theme.font(18, .bold))
                    .foregroundStyle(Theme.cocoa)
                Spacer()
                Button { create(dateForNewEntry) } label: {
                    RoundIcon(systemName: "plus", color: Theme.peach, size: 40)
                }
                .buttonStyle(BouncyButtonStyle())
                .accessibilityLabel("在这天写日记")
            }
            ForEach(list) { entry in
                EntryCard(entry: entry).onTapGesture { open(entry) }
            }
        }
    }

    /// 给过去的日期补写时，使用当天晚上 9 点；今天则用当前时间。
    private var dateForNewEntry: Date {
        if cal.isDateInToday(selected) { return .now }
        return cal.date(bySettingHour: 21, minute: 0, second: 0, of: selected) ?? selected
    }

    private func shift(_ value: Int) {
        guard let m = cal.date(byAdding: .month, value: value, to: month) else { return }
        withAnimation(.spring(response: 0.35)) {
            month = m
            selected = cal.isDate(.now, equalTo: m, toGranularity: .month) ? cal.startOfDay(for: .now) : m
        }
    }
}

private struct MoodCount: Identifiable {
    let mood: Mood
    let count: Int
    var id: Mood { mood }
}
