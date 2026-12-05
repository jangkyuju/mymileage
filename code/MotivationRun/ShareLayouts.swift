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

enum ShareLayoutCatalog {
    /// 각 단위의 A 레이아웃은 무료, B–F는 Pro (흰/검 글자색은 모두 무료)
    static func isPro(_ variant: ShareLayoutVariant) -> Bool { variant != .a }

    static func variants(for kind: SharePeriodKind) -> [ShareLayoutVariant] {
        switch kind {
        case .run, .quarter:       return [.a, .b, .c, .d, .e]
        case .week, .month, .year: return [.a, .b, .c, .d, .e, .f]
        }
    }

    static func title(_ kind: SharePeriodKind, _ variant: ShareLayoutVariant) -> String {
        let names: [String]
        switch kind {
        case .run:     names = ["Hero", "Strip", "Mini Ring", "Side Gauge", "Editorial"]
        case .week:    names = ["Hero + Bars", "Split", "Compact", "Horizontal Bars", "Editorial", "Report"]
        case .month:   names = ["Goal Hero", "Calendar", "Cumulative", "Goal Met", "Ring Compact", "Report"]
        case .quarter: names = ["Month Lines", "Month Bars", "Fill Gauges", "Triple Rings", "In Progress"]
        case .year:    names = ["Stack", "Split", "Heatmap", "Month Rows", "Editorial", "Report"]
        }
        let i = ShareLayoutVariant.allCases.firstIndex(of: variant) ?? 0
        return i < names.count ? "\(variant.letter) · \(names[i])" : variant.letter
    }
}

enum ShareLayoutData {
    case run(RunShareSummary)
    case period(PeriodShareSummary)
}

/// 레이아웃 하나를 360×640 투명 카드로 그린다. 글자색은 environment(\.shareInk).
struct ShareLayoutView: View {
    let variant: ShareLayoutVariant
    let data: ShareLayoutData
    let context: ShareLayoutContext

    var body: some View {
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
    func goalNumber(_ v: Double) -> String {
        if goalType == .calories { return "\(Int(v.rounded()))" }
        return String(format: "%.1f", v)
    }
    func goalTargetText(_ p: ShareGoalProgress) -> String {
        let v = p.target
        if goalType == .calories || v == v.rounded() { return "\(Int(v.rounded()))" }
        return String(format: "%.1f", v)
    }
    /// "/ 115 km · 14%"
    func goalDetail(_ p: ShareGoalProgress) -> String {
        "/ \(goalTargetText(p)) \(goalUnit) · \(p.percent)%"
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

/// 세로 목표 게이지 (개별 Run D) — 바닥부터 채움
struct ShareVerticalGauge: View {
    let fraction: Double
    var width: CGFloat = 4
    var height: CGFloat = 230
    @Environment(\.shareInk) private var ink

    var body: some View {
        let w = px(width), h = px(height)
        ZStack(alignment: .bottom) {
            Rectangle().fill(ink.f4)
            Rectangle().fill(ink.fg).frame(height: h * CGFloat(min(max(fraction, 0), 1)))
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: w / 2))
    }
}

/// 요일 막대 7칸 + 요일 글자 (오늘 진하게, 아직 안 온 날 흐리게)
struct ShareWeekdayBars: View {
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext
    let height: CGFloat
    let barWidth: CGFloat
    var valueLabels: Bool = false
    var letterSize: CGFloat = 9
    var gap: CGFloat = 8

    var body: some View {
        let maxKm = max(p.days.map(\.distanceKm).max() ?? 0, 0.1)
        let items = p.days.map {
            ShareBarItem(value: $0.distanceKm, isFuture: $0.isFuture,
                         valueLabel: $0.distanceKm > 0 ? ctx.distance($0.distanceKm) : "")
        }
        let current = Set(p.days.indices.filter { p.days[$0].isCurrent })
        let future = Set(p.days.indices.filter { p.days[$0].isFuture })
        VStack(spacing: px(gap)) {
            ShareBarColumns(items: items, maxValue: maxKm, height: height, barWidth: barWidth,
                            showsValueLabels: valueLabels)
            ShareAxisLabels(labels: ShareLayoutContext.weekdayLetters.enumerated().map { ($0.offset, $0.element) },
                            slotCount: 7, size: letterSize, emphasized: current, dimmed: future)
        }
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
        case .d: sideGauge
        case .e: editorial
        default: hero
        }
    }

    private var timePace: some View {
        ShareStatRow(stats: [ShareStat(value: time, label: "Time"),
                             ShareStat(value: pace, suffix: ctx.paceSuffix, label: "Avg pace")])
    }

    // A · Hero — 거리가 주인공, 아래 월 목표
    private var hero: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: dateLabel)
                ShareHero(value: dist, unit: ctx.unitSymbol, size: 70, unitSize: 20).padding(.top, px(16))
                timePace.padding(.top, px(24))
                ShareGoalBlock(label: goalLabel, progress: s.monthGoal, ctx: ctx).padding(.top, px(26))
                ShareLabel(text: plusRun + " this run").padding(.top, px(9))
            }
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

    // C · Mini Ring — 날짜 + 작은 목표 링
    private var miniRing: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    ShareCornerText(top: ctx.format(s.session.date, "EEE"), bottom: ctx.format(s.session.date, "dd.MM.yyyy"))
                    Spacer(minLength: px(8))
                    HStack(spacing: px(12)) {
                        VStack(alignment: .trailing, spacing: px(3)) {
                            ShareLabel(text: goalLabel)
                            (Text(ctx.goalNumber(s.monthGoal.current)).font(ShareType.font(.semiBold, 10)).foregroundColor(ink.fg)
                             + Text(" / \(ctx.goalTargetText(s.monthGoal)) \(ctx.goalUnit)").font(ShareType.font(.light, 10)).foregroundColor(ink.f2))
                                .fixedSize()
                        }
                        ZStack {
                            ShareRing(fraction: s.monthGoal.fraction, diameter: 64, lineWidth: 4)
                            Text("\(s.monthGoal.percent)%")
                                .font(ShareType.font(.extraBold, 15))
                                .tracking(ShareType.tracking(-0.03, 15))
                                .foregroundColor(ink.fg)
                        }
                    }
                }
                ShareHero(value: dist, unit: ctx.unitSymbol, size: 73, unitSize: 20).padding(.top, px(26))
                timePace.padding(.top, px(24))
            }
        }
    }

    // D · Side Gauge — 왼쪽 세로 게이지 = 월 목표
    private var sideGauge: some View {
        ShareCard {
            HStack(alignment: .top, spacing: px(18)) {
                ShareVerticalGauge(fraction: s.monthGoal.fraction)
                VStack(alignment: .leading, spacing: 0) {
                    ShareLabel(text: goalLabel)
                    (Text("\(s.monthGoal.percent)% ").font(ShareType.font(.extraBold, 22)).foregroundColor(ink.fg)
                     + Text("· \(ctx.goalNumber(s.monthGoal.current)) / \(ctx.goalTargetText(s.monthGoal)) \(ctx.goalUnit)")
                        .font(ShareType.font(.light, 13)).foregroundColor(ink.f2))
                        .fixedSize()
                        .padding(.top, px(6))
                    ShareLabel(text: plusRun + " this run").padding(.top, px(6))
                    Spacer(minLength: px(16))
                    ShareLabel(text: dateLabel)
                    ShareHero(value: dist, unit: ctx.unitSymbol, size: 56, unitSize: 15).padding(.top, px(14))
                    timePace.padding(.top, px(20))
                }
            }
            .frame(height: px(230))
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
        case .b: split
        case .c: compact
        case .d: horizontal
        case .e: editorial
        case .f: report
        default: heroBars
        }
    }

    @ViewBuilder private var goalBlock: some View {
        if let goal { ShareGoalBlock(label: goalLabel, progress: goal.progress, ctx: ctx) }
    }

    // A · Hero + Bars
    private var heroBars: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: rangeLabel)
                ShareHero(value: hero, unit: ctx.unitSymbol, size: 59, unitSize: 17).padding(.top, px(14))
                stats.padding(.top, px(20))
                ShareWeekdayBars(p: p, ctx: ctx, height: 72, barWidth: 16, valueLabels: true).padding(.top, px(20))
                goalBlock.padding(.top, px(20))
            }
        }
    }

    // B · Split — 숫자는 위, 막대·목표는 아래
    private var split: some View {
        ShareCard(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: rangeLabel)
                ShareHero(value: hero, unit: ctx.unitSymbol, size: 45, unitSize: 14).padding(.top, px(14))
                stats.padding(.top, px(18))
                Spacer(minLength: px(16))
                ShareWeekdayBars(p: p, ctx: ctx, height: 110, barWidth: 18, valueLabels: true)
                goalBlock.padding(.top, px(20))
            }
        }
    }

    // C · Compact — 숫자 옆 작은 요일 막대
    private var compact: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: rangeLabel)
                HStack(alignment: .bottom) {
                    ShareHero(value: hero, unit: ctx.unitSymbol, size: 41, unitSize: 13)
                    Spacer(minLength: px(8))
                    ShareWeekdayBars(p: p, ctx: ctx, height: 40, barWidth: 8, letterSize: 7.5, gap: 5)
                        .frame(width: px(112))
                }
                .padding(.top, px(12))
                ShareStatRow(stats: ctx.periodStats(p.totals), gap: 18).padding(.top, px(16))
                goalBlock.padding(.top, px(16))
            }
        }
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

    // E · Editorial — 아웃라인 숫자 + 모서리 기간·횟수
    private var editorial: some View {
        var iso = Calendar(identifier: .iso8601)
        iso.timeZone = ctx.calendar.timeZone // 사용자 시간대 기준 주 번호
        let week = iso.component(.weekOfYear, from: p.interval.start)
        return ShareCard(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    ShareCornerText(top: "Week \(week)", bottom: rangeShort)
                    Spacer()
                    ShareCornerText(top: "Runs", bottom: String(format: "%02d", p.totals.runs), alignment: .trailing)
                }
                Spacer(minLength: px(16))
                ShareLabel(text: ctx.unitWord)
                ShareOutlineText(text: hero, size: 87).padding(.top, px(14))
                ShareRule().padding(.top, px(20))
                ShareSplitRow(left: ShareFormat.shortDuration(minutes: p.totals.durationMinutes),
                              right: ctx.pace(p.totals) + " " + ctx.paceSuffix).padding(.top, px(12))
                ShareWeekdayBars(p: p, ctx: ctx, height: 34, barWidth: 4, letterSize: 8, gap: 6).padding(.top, px(18))
                goalBlock.padding(.top, px(20))
            }
        }
    }

    // F · Report
    private var report: some View {
        ShareReportLayout(header: ctx.format(p.interval.start, "MMM d") + " – " + ctx.format(ctx.lastMoment(p), "MMM d, yyyy"),
                          totals: p.totals, ctx: ctx,
                          valuesKm: p.days.map(\.distanceKm),
                          averageKm: p.totals.avgDistancePerRunKm,
                          xLabels: ShareLayoutContext.weekdayLetters.enumerated().map { ($0.offset, $0.element) },
                          barWidth: 16)
    }
}

/// 가로 막대 한 줄: 라벨 · 막대 · 값 (주간 D, 연간 D)
struct ShareHBarRow: View {
    let label: String
    var labelWidth: CGFloat = 22
    var labelSize: CGFloat = 8
    let fraction: Double
    let value: String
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
                .frame(width: px(30), alignment: .trailing)
        }
        .frame(height: px(rowHeight))
        .opacity(isFuture ? 0.5 : 1)
    }
}
