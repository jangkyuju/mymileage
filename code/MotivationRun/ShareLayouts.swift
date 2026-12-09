//
//  ShareLayouts.swift
//  MotivationRun
//
//  공유 화면 레이아웃 목록 + 개별 Run / 주간 레이아웃.
//  기준: 디자인 캔버스 "Run Share Layouts" › 확정 정보 v3 (A–E, 주·월·연은 F · Report 추가).
//  월간·분기·연간은 ShareLayoutsPeriods.swift.
//
//  카드 안 글자는 디자인과 같이 영어(대문자 라벨)로 고정한다. 번역은 7단계에서.
//

import SwiftUI

fileprivate func px(_ v: CGFloat) -> CGFloat { ShareCanvas.d(v) }

// MARK: - Registry

enum ShareLayoutVariant: String, CaseIterable, Identifiable {
    case a, b, c, d, e, f
    var id: String { rawValue }
    var letter: String { rawValue.uppercased() }
}

/// 공유 탭의 레이아웃 하나: Quiet 카드 또는 기존 앱 레이아웃(A–F 중 남긴 것)
enum ShareLayoutID: Hashable, Identifiable {
    case quiet(QuietLayout)
    case app(ShareLayoutVariant)

    var id: String {
        switch self {
        case .quiet(let q): return q.rawValue
        case .app(let v):   return "app-" + v.rawValue
        }
    }
}

enum ShareLayoutCatalog {
    /// 단위마다 앞의 두 장은 무료, 나머지는 Pro (흰/검 글자색은 모두 무료)
    static let freeCount = 2

    /// Quiet 카드가 먼저, 그다음 기존 레이아웃
    static func layouts(for kind: SharePeriodKind) -> [ShareLayoutID] {
        switch kind {
        case .run:
            return [.r1, .r2, .r3, .r4, .r5, .r10, .r11, .r12].map(ShareLayoutID.quiet)
                + [.b, .c, .e].map(ShareLayoutID.app)
        case .week:
            return [.w1, .w2, .w3, .w4, .w5, .w12].map(ShareLayoutID.quiet)
                + [.d].map(ShareLayoutID.app)
        case .month:
            return [.m1, .m2, .m3, .m4, .m5, .m6, .m7, .m8, .m9, .m11, .m12].map(ShareLayoutID.quiet)
                + [.b, .c, .d, .e, .f].map(ShareLayoutID.app)
        case .quarter:
            return [.q1, .q2, .q3, .q4, .q5, .q6, .q9, .q10, .q11, .q12].map(ShareLayoutID.quiet)
                + [.c, .d, .e].map(ShareLayoutID.app)
        case .year:
            return [.y1, .y2, .y3, .y5, .y6, .y7, .y8, .y9, .y10, .y11, .y12].map(ShareLayoutID.quiet)
                + [.b, .c, .d, .f].map(ShareLayoutID.app)
        }
    }

    static func isPro(_ layout: ShareLayoutID, in kind: SharePeriodKind) -> Bool {
        (layouts(for: kind).firstIndex(of: layout) ?? 0) >= freeCount
    }

    static func name(_ layout: ShareLayoutID, in kind: SharePeriodKind) -> String {
        info(layout, kind).name
    }

    /// 카드에 담긴 정보 ("Distance · Date")
    static func facts(_ layout: ShareLayoutID, in kind: SharePeriodKind) -> String {
        info(layout, kind).facts
    }

    private static func info(_ layout: ShareLayoutID, _ kind: SharePeriodKind) -> (name: String, facts: String) {
        switch layout {
        case .quiet(let q):
            return quietInfo[q] ?? (q.rawValue, "")
        case .app(let v):
            return appInfo["\(kind.rawValue)-\(v.rawValue)"] ?? (v.letter, "")
        }
    }

    private static let quietInfo: [QuietLayout: (name: String, facts: String)] = [
        .r1: ("Distance", "Distance"), .r2: ("Dated", "Distance · Date"), .r3: ("Clock", "Time · Distance"),
        .r4: ("Pace", "Pace"), .r5: ("Trio", "Distance · Time · Pace"), .r10: ("Morning", "Start time · Distance"),
        .r11: ("Run no.", "Run count · Distance"), .r12: ("Toward goal", "Distance · Month goal"),
        .w1: ("Total", "Distance"), .w2: ("Seven days", "Run days"), .w3: ("Total + days", "Distance · Run days"),
        .w4: ("Daily bars", "Daily distance"), .w5: ("Ledger", "Daily distance · Total"), .w12: ("Month share", "Week · Month goal"),
        .m1: ("Total", "Distance"), .m2: ("Month name", "Month · Distance"), .m3: ("Run days", "Run days"),
        .m4: ("Calendar", "Run days · Distance"), .m5: ("Active days", "Days run"), .m6: ("Daily bars", "Daily distance"),
        .m7: ("Weeks", "Weekly distance"), .m8: ("Goal ring", "Goal %"), .m9: ("Goal line", "Cumulative · Goal"),
        .m11: ("Totals", "Distance · Runs · Time"), .m12: ("vs last month", "Distance · Last month"),
        .q1: ("Total", "Distance"), .q2: ("Three months", "Monthly distance"), .q3: ("Goals hit", "Monthly goals"),
        .q4: ("13 weeks", "Weekly distance"), .q5: ("Heatmap", "Run days"), .q6: ("Best month", "Best month · Distance"),
        .q9: ("Climb", "Cumulative distance"), .q10: ("Longest", "Longest run"), .q11: ("Totals", "Distance · Runs · Time"),
        .q12: ("vs last quarter", "Distance · Last quarter"),
        .y1: ("Total", "Distance"), .y2: ("Months", "Monthly distance"), .y3: ("Year in dots", "Run days"),
        .y5: ("Marathons", "Distance as marathons"), .y6: ("Best month", "Best month · Distance"), .y7: ("Longest", "Longest run"),
        .y8: ("Active days", "Days run"), .y9: ("Climb", "Cumulative distance"), .y10: ("Ledger", "Monthly distance · Total"),
        .y11: ("Totals", "Distance · Runs · Time"), .y12: ("vs last year", "Distance · Last year"),
    ]

    private static let appInfo: [String: (name: String, facts: String)] = [
        "run-b": ("Strip", "Distance · Time · Pace"),
        "run-c": ("Mini ring", "Distance · Month goal"),
        "run-e": ("Editorial", "Distance · Time · Pace"),
        "week-d": ("Horizontal bars", "Daily distance"),
        "month-b": ("Calendar tiles", "Daily intensity"),
        "month-c": ("Cumulative", "Cumulative · Goal"),
        "month-d": ("Goal met", "Goal · Daily bars"),
        "month-e": ("Ring compact", "Goal ring · Daily strip"),
        "month-f": ("Report", "Daily bars · Average"),
        "quarter-c": ("Fill gauges", "Monthly goals"),
        "quarter-d": ("Triple rings", "Monthly goals"),
        "quarter-e": ("In progress", "This month's goal"),
        "year-b": ("Split", "Goal · Run days"),
        "year-c": ("Heatmap", "Month × day"),
        "year-d": ("Month rows", "Monthly distance"),
        "year-f": ("Report", "Monthly bars · Average"),
    ]
}

enum ShareLayoutData {
    case run(RunShareSummary)
    case period(PeriodShareSummary)
}

/// 레이아웃 하나를 360×640 투명 카드로 그린다. 글자색은 environment(\.shareInk).
struct ShareLayoutView: View {
    let layout: ShareLayoutID
    let data: ShareLayoutData
    let context: ShareLayoutContext

    var body: some View {
        switch layout {
        case .quiet(let q):
            QuietShareLayoutView(layout: q, data: data, context: context)
        case .app(let variant):
            switch data {
            case .run(let summary):
                RunShareLayouts(variant: variant, s: summary, ctx: context)
            case .period(let p):
                switch p.kind {
                case .week:    WeekShareLayouts(variant: variant, p: p, ctx: context)
                case .month:   MonthShareLayouts(variant: variant, p: p, ctx: context)
                case .quarter: QuarterShareLayouts(variant: variant, p: p, ctx: context)
                case .year:    YearShareLayouts(variant: variant, p: p, ctx: context)
                case .run:     EmptyView()
                }
            }
        }
    }
}

// MARK: - Date formatter cache

/// DateFormatter는 만들기 비싸서 형식·언어·시간대별로 한 번만 만든다.
enum ShareDateFormats {
    private static var cache: [String: DateFormatter] = [:]
    private static let lock = NSLock()

    static func formatter(key: String, make: () -> DateFormatter) -> DateFormatter {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[key] { return cached }
        let created = make()
        cache[key] = created
        return created
    }
}

// MARK: - Context (단위·목표·날짜 형식)

struct ShareLayoutContext {
    let unit: DistanceUnit
    let goalType: GoalType
    var calendar: Calendar = .current

    var unitSymbol: String { unit.symbol }
    var unitWord: String { unit == .km ? "Kilometers" : "Miles" }
    var paceSuffix: String { "/" + unit.symbol }

    func distance(_ km: Double, decimals: Int = 1) -> String {
        ShareFormat.distance(km, unit: unit, decimals: decimals)
    }
    func pace(_ totals: ShareTotals) -> String {
        ShareFormat.pace(minPerKm: totals.paceMinPerKm, unit: unit)
    }

    // 목표 표시 (거리 목표는 사용자 단위, 칼로리 kcal, 시간 hr)
    var goalUnit: String {
        switch goalType {
        case .distance: return unit.symbol
        case .calories: return "kcal"
        case .duration: return "hr"
        }
    }
    func forGoal(_ type: GoalType) -> ShareLayoutContext {
        ShareLayoutContext(unit: unit, goalType: type, calendar: calendar)
    }
    func goalNumber(_ v: Double) -> String {
        if goalType == .calories { return "\(Int(v.rounded()))" }
        return String(format: "%.1f", v)
    }
    func goalTargetText(_ p: ShareGoalProgress) -> String {
        let v = p.target
        // 마일 목표는 km로 저장했다 되돌리며 49.99999처럼 될 수 있다
        if p.type == .calories || abs(v - v.rounded()) < 0.005 { return String(format: "%.0f", v) }
        return String(format: "%.1f", v)
    }
    /// "/ 115 km · 14%"
    func goalDetail(_ p: ShareGoalProgress) -> String {
        "/ \(goalTargetText(p)) \(forGoal(p.type).goalUnit) · \(p.percent)%"
    }

    // 날짜 (카드 글자는 영어 고정)
    func format(_ date: Date, _ pattern: String) -> String {
        let cal = calendar
        return ShareDateFormats.formatter(key: "posix|\(pattern)|\(cal.identifier)|\(cal.timeZone.identifier)") {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.calendar = cal
            f.timeZone = cal.timeZone
            f.dateFormat = pattern
            return f
        }.string(from: date)
    }
    func monthGoalLabel(_ monthStart: Date) -> String { format(monthStart, "MMM") + " goal" }
    func lastMoment(_ p: PeriodShareSummary) -> Date { p.interval.end.addingTimeInterval(-1) }

    /// 기간 지표 3개 (Runs · Time · Avg pace)
    func periodStats(_ t: ShareTotals, withPace: Bool = true) -> [ShareStat] {
        var stats = [ShareStat(value: "\(t.runs)", label: "Runs"),
                     ShareStat(value: ShareFormat.shortDuration(minutes: t.durationMinutes), label: "Time")]
        if withPace { stats.append(ShareStat(value: pace(t), suffix: paceSuffix, label: "Avg pace")) }
        return stats
    }

    static let weekdayLetters = ["M", "T", "W", "T", "F", "S", "S"]
    static let monthLetters = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
}

// MARK: - Shared blocks

/// 목표 헤더 + 목표 막대 (원점부터 채움)
struct ShareGoalBlock: View {
    let label: String
    let progress: ShareGoalProgress
    let ctx: ShareLayoutContext
    var gap: CGFloat = 9

    var body: some View {
        VStack(alignment: .leading, spacing: px(gap)) {
            ShareGoalHeader(label: label, value: ctx.goalNumber(progress.current), detail: ctx.goalDetail(progress))
            ShareGoalBar(fraction: progress.fraction)
        }
    }
}

/// 모서리 두 줄 글자 (TUE / 06.10.2026, WEEK 41 / 10/5 – 10/11, RUNS / 02)
struct ShareCornerText: View {
    let top: String
    let bottom: String
    var alignment: HorizontalAlignment = .leading
    @Environment(\.shareInk) private var ink

    var body: some View {
        VStack(alignment: alignment, spacing: px(4)) {
            Text(top.uppercased())
                .font(ShareType.font(.extraBold, 13))
                .tracking(ShareType.tracking(0.3, 13))
            Text(bottom)
                .font(ShareType.font(.light, 13))
                .tracking(ShareType.tracking(0.06, 13))
        }
        .foregroundColor(ink.fg)
        .lineLimit(1)
        .fixedSize()
    }
}

struct ShareRule: View {
    @Environment(\.shareInk) private var ink
    var body: some View { Rectangle().fill(ink.f3).frame(height: 1) }
}

/// "44:48 ............ 5'36" /km" 한 줄 (Editorial)
struct ShareSplitRow: View {
    let left: String
    let right: String
    @Environment(\.shareInk) private var ink
    var body: some View {
        HStack {
            Text(left)
            Spacer()
            Text(right)
        }
        .font(ShareType.font(.semiBold, 12))
        .monospacedDigit()
        .foregroundColor(ink.fg)
    }
}

/// F · Report — 리포트 화면 스타일 (주·월·연 공통)
struct ShareReportLayout: View {
    let header: String
    let totals: ShareTotals
    let ctx: ShareLayoutContext
    /// 칸별 거리 (km)
    let valuesKm: [Double]
    /// 평균선 (km)
    let averageKm: Double
    let xLabels: [(index: Int, text: String)]
    let barWidth: CGFloat
    @Environment(\.shareInk) private var ink

    var body: some View {
        let conv = ctx.unit.conversionFromKm
        let values = valuesKm.map { $0 * conv }
        let average = averageKm * conv
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: px(7)) {
                    Text(header)
                        .font(ShareType.font(.semiBold, 13))
                        .tracking(ShareType.tracking(-0.01, 13))
                        .foregroundColor(ink.fg)
                    ShareChevron()
                }
                Text(ctx.distance(totals.distanceKm))
                    .font(ShareType.font(.extraBold, 70))
                    .tracking(ShareType.tracking(-0.045, 70))
                    .monospacedDigit()
                    .foregroundColor(ink.fg)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.top, px(20))
                Text(ctx.unitWord)
                    .font(ShareType.font(.regular, 12))
                    .foregroundColor(ink.f2)
                    .padding(.top, px(6))
                HStack(alignment: .top, spacing: px(30)) {
                    ShareReportStat(value: "\(totals.runs)", label: "Runs")
                    ShareReportStat(value: ctx.pace(totals).replacingOccurrences(of: "\"", with: "''"), label: "Avg. Pace")
                    ShareReportStat(value: ShareFormat.clock(minutes: totals.durationMinutes), label: "Time")
                }
                .padding(.top, px(22))
                ShareReportChart(values: values,
                                 ticks: ShareReportChart.niceTicks(maxValue: max(values.max() ?? 0, average)),
                                 average: average,
                                 averageLabel: String(format: "%.1f", average),
                                 unitSymbol: ctx.unitSymbol,
                                 barWidth: barWidth,
                                 xLabels: xLabels)
                    .padding(.top, px(30))
            }
        }
    }
}

struct ShareChevron: View {
    @Environment(\.shareInk) private var ink
    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: px(1), y: px(1)))
            p.addLine(to: CGPoint(x: px(5.5), y: px(5.5)))
            p.addLine(to: CGPoint(x: px(10), y: px(1)))
        }
        .stroke(ink.fg, style: StrokeStyle(lineWidth: px(1.8), lineCap: .round, lineJoin: .round))
        .frame(width: px(11), height: px(7))
    }
}

// MARK: - 1 · 개별 Run

struct RunShareLayouts: View {
    let variant: ShareLayoutVariant
    let s: RunShareSummary
    let ctx: ShareLayoutContext
    @Environment(\.shareInk) private var ink

    private var km: Double { s.session.distanceKm }
    private var dateLabel: String { ctx.format(s.session.date, "EEE · dd MMM yyyy") }
    private var dist: String { ctx.distance(km, decimals: 2) }
    private var time: String { ShareFormat.clock(minutes: s.session.durationMinutes) }
    private var pace: String { ShareFormat.pace(minPerKm: s.session.paceMinPerKm, unit: ctx.unit) }
    private var goalLabel: String { ctx.monthGoalLabel(s.monthStart) }
    private var plusRun: String { "+\(ctx.distance(km)) \(ctx.unitSymbol)" }

    var body: some View {
        switch variant {
        case .b: strip
        case .c: miniRing
        case .e: editorial
        default: EmptyView()
        }
    }

    // B · Strip — 한 줄 띠
    private var strip: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: dateLabel)
                HStack(alignment: .bottom) {
                    ShareHero(value: dist, unit: ctx.unitSymbol, size: 42, unitSize: 13)
                    Spacer(minLength: px(8))
                    ShareStatRow(stats: [ShareStat(value: time, label: "Time"),
                                         ShareStat(value: pace, label: "Pace " + ctx.paceSuffix)], gap: 16)
                }
                .padding(.top, px(12))
                ShareGoalBlock(label: goalLabel + " · " + plusRun, progress: s.monthGoal, ctx: ctx).padding(.top, px(18))
            }
        }
    }

    // C · Mini Ring — 거리 + 월 목표 링만
    private var miniRing: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    ShareRing(fraction: s.monthGoal.fraction, diameter: 64, lineWidth: 4)
                    Text("\(s.monthGoal.percent)%")
                        .font(ShareType.font(.extraBold, 15))
                        .tracking(ShareType.tracking(-0.03, 15))
                        .foregroundColor(ink.fg)
                }
                ShareHero(value: dist, unit: ctx.unitSymbol, size: 73, unitSize: 20).padding(.top, px(26))
            }
        }
    }

    // E · Editorial — 아웃라인 숫자
    private var editorial: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareCornerText(top: ctx.format(s.session.date, "EEE"), bottom: ctx.format(s.session.date, "dd.MM.yyyy"))
                ShareLabel(text: ctx.unitWord).padding(.top, px(24))
                ShareOutlineText(text: dist, size: 87).padding(.top, px(14))
                ShareRule().padding(.top, px(20))
                ShareSplitRow(left: time, right: pace + " " + ctx.paceSuffix).padding(.top, px(12))
                ShareGoalBlock(label: goalLabel + " · " + plusRun, progress: s.monthGoal, ctx: ctx).padding(.top, px(24))
            }
        }
    }
}

// MARK: - 2 · 주간

struct WeekShareLayouts: View {
    let variant: ShareLayoutVariant
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext
    @Environment(\.shareInk) private var ink

    private var rangeShort: String {
        ctx.format(p.interval.start, "M/d") + " – " + ctx.format(ctx.lastMoment(p), "M/d")
    }
    private var rangeLabel: String { rangeShort + " · " + ctx.format(p.interval.start, "yyyy") }
    private var hero: String { ctx.distance(p.totals.distanceKm) }
    private var goal: ShareMonthGoal? { p.monthGoals.first }
    private var goalLabel: String {
        guard let goal else { return "" }
        let base = ctx.monthGoalLabel(goal.monthStart)
        return p.isInProgress ? base + " · to " + ctx.format(p.asOf, "M/d") : base
    }
    private var stats: ShareStatRow { ShareStatRow(stats: ctx.periodStats(p.totals)) }

    var body: some View {
        switch variant {
        case .d: horizontal
        default: EmptyView()
        }
    }

    @ViewBuilder private var goalBlock: some View {
        if let goal { ShareGoalBlock(label: goalLabel, progress: goal.progress, ctx: ctx) }
    }

    // D · Horizontal Bars — 요일을 가로 막대로
    private var horizontal: some View {
        let maxKm = max(p.days.map(\.distanceKm).max() ?? 0, 0.1)
        return ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: rangeLabel)
                ShareHero(value: hero, unit: ctx.unitSymbol, size: 50, unitSize: 15).padding(.top, px(14))
                stats.padding(.top, px(20))
                VStack(spacing: px(5)) {
                    ForEach(Array(p.days.enumerated()), id: \.offset) { i, day in
                        ShareHBarRow(label: ShareLayoutContext.weekdayLetters[i % 7],
                                     labelWidth: 10, labelSize: 8.5,
                                     fraction: day.distanceKm / maxKm,
                                     value: day.distanceKm > 0 ? ctx.distance(day.distanceKm) : "",
                                     isFuture: day.isFuture,
                                     labelColor: day.isCurrent ? ink.fg : (day.isFuture ? ink.f3 : ink.f2))
                    }
                }
                .padding(.top, px(20))
                goalBlock.padding(.top, px(20))
            }
        }
    }

}

/// 가로 막대 한 줄: 라벨 · 막대 · 값 (주간 D, 연간 D)
struct ShareHBarRow: View {
    let label: String
    var labelWidth: CGFloat = 22
    var labelSize: CGFloat = 8
    let fraction: Double
    let value: String
    var valueWidth: CGFloat = 30
    var isFuture: Bool = false
    var labelColor: Color? = nil
    var barHeight: CGFloat = 5
    var rowHeight: CGFloat = 10
    @Environment(\.shareInk) private var ink

    var body: some View {
        HStack(spacing: px(10)) {
            Text(label)
                .font(ShareType.font(.bold, labelSize))
                .tracking(ShareType.tracking(0.08, labelSize))
                .foregroundColor(labelColor ?? ink.f2)
                .frame(width: px(labelWidth), alignment: .leading)
            GeometryReader { geo in
                let f = CGFloat(min(max(fraction, 0), 1))
                ZStack(alignment: .leading) {
                    Capsule().fill(ink.f4)
                    Capsule().fill(ink.fg).frame(width: f > 0 ? max(geo.size.width * f, px(barHeight)) : 0)
                }
                .frame(height: px(barHeight))
                .frame(maxHeight: .infinity)
            }
            Text(value)
                .font(ShareType.font(.bold, 10))
                .monospacedDigit()
                .foregroundColor(ink.fg)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: px(valueWidth), alignment: .trailing)
        }
        .frame(height: px(rowHeight))
        .opacity(isFuture ? 0.5 : 1)
    }
}
