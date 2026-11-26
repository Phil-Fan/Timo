import AppKit
import Charts
import Combine
import SwiftUI

struct StatsView: View {
    var settings: AppSettings
    var history: SessionHistory
    var categories: CategoryStore
    var calendar: CalendarService
    /// 每次切回统计页时递增，触发重新读取日历。
    var refreshToken: Int = 0

    @State private var calendarEntries: [CalendarFocusEntry] = []
    /// 默认看本周，可以切换到按天查看。
    @State private var scope: StatsScope = .week
    /// 按天视角里选中的专注日起点。
    @State private var selectedDay: Date = FocusDay.start(of: Date())

    private var accent: Color {
        TomatoTheme.focus
    }

    private var dailyTarget: Int {
        max(1, settings.dailyTargetMinutes)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                scopeBar
                summaryCard
                weekCard
                categoryCard
            }
            .padding(16)
        }
        .task(id: refreshToken) {
            reloadCalendarEntries()
        }
        .onChange(of: categories.items) { _, _ in
            reloadCalendarEntries()
        }
        .onChange(of: calendar.status) { _, _ in
            reloadCalendarEntries()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            reloadCalendarEntries()
        }
    }

    // MARK: - 范围切换

    private var scopeBar: some View {
        HStack(spacing: 10) {
            Picker("统计范围", selection: $scope) {
                Text("本周").tag(StatsScope.week)
                Text("按天").tag(StatsScope.day)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 132)

            Spacer(minLength: 0)

            if scope == .day {
                dayPicker
            } else {
                Text(weekRangeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    /// 按天视角：只在本周范围内前后翻看。
    private var dayPicker: some View {
        HStack(spacing: 4) {
            Button {
                shiftSelectedDay(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 22, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(!canSelectPreviousDay)
            .help("前一天")
            .accessibilityLabel("前一天")

            Text(selectedDayTitle)
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .frame(minWidth: 104)

            Button {
                shiftSelectedDay(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 22, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .disabled(!canSelectNextDay)
            .help("后一天")
            .accessibilityLabel("后一天")

            if !selectedDayIsToday {
                Button("今天") {
                    selectDay(Date())
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .help("回到今天")
            }
        }
    }

    // MARK: - 汇总

    @ViewBuilder
    private var summaryCard: some View {
        if scope == .week {
            summary(
                title: "本周",
                detail: "目标 \(weekTarget) 分钟 · 已过 \(elapsedWeekDays)/7 天",
                minutes: weekMinutes,
                target: weekTarget,
                count: weekRecords.count,
                stats: weekStats,
                calendarMinutes: weekCalendarMinutes
            )
        } else {
            summary(
                title: selectedDayIsToday ? "今天" : selectedDayTitle,
                detail: "目标 \(dailyTarget) 分钟",
                minutes: dayMinutes,
                target: dailyTarget,
                count: dayRecords.count,
                stats: dayStats,
                calendarMinutes: dayCalendarMinutes
            )
        }
    }

    private func summary(
        title: String,
        detail: String,
        minutes: Int,
        target: Int,
        count: Int,
        stats: [CategoryStat],
        calendarMinutes: Int
    ) -> some View {
        let rings = rings(for: stats)
        let closed = rings.filter(\.isClosed).count
        let completion = Int((Double(minutes) / Double(max(1, target)) * 100).rounded())

        return HStack(spacing: 22) {
            ActivityRingsView(rings: rings, size: 176) {
                VStack(spacing: 1) {
                    Text("\(completion)%")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .contentTransition(.numericText())

                    Text("\(minutes)/\(target)")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel("\(title)已专注 \(minutes) 分钟，目标 \(target) 分钟，完成 \(completion)%")

            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(minutes)")
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("分钟")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }

                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                if calendarMinutes > 0 {
                    Text("含日历 \(calendarMinutes) 分钟")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }

                HStack(spacing: 8) {
                    Text("完成 \(completion)%")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(accent)

                    Text("·")
                        .foregroundStyle(.tertiary)

                    Text("\(count) 个专注")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 2)

                if !rings.isEmpty {
                    ringsBadge(total: rings.count, closed: closed)
                        .padding(.top, 1)
                }

                Spacer(minLength: 0)
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(cardBackground)
    }

    /// 每个分类一圈：颜色跟随分类，各自按自己的目标闭合。
    private func rings(for stats: [CategoryStat]) -> [ActivityRing] {
        stats.compactMap { stat in
            guard stat.targetMinutes > 0 else { return nil }
            return ActivityRing(
                id: stat.id,
                color: stat.color,
                progress: Double(stat.minutes) / Double(stat.targetMinutes)
            )
        }
    }

    private func ringsBadge(total: Int, closed: Int) -> some View {
        let allClosed = total > 0 && closed == total

        return HStack(spacing: 5) {
            Image(systemName: allClosed ? "checkmark.circle.fill" : "circle.circle")
                .font(.system(size: 10, weight: .bold))

            Text(allClosed ? "全部 \(total) 圈闭合" : "\(closed)/\(total) 圈闭合")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
        }
        .foregroundStyle(allClosed ? accent : Color.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(allClosed ? accent.opacity(0.14) : Color.primary.opacity(0.06))
        )
        .animation(.easeOut(duration: 0.25), value: closed)
    }

    // MARK: - 本周每天

    private var weekCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("本周 · 每天")
                    .font(.subheadline.weight(.semibold))

                Spacer()

                Text("合计 \(weekMinutes) 分钟")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Chart(weekDays) { day in
                BarMark(
                    x: .value("日期", day.label),
                    y: .value("分钟", day.minutes)
                )
                .foregroundStyle(barColor(for: day))
                .cornerRadius(4)
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let label = value.as(String.self) {
                            Text(label)
                                .font(.caption2)
                                .foregroundStyle(highlightedWeekday == label ? accent : Color.secondary)
                        }
                    }
                }
            }
            .chartYAxis(.hidden)
            .chartXScale(domain: weekDays.map(\.label))
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            guard let plotFrame = proxy.plotFrame else { return }
                            let x = location.x - geometry[plotFrame].origin.x
                            guard let label: String = proxy.value(atX: x),
                                  let day = weekDays.first(where: { $0.label == label })
                            else { return }
                            selectDay(day.start)
                        }
                }
            }
            .frame(height: 112)
            .help("点柱子查看那一天的统计")
        }
        .padding(16)
        .background(cardBackground)
    }

    private func barColor(for day: DayStat) -> Color {
        if scope == .day {
            return day.isSelected ? accent : accent.opacity(0.22)
        }
        if day.isToday {
            return accent
        }
        return accent.opacity(day.isFuture ? 0.08 : 0.35)
    }

    // MARK: - 分类

    private var categoryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(scope == .week ? "本周 · 分类" : "\(selectedDayTitle) · 分类")
                    .font(.subheadline.weight(.semibold))

                Spacer()

                Text("完成度")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            VStack(spacing: 12) {
                ForEach(currentStats) { stat in
                    categoryRow(stat)
                }
            }
        }
        .padding(16)
        .background(cardBackground)
    }

    private func categoryRow(_ stat: CategoryStat) -> some View {
        let progress = goalProgress(stat)
        let closed = stat.targetMinutes > 0 && stat.minutes >= stat.targetMinutes

        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: stat.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(stat.color)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(stat.color.opacity(0.13)))

                Text(stat.name)
                    .font(.callout)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text(stat.targetMinutes > 0 ? "\(stat.minutes) / \(stat.targetMinutes) 分钟" : "\(stat.minutes) 分钟")
                    .font(.caption)
                    .foregroundStyle(closed ? Color.primary : .secondary)
                    .monospacedDigit()

                Text(stat.targetMinutes > 0 ? percent(progress) : "—")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(closed ? stat.color : .secondary)
                    .monospacedDigit()
                    .frame(width: 38, alignment: .trailing)

                Group {
                    if closed {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(stat.color)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 14, height: 14)
                .accessibilityHidden(true)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [stat.color.opacity(0.7), stat.color],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, geometry.size.width * progress))
                        .shadow(color: stat.color.opacity(closed ? 0.35 : 0), radius: 3)
                }
            }
            .frame(height: 7)
            .animation(.easeOut(duration: 0.35), value: progress)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            stat.targetMinutes > 0
                ? "\(stat.name) \(stat.minutes) 分钟，目标 \(stat.targetMinutes) 分钟\(closed ? "，已闭合" : "")"
                : "\(stat.name) \(stat.minutes) 分钟，无目标"
        )
    }

    private func goalProgress(_ stat: CategoryStat) -> Double {
        guard stat.targetMinutes > 0 else { return 0 }
        return min(1, Double(stat.minutes) / Double(stat.targetMinutes))
    }

    // MARK: - 日期

    private var todayStart: Date {
        FocusDay.start(of: Date())
    }

    /// 本周第一天（周一）的专注日起点。
    private var weekStart: Date {
        let calendar = Calendar.current
        // weekday: 1 = 周日, 2 = 周一 … 7 = 周六
        let weekday = calendar.component(.weekday, from: todayStart)
        let daysFromMonday = (weekday + 5) % 7
        return calendar.date(byAdding: .day, value: -daysFromMonday, to: todayStart) ?? todayStart
    }

    /// 本周 7 天的专注日起点，周一到周日。
    private var weekDayStarts: [Date] {
        let calendar = Calendar.current
        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: weekStart)
        }
    }

    /// 本周已经过去的天数（含今天），本周目标按这个天数折算。
    private var elapsedWeekDays: Int {
        max(1, weekDayStarts.filter { $0 <= todayStart }.count)
    }

    private var weekRangeText: String {
        guard let last = weekDayStarts.last else { return "" }
        return "\(Self.monthDayFormatter.string(from: weekStart)) – \(Self.monthDayFormatter.string(from: last))"
    }

    private var selectedDayIsToday: Bool {
        Calendar.current.isDate(selectedDay, inSameDayAs: todayStart)
    }

    private var selectedDayTitle: String {
        if selectedDayIsToday {
            return "今天 · \(Self.monthDayFormatter.string(from: selectedDay))"
        }
        return "\(Self.monthDayFormatter.string(from: selectedDay)) · \(Self.weekdayFormatter.string(from: selectedDay))"
    }

    private var canSelectPreviousDay: Bool {
        selectedDay > weekStart
    }

    private var canSelectNextDay: Bool {
        selectedDay < todayStart
    }

    private func shiftSelectedDay(by days: Int) {
        let calendar = Calendar.current
        guard let day = calendar.date(byAdding: .day, value: days, to: selectedDay) else { return }
        selectDay(day)
    }

    private func selectDay(_ day: Date) {
        let start = FocusDay.start(of: day)
        selectedDay = min(max(start, weekStart), todayStart)
        scope = .day
    }

    // MARK: - 本周分天数据

    private var weekDays: [DayStat] {
        let calendar = Calendar.current
        return weekDayStarts.enumerated().compactMap { offset, day in
            guard offset < Self.weekdayLabels.count else { return nil }
            let isToday = calendar.isDate(day, inSameDayAs: todayStart)
            let isSelected = calendar.isDate(day, inSameDayAs: selectedDay)
            return DayStat(
                id: day,
                start: day,
                label: Self.weekdayLabels[offset],
                minutes: isFuture(day) ? 0 : records(on: day).reduce(0) { $0 + $1.minutes },
                isToday: isToday,
                isSelected: isSelected,
                isFuture: isFuture(day)
            )
        }
    }

    private func isFuture(_ day: Date) -> Bool {
        day > todayStart
    }

    private var highlightedWeekday: String? {
        if scope == .day {
            return weekDays.first(where: \.isSelected)?.label
        }
        return weekDays.first(where: \.isToday)?.label
    }

    private var weekRecords: [SessionRecord] {
        weekDayStarts.flatMap { records(on: $0) }
    }

    private var weekMinutes: Int {
        weekRecords.reduce(0) { $0 + $1.minutes }
    }

    /// 本周目标：日均目标 × 已过天数，避免周初就被满周目标压住。
    private var weekTarget: Int {
        dailyTarget * elapsedWeekDays
    }

    private var weekStats: [CategoryStat] {
        stats(for: weekRecords, targetMinutes: weekTarget)
    }

    private var dayRecords: [SessionRecord] {
        records(on: selectedDay)
    }

    private var dayMinutes: Int {
        dayRecords.reduce(0) { $0 + $1.minutes }
    }

    private var dayStats: [CategoryStat] {
        stats(for: dayRecords, targetMinutes: dailyTarget)
    }

    private var currentStats: [CategoryStat] {
        scope == .week ? weekStats : dayStats
    }

    // MARK: - 日历补充

    private var dayCalendarMinutes: Int {
        calendarMinutes(on: selectedDay)
    }

    private var weekCalendarMinutes: Int {
        weekDayStarts.reduce(0) { $0 + calendarMinutes(on: $1) }
    }

    private func calendarMinutes(on day: Date) -> Int {
        let interval = FocusDay.interval(containing: day)
        return calendarEntries
            .compactMap { $0.clipped(to: interval)?.minutes }
            .reduce(0, +)
    }

    /// App 记录 + 日历补充。日历时段按专注日（4:00 分界）裁剪后再合并。
    private func records(on date: Date) -> [SessionRecord] {
        let interval = FocusDay.interval(containing: date)
        let calendarRecords = calendarEntries.compactMap { entry in
            entry.clipped(to: interval).map { clipped in
                SessionRecord(
                    completedAt: clipped.startDate,
                    minutes: clipped.minutes,
                    categoryID: clipped.categoryID,
                    categoryName: clipped.categoryName
                )
            }
        }
        return history.records(on: date) + calendarRecords
    }

    private func reloadCalendarEntries() {
        calendar.refresh()
        // 本周最多往回看 6 天，4:00 分界也不用额外多取。
        calendarEntries = self.calendar.focusEntries(
            from: FocusDay.start(offsetBy: -6, from: Date()),
            to: Date(),
            categories: categories.items
        )
    }

    private func stats(for records: [SessionRecord], targetMinutes: Int) -> [CategoryStat] {
        let totalRatio = categories.items.reduce(0) { $0 + max(0, $1.ratio) }
        let fallback = 1.0 / Double(max(1, categories.items.count))

        var buckets: [String: Bucket] = [:]
        for category in categories.items {
            let share = totalRatio > 0 ? max(0, category.ratio) / totalRatio : fallback
            buckets["cat-\(category.id)"] = Bucket(
                name: category.displayName,
                symbol: category.symbol,
                color: category.tint,
                minutes: 0,
                targetShare: share
            )
        }

        for record in records {
            let key = record.categoryID.map { "cat-\($0)" } ?? "other-\(record.categoryName)"
            if var bucket = buckets[key] {
                bucket.minutes += record.minutes
                buckets[key] = bucket
            } else {
                buckets[key] = Bucket(
                    name: record.categoryName,
                    symbol: "circle.dashed",
                    color: .gray,
                    minutes: record.minutes,
                    targetShare: 0
                )
            }
        }

        return buckets
            .map { key, bucket in
                CategoryStat(
                    id: key,
                    name: bucket.name,
                    symbol: bucket.symbol,
                    color: bucket.color,
                    minutes: bucket.minutes,
                    targetMinutes: Int((Double(targetMinutes) * bucket.targetShare).rounded()),
                    targetShare: bucket.targetShare
                )
            }
            .sorted { lhs, rhs in
                if lhs.targetShare == rhs.targetShare {
                    return lhs.minutes > rhs.minutes
                }
                return lhs.targetShare > rhs.targetShare
            }
    }

    private func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.primary.opacity(0.045))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            }
    }

    private static let weekdayLabels = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEE"
        return formatter
    }()

    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter
    }()
}

// MARK: - 数据类型

private enum StatsScope: Hashable {
    case week
    case day
}

private struct CategoryStat: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let color: Color
    let minutes: Int
    let targetMinutes: Int
    let targetShare: Double
}

private struct DayStat: Identifiable {
    let id: Date
    let start: Date
    let label: String
    let minutes: Int
    let isToday: Bool
    let isSelected: Bool
    let isFuture: Bool
}

private struct Bucket {
    let name: String
    let symbol: String
    let color: Color
    var minutes: Int
    let targetShare: Double
}
