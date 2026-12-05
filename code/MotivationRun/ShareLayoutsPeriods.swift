//
//  ShareLayoutsPeriods.swift
//  MotivationRun
//
//  공유 화면 레이아웃 — 월간 / 분기 / 연간.
//  기준: 디자인 캔버스 "Run Share Layouts" › 확정 정보 v3.
//
//  월별 목표 그림(막대·게이지·링)은 목표 단위(거리 목표면 km/mi, 칼로리 kcal, 시간 hr)로 그린다.
//

import SwiftUI

fileprivate func px(_ v: CGFloat) -> CGFloat { ShareCanvas.d(v) }

// MARK: - Shared period pieces

/// "16.8 / 115 km" (디자인 .sub: 22px 800 + 14px light)
struct ShareGoalSub: View {
    let progress: ShareGoalProgress
    let ctx: ShareLayoutContext
    @Environment(\.shareInk) private var ink

    var body: some View {
        (Text(ctx.goalNumber(progress.current) + " ")
            .font(ShareType.font(.extraBold, 22))
            .foregroundColor(ink.fg)
         + Text("/ \(ctx.goalTargetText(progress)) \(ctx.goalUnit)")
            .font(ShareType.font(.light, 14))
            .foregroundColor(ink.f2))
            .tracking(ShareType.tracking(-0.03, 22))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }
}

/// 일별 막대 (월간 D·E) + 양 끝 날짜
struct ShareDailyStrip: View {
    let p: PeriodShareSummary
    let height: CGFloat
    let barWidth: CGFloat

    var body: some View {
        let maxKm = max(p.days.map(\.distanceKm).max() ?? 0, 0.1)
        VStack(spacing: px(8)) {
            ShareBarColumns(items: p.days.map { ShareBarItem(value: $0.distanceKm, isFuture: $0.isFuture) },
                            maxValue: maxKm, height: height, barWidth: barWidth, stubHeight: 3)
            HStack {
                ShareLabel(text: "1")
                Spacer()
                ShareLabel(text: "\(p.days.count)")
            }
        }
    }
}

/// 월별 세로 목표 막대 (연간 A·B·E, 분기 쪽 공용) — 바닥부터 채움, 아직 안 온 달 흐리게
struct ShareMonthGoalColumns: View {
    let goals: [ShareMonthGoal]
    let height: CGFloat
    let barWidth: CGFloat
    @Environment(\.shareInk) private var ink

    var body: some View {
        let h = px(height), w = px(barWidth)
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(goals.enumerated()), id: \.offset) { _, g in
                ZStack(alignment: .bottom) {
                    Rectangle().fill(ink.f4)
                    Rectangle().fill(ink.fg).frame(height: h * CGFloat(g.progress.clampedFraction))
                }
                .frame(width: w, height: h)
                .clipShape(RoundedRectangle(cornerRadius: w / 2))
                .opacity(g.isFuture ? 0.4 : 1)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: h)
    }
}

/// 월 글자 줄 J F M … (달성·이번 달 진하게, 아직 안 온 달 흐리게)
struct ShareMonthLetters: View {
    let goals: [ShareMonthGoal]
    var leadingGutter: CGFloat = 0
    @Environment(\.shareInk) private var ink

    var body: some View {
        HStack(spacing: 0) {
            if leadingGutter > 0 { Color.clear.frame(width: px(leadingGutter), height: 1) }
            ForEach(Array(goals.enumerated()), id: \.offset) { i, g in
                ShareLabel(text: ShareLayoutContext.monthLetters[i % 12], tracking: 0,
                           color: (g.progress.isMet || g.isCurrent) ? ink.fg : (g.isFuture ? ink.f3 : ink.f2))
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

extension PeriodShareSummary {
    /// 연간·분기 카드의 "3 of 9 met": 끝난 달 기준. 진행 중인 달은 이미 달성했을 때만 센다.
    var settledMonthGoals: [ShareMonthGoal] {
        monthGoals.filter { !$0.isFuture && (!$0.isCurrent || !isInProgress || $0.progress.isMet) }
    }
    var settledMetText: String {
        let settled = settledMonthGoals
        return "\(settled.filter { $0.progress.isMet }.count) of \(settled.count) met"
    }

    /// 연간 꾸준함 띠: 7행(월~일) × 주 열, 1월 1일 앞은 빈칸
    func heatmapStripCells(calendar: Calendar) -> [(level: Int, isFuture: Bool, isPadding: Bool)] {
        guard let first = days.first else { return [] }
        let weekday = calendar.component(.weekday, from: first.start) // 일=1 … 토=7
        let lead = (weekday + 5) % 7                                    // 월=0 … 일=6
        var cells: [(level: Int, isFuture: Bool, isPadding: Bool)] = Array(repeating: (0, false, true), count: lead)
        cells += days.map { (level: $0.level, isFuture: $0.isFuture, isPadding: false) }
        while cells.count % 7 != 0 { cells.append((0, false, true)) }
        return cells
    }
}

// MARK: - 3 · 월간

struct MonthShareLayouts: View {
    let variant: ShareLayoutVariant
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext
    @Environment(\.shareInk) private var ink

    private var monthLabel: String { ctx.format(p.interval.start, "MMMM yyyy") }
    private var goal: ShareGoalProgress {
        p.monthGoals.first?.progress ?? ShareGoalProgress(type: ctx.goalType, target: 0, current: 0)
    }
    private var stats: ShareStatRow { ShareStatRow(stats: ctx.periodStats(p.totals)) }

    var body: some View {
        switch variant {
        case .b: calendarTiles
        case .c: cumulative
        case .d: goalMet
        case .e: ringCompact
        case .f: report
        default: goalHero
        }
    }

    private func percentHero(_ size: CGFloat, _ unitSize: CGFloat) -> ShareHero {
        ShareHero(value: "\(goal.percent)", unit: "%", size: size, unitSize: unitSize)
    }

    // A · Goal Hero — 목표 %가 주인공
    private var goalHero: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: monthLabel)
                percentHero(70, 21).padding(.top, px(16))
                ShareGoalSub(progress: goal, ctx: ctx).padding(.top, px(12))
                ShareGoalBar(fraction: goal.fraction).padding(.top, px(14))
                stats.padding(.top, px(22))
            }
        }
    }

    // B · Calendar — 달력 타일 (진할수록 많이 뛴 날, 오늘 테두리)
    private var calendarTiles: some View {
        ShareCard(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: monthLabel)
                HStack(alignment: .lastTextBaseline) {
                    percentHero(50, 17)
                    Spacer(minLength: px(8))
                    ShareGoalSub(progress: goal, ctx: ctx)
                }
                .padding(.top, px(14))
                Spacer(minLength: px(16))
                ShareMonthCalendar(p: p, calendar: ctx.calendar)
                stats.padding(.top, px(18))
            }
        }
    }

    // C · Cumulative — 누적 라인 vs 목표 점선
    private var cumulative: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: monthLabel)
                HStack(alignment: .lastTextBaseline) {
                    percentHero(53, 17)
                    Spacer(minLength: px(8))
                    ShareGoalSub(progress: goal, ctx: ctx)
                }
                .padding(.top, px(14))
                ShareCumulativeChart(p: p, ctx: ctx, target: goal.target).padding(.top, px(24))
                HStack {
                    ShareLabel(text: ctx.format(p.interval.start, "MMM d"))
                    Spacer()
                    ShareLabel(text: ctx.format(ctx.lastMoment(p), "MMM d"))
                }
                .padding(.top, px(8))
                stats.padding(.top, px(22))
            }
        }
    }

    // D · Goal Met — 달성하면 체크, 꽉 찬 막대, 일별 막대
    private var goalMet: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: monthLabel)
                HStack(alignment: .top) {
                    percentHero(64, 20)
                    Spacer(minLength: px(8))
                    if goal.isMet { ShareCheckBadge().padding(.top, px(4)) }
                }
                .padding(.top, px(16))
                ShareGoalSub(progress: goal, ctx: ctx).padding(.top, px(12))
                ShareGoalBar(fraction: goal.fraction).padding(.top, px(14))
                stats.padding(.top, px(22))
                ShareDailyStrip(p: p, height: 52, barWidth: 4).padding(.top, px(22))
            }
        }
    }

    // E · Ring Compact — 목표 링 + 옆 글자 + 얇은 일별 띠
    private var ringCompact: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: px(18)) {
                    ZStack {
                        ShareRing(fraction: goal.fraction, diameter: 116, lineWidth: 4)
                        HStack(alignment: .firstTextBaseline, spacing: px(2)) {
                            Text("\(goal.percent)")
                                .font(ShareType.font(.extraBold, 28))
                                .tracking(ShareType.tracking(-0.06, 28))
                                .foregroundColor(ink.fg)
                            Text("%")
                                .font(ShareType.font(.light, 11))
                                .foregroundColor(ink.f2)
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        ShareLabel(text: monthLabel)
                        ShareGoalSub(progress: goal, ctx: ctx).padding(.top, px(8))
                        (Text("\(p.totals.runs) runs ").foregroundColor(ink.fg)
                         + Text("· ").foregroundColor(ink.f2)
                         + Text(ShareFormat.shortDuration(minutes: p.totals.durationMinutes)).foregroundColor(ink.fg))
                            .font(ShareType.font(.semiBold, 12))
                            .padding(.top, px(8))
                        (Text(ctx.pace(p.totals) + " ").foregroundColor(ink.fg)
                         + Text(ctx.paceSuffix + " avg").foregroundColor(ink.f2))
                            .font(ShareType.font(.semiBold, 12))
                    }
                    .fixedSize()
                }
                ShareDailyStrip(p: p, height: 30, barWidth: 3).padding(.top, px(22))
            }
        }
    }

    // F · Report — x축 1 5 10 15 20 25 + 그 달 마지막 날
    private var report: some View {
        let last = p.days.count
        let ticks = [1, 5, 10, 15, 20, 25].filter { $0 < last } + [last]
        return ShareReportLayout(header: monthLabel,
                                 totals: p.totals, ctx: ctx,
                                 valuesKm: p.days.map(\.distanceKm),
                                 averageKm: p.totals.avgDistancePerRunKm,
                                 xLabels: ticks.map { ($0 - 1, "\($0)") },
                                 barWidth: 5)
    }
}

/// 달성 체크 배지 (월간 D)
struct ShareCheckBadge: View {
    @Environment(\.shareInk) private var ink
    var body: some View {
        ZStack {
            Circle().stroke(ink.fg, lineWidth: px(1.5)).padding(px(1.5))
            Path { p in
                p.move(to: CGPoint(x: px(10.5), y: px(17.5)))
                p.addLine(to: CGPoint(x: px(15), y: px(22)))
                p.addLine(to: CGPoint(x: px(23.5), y: px(12.5)))
            }
            .stroke(ink.fg, style: StrokeStyle(lineWidth: px(2.2), lineCap: .round, lineJoin: .round))
        }
        .frame(width: px(34), height: px(34))
    }
}

/// 월 달력 타일 (월간 B) — 일요일 시작, 뛴 날은 강도별 진하기, 오늘은 테두리
struct ShareMonthCalendar: View {
    let p: PeriodShareSummary
    let calendar: Calendar
    @Environment(\.shareInk) private var ink

    var body: some View {
        let lead = (calendar.component(.weekday, from: p.interval.start) - 1) % 7
        let slots: [ShareBucket?] = Array(repeating: nil, count: lead) + p.days.map { Optional($0) }
        let rows = Int((Double(slots.count) / 7).rounded(.up))
        VStack(spacing: px(4)) {
            HStack(spacing: px(4)) {
                ForEach(Array(["S", "M", "T", "W", "T", "F", "S"].enumerated()), id: \.offset) { _, l in
                    ShareLabel(text: l, tracking: 0.1).frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, px(2))
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: px(4)) {
                    ForEach(0..<7, id: \.self) { c in
                        let i = r * 7 + c
                        tile(i < slots.count ? slots[i] : nil, dayNumber: i - lead + 1)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func tile(_ day: ShareBucket?, dayNumber: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: px(9), style: .continuous)
        if let day {
            let ran = day.totals.runs > 0
            let strength: Double = day.level >= 3 ? 1 : (day.level == 2 ? 0.62 : 0.38)
            ZStack {
                shape.fill(ran ? ink.fg.opacity(strength) : ink.f4)
                Text("\(dayNumber)")
                    .font(ShareType.font(ran ? .bold : (day.isCurrent ? .extraBold : .medium), 12))
                    .foregroundColor(ran && strength == 1 ? ink.inverse : (day.isFuture ? ink.f2 : ink.fg))
            }
            .overlay(day.isCurrent ? shape.stroke(ink.fg, lineWidth: px(1.5)) : nil)
            .frame(maxWidth: .infinity)
            .frame(height: px(33))
        } else {
            Color.clear.frame(maxWidth: .infinity).frame(height: px(33))
        }
    }
}

/// 누적 라인 차트 (월간 C) — 오늘까지 계단식 누적, 목표까지 점선
struct ShareCumulativeChart: View {
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext
    let target: Double
    var height: CGFloat = 100
    @Environment(\.shareInk) private var ink

    /// 목표 단위 일별 값
    private func dayValue(_ t: ShareTotals) -> Double {
        switch ctx.goalType {
        case .distance: return t.distanceKm * ctx.unit.conversionFromKm
        case .calories: return t.calories
        case .duration: return t.durationMinutes / 60
        }
    }

    var body: some View {
        let h = px(height)
        GeometryReader { geo in
            let w = geo.size.width
            let n = max(p.days.count - 1, 1)
            let passed = p.days.filter { !$0.isFuture }
            let cums: [Double] = passed.reduce(into: []) { acc, day in acc.append((acc.last ?? 0) + dayValue(day.totals)) }
            let top = max(target, cums.last ?? 0, 0.0001)
            let base = h - px(4)
            let span = h - px(12)
            let x: (Int) -> CGFloat = { CGFloat($0) / CGFloat(n) * w }
            let y: (Double) -> CGFloat = { base - CGFloat($0 / top) * span }
            let endIndex = max(passed.count - 1, 0)

            let line = Path { path in
                path.move(to: CGPoint(x: 0, y: base))
                var prev = 0.0
                for (i, c) in cums.enumerated() where c != prev {
                    path.addLine(to: CGPoint(x: x(i), y: y(prev)))
                    path.addLine(to: CGPoint(x: x(i), y: y(c)))
                    prev = c
                }
                path.addLine(to: CGPoint(x: x(endIndex), y: y(prev)))
            }
            let area = Path { path in
                path.addPath(line)
                path.addLine(to: CGPoint(x: x(endIndex), y: base))
                path.addLine(to: CGPoint(x: 0, y: base))
                path.closeSubpath()
            }
            let end = CGPoint(x: x(endIndex), y: y(cums.last ?? 0))

            ZStack(alignment: .topLeading) {
                Path { p in p.move(to: CGPoint(x: 0, y: base)); p.addLine(to: CGPoint(x: w, y: base)) }
                    .stroke(ink.f4, lineWidth: 1)
                Path { p in p.move(to: CGPoint(x: 0, y: base)); p.addLine(to: CGPoint(x: w, y: y(target))) }
                    .stroke(ink.f3, style: StrokeStyle(lineWidth: px(1.2), dash: [px(3), px(4)]))
                area.fill(ink.fg.opacity(0.12))
                line.stroke(ink.fg, style: StrokeStyle(lineWidth: px(2), lineCap: .round, lineJoin: .round))
                Circle().stroke(ink.f3, lineWidth: 1).frame(width: px(18), height: px(18)).position(end)
                Circle().fill(ink.fg).frame(width: px(8), height: px(8)).position(end)
                ShareLabel(text: "\(ctx.goalTargetText(ShareGoalProgress(type: ctx.goalType, target: target, current: 0))) \(ctx.goalUnit)",
                           size: 8, tracking: 0.18)
                    .position(x: w - px(20), y: px(2))
            }
        }
        .frame(height: h)
    }
}

// MARK: - 4 · 분기

struct QuarterShareLayouts: View {
    let variant: ShareLayoutVariant
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext
    @Environment(\.shareInk) private var ink

    private var quarterLabel: String {
        let month = ctx.calendar.component(.month, from: p.interval.start)
        let q = (month - 1) / 3 + 1
        return "Q\(q) \(ctx.format(p.interval.start, "yyyy")) · \(ctx.format(p.interval.start, "MMM")) — \(ctx.format(ctx.lastMoment(p), "MMM"))"
    }
    private var hero: String { ctx.distance(p.totals.distanceKm) }
    private var stats: ShareStatRow { ShareStatRow(stats: ctx.periodStats(p.totals, withPace: false)) }
    private func monthName(_ g: ShareMonthGoal) -> String { ctx.format(g.monthStart, "MMM") }
    private func amount(_ g: ShareMonthGoal) -> String { ctx.goalNumber(g.progress.current) }

    var body: some View {
        switch variant {
        case .b: monthBars
        case .c: fillGauges
        case .d: tripleRings
        case .e: inProgress
        default: monthLines
        }
    }

    private var topBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            ShareLabel(text: quarterLabel)
            ShareHero(value: hero, unit: ctx.unitSymbol, size: 42, unitSize: 13).padding(.top, px(14))
            stats.padding(.top, px(18))
        }
    }

    // A · Hero + Month Lines — 월별 총량·달성률 3줄
    private var monthLines: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: quarterLabel)
                ShareHero(value: hero, unit: ctx.unitSymbol, size: 59, unitSize: 17).padding(.top, px(16))
                stats.padding(.top, px(22))
                VStack(alignment: .leading, spacing: px(12)) {
                    ForEach(Array(p.monthGoals.enumerated()), id: \.offset) { _, g in
                        VStack(alignment: .leading, spacing: px(8)) {
                            HStack(alignment: .firstTextBaseline) {
                                ShareLabel(text: monthName(g) + " ·")
                                (Text(g.isFuture ? "—" : amount(g)).font(ShareType.font(.bold, 11)).foregroundColor(ink.fg)
                                 + Text(" " + ctx.goalUnit).font(ShareType.font(.light, 11)).foregroundColor(ink.f2))
                                    .fixedSize()
                                Spacer()
                                Text(g.isFuture ? "—" : "\(g.progress.percent)%" + (g.progress.isMet ? " ✓" : ""))
                                    .font(ShareType.font(.bold, 11))
                                    .foregroundColor(ink.fg)
                            }
                            ShareGoalBar(fraction: g.isFuture ? 0 : g.progress.fraction, showsKnob: !g.isFuture)
                        }
                        .opacity(g.isFuture ? 0.45 : 1)
                    }
                }
                .padding(.top, px(22))
            }
        }
    }

    // B · Month Bars — 월별 막대 + 목표선, 넘은 달만 진하게
    private var monthBars: some View {
        ShareCard(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                topBlock
                Spacer(minLength: px(16))
                ShareQuarterBars(goals: p.monthGoals, ctx: ctx)
                // 값은 막대 위가 아니라 아래에 — 목표선과 겹치지 않게
                HStack(spacing: 0) {
                    ForEach(Array(p.monthGoals.enumerated()), id: \.offset) { _, g in
                        VStack(spacing: px(4)) {
                            ShareLabel(text: monthName(g), color: ink.fg)
                            Text(g.isFuture ? "—" : amount(g))
                                .font(ShareType.font(.extraBold, 12))
                                .foregroundColor(ink.fg)
                            ShareLabel(text: g.isFuture ? "—" : "\(g.progress.percent)%", tracking: 0.06)
                        }
                        .frame(maxWidth: .infinity)
                        .opacity(g.isFuture ? 0.45 : 1)
                    }
                }
                .padding(.top, px(10))
                ShareGoalLineLegend(text: "Goal \(ctx.goalTargetText(p.monthGoals.first?.progress ?? ShareGoalProgress(type: ctx.goalType, target: 0, current: 0))) \(ctx.goalUnit)")
                    .padding(.top, px(12))
            }
        }
    }

    // C · Fill Gauges — 월마다 목표 게이지가 차오름
    private var fillGauges: some View {
        ShareCard(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                topBlock
                Spacer(minLength: px(16))
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(Array(p.monthGoals.enumerated()), id: \.offset) { _, g in
                        VStack(spacing: 0) {
                            Text(g.isFuture ? "—" : "\(g.progress.percent)%")
                                .font(ShareType.font(.extraBold, 22))
                                .tracking(ShareType.tracking(-0.04, 22))
                                .foregroundColor(ink.fg)
                                .padding(.bottom, px(12))
                            ZStack(alignment: .bottom) {
                                Rectangle().fill(Color.clear)
                                Rectangle().fill(ink.fg).frame(height: px(150) * CGFloat(g.progress.clampedFraction))
                            }
                            .frame(width: px(52), height: px(150))
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(ink.fg, lineWidth: px(1.5)))
                            ShareLabel(text: monthName(g), color: ink.fg).padding(.top, px(10))
                            ShareLabel(text: (g.isFuture ? "—" : amount(g)) + " " + ctx.goalUnit, tracking: 0.06).padding(.top, px(4))
                        }
                        .opacity(g.isFuture ? 0.45 : 1)
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    // D · Triple Rings — 3겹 링 = 월별 달성률
    private var tripleRings: some View {
        let positions = ["outer", "middle", "inner"]
        let diameters: [CGFloat] = [CGFloat(136), 112, 88].map { $0 * 140 / 148 }
        return ShareCard(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                topBlock
                Spacer(minLength: px(16))
                HStack(alignment: .center, spacing: px(22)) {
                    ZStack {
                        ForEach(Array(p.monthGoals.prefix(3).enumerated()), id: \.offset) { i, g in
                            ShareRing(fraction: g.progress.fraction, diameter: diameters[i], lineWidth: 6 * 140 / 148)
                        }
                    }
                    .frame(width: px(140), height: px(140))
                    VStack(alignment: .leading, spacing: px(12)) {
                        ForEach(Array(p.monthGoals.prefix(3).enumerated()), id: \.offset) { i, g in
                            ShareStat(value: g.isFuture ? "—" : "\(g.progress.percent)%",
                                      suffix: g.isFuture ? nil : amount(g) + " " + ctx.goalUnit,
                                      label: monthName(g) + " · " + positions[i])
                        }
                    }
                }
            }
        }
    }

    // E · In Progress — 이번 달 진행률 강조, 남은 달 흐리게
    private var inProgress: some View {
        let current = p.monthGoals.first { $0.isCurrent && p.isInProgress }
        return ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: quarterLabel + (p.isInProgress ? " · In progress" : ""))
                HStack(alignment: .bottom) {
                    ShareHero(value: hero, unit: ctx.unitSymbol, size: 42, unitSize: 13)
                    Spacer(minLength: px(8))
                    ShareStatRow(stats: ctx.periodStats(p.totals, withPace: false), gap: 16)
                }
                .padding(.top, px(12))
                HStack(alignment: .top, spacing: px(10)) {
                    ForEach(Array(p.monthGoals.enumerated()), id: \.offset) { _, g in
                        VStack(alignment: .leading, spacing: px(8)) {
                            ShareGoalHeader(label: monthName(g), value: g.isFuture ? "—" : "\(g.progress.percent)%")
                            ShareGoalBar(fraction: g.isFuture ? 0 : g.progress.fraction, showsKnob: !g.isFuture)
                            ShareLabel(text: (g.isFuture ? "—" : amount(g)) + " " + ctx.goalUnit, tracking: 0.06)
                        }
                        .opacity(g.isFuture ? 0.45 : 1)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, px(20))
                Group {
                    if let current {
                        let left = remainingDaysInMonth(from: p.asOf, calendar: ctx.calendar)
                        Text("This month ") + Text("\(current.progress.percent)%").foregroundColor(ink.fg).bold()
                            + Text(" of \(ctx.goalTargetText(current.progress)) \(ctx.goalUnit) · \(left) days left")
                    } else {
                        Text(p.settledMetText.replacingOccurrences(of: " met", with: " months met"))
                    }
                }
                .font(ShareType.font(.medium, 11))
                .foregroundColor(ink.f2)
                .padding(.top, px(14))
            }
        }
    }
}

/// 분기 월별 막대 + 목표 점선 (분기 B)
struct ShareQuarterBars: View {
    let goals: [ShareMonthGoal]
    let ctx: ShareLayoutContext
    var height: CGFloat = 168
    @Environment(\.shareInk) private var ink

    var body: some View {
        let target = goals.first?.progress.target ?? 0
        let maxV = max(target * 1.15, goals.map(\.progress.current).max() ?? 0, 0.0001)
        let area = px(height)
        let goalY = area * CGFloat(min(target / maxV, 1))
        ZStack(alignment: .bottomLeading) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(goals.enumerated()), id: \.offset) { _, g in
                    RoundedRectangle(cornerRadius: px(22), style: .continuous)
                        .fill(g.progress.isMet ? ink.fg : ink.f3)
                        .frame(width: px(44), height: max(area * CGFloat(min(g.progress.current / maxV, 1)), px(2)))
                        .frame(maxWidth: .infinity)
                        .opacity(g.isFuture ? 0.45 : 1)
                }
            }
            ShareDashedLine()
                .offset(y: -goalY)
        }
        .frame(height: area, alignment: .bottom)
    }
}

/// 가로 점선 (목표선)
struct ShareDashedLine: View {
    @Environment(\.shareInk) private var ink
    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: CGPoint(x: 0, y: 0.5))
                p.addLine(to: CGPoint(x: geo.size.width, y: 0.5))
            }
            .stroke(ink.f3, style: StrokeStyle(lineWidth: px(1.2), dash: [px(4), px(3)]))
        }
        .frame(height: 1)
    }
}

/// 점선 범례 "- - - GOAL 115 KM"
struct ShareGoalLineLegend: View {
    let text: String
    var body: some View {
        HStack(spacing: px(6)) {
            ShareDashedLine().frame(width: px(18))
            ShareLabel(text: text)
        }
    }
}

// MARK: - 5 · 연간

struct YearShareLayouts: View {
    let variant: ShareLayoutVariant
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext
    @Environment(\.shareInk) private var ink

    private var throughMonth: Date { p.isInProgress ? p.asOf : ctx.lastMoment(p) }
    private var yearLabel: String {
        ctx.format(p.interval.start, "yyyy") + " · Jan — " + ctx.format(throughMonth, "MMM")
    }
    private var hero: String { ctx.distance(p.totals.distanceKm) }
    private var stats: ShareStatRow { ShareStatRow(stats: ctx.periodStats(p.totals)) }
    private var goalTitle: String {
        guard let g = p.monthGoals.first else { return "Monthly goal" }
        return "Monthly goal \(ctx.goalTargetText(g.progress)) \(ctx.goalUnit)"
    }
    private var strip: some View {
        ShareDotHeatmap(cells: p.heatmapStripCells(calendar: ctx.calendar), rows: 7)
    }

    var body: some View {
        switch variant {
        case .b: split
        case .c: heatmapLed
        case .d: monthRows
        case .e: editorial
        case .f: report
        default: stack
        }
    }

    // A · Stack — 거리 → 지표 → 목표 막대 → 히트맵
    private var stack: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: yearLabel)
                ShareHero(value: hero, unit: ctx.unitSymbol, size: 59, unitSize: 17).padding(.top, px(16))
                stats.padding(.top, px(20))
                ShareGoalHeader(label: goalTitle, value: p.settledMetText).padding(.top, px(22))
                ShareMonthGoalColumns(goals: p.monthGoals, height: 56, barWidth: 10).padding(.top, px(10))
                ShareMonthLetters(goals: p.monthGoals).padding(.top, px(6))
                strip.padding(.top, px(16))
            }
        }
    }

    // B · Split — 숫자는 위, 목표 막대 + 히트맵 띠는 아래
    private var split: some View {
        ShareCard(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: yearLabel)
                ShareHero(value: hero, unit: ctx.unitSymbol, size: 42, unitSize: 13).padding(.top, px(14))
                stats.padding(.top, px(18))
                Spacer(minLength: px(16))
                ShareGoalHeader(label: goalTitle, value: p.settledMetText)
                ShareMonthGoalColumns(goals: p.monthGoals, height: 96, barWidth: 12).padding(.top, px(12))
                ShareMonthLetters(goals: p.monthGoals).padding(.top, px(8))
                strip.padding(.top, px(18))
            }
        }
    }

    // C · Heatmap-led — 월 × 일 히트맵이 주인공
    private var heatmapLed: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: yearLabel)
                ShareHero(value: hero, unit: ctx.unitSymbol, size: 50, unitSize: 15).padding(.top, px(16))
                stats.padding(.top, px(20))
                ShareYearGrid(p: p, ctx: ctx).padding(.top, px(22))
                ShareGoalHeader(label: goalTitle, value: p.settledMetText).padding(.top, px(16))
                HStack(spacing: 0) {
                    Color.clear.frame(width: px(16), height: 1)
                    ShareMonthGoalColumns(goals: p.monthGoals, height: 24, barWidth: 8)
                }
                .padding(.top, px(8))
            }
        }
    }

    // D · Month Rows — 가로 막대 12줄 + 월별 값
    private var monthRows: some View {
        ShareCard {
            VStack(alignment: .leading, spacing: 0) {
                ShareLabel(text: yearLabel)
                ShareHero(value: hero, unit: ctx.unitSymbol, size: 39, unitSize: 13).padding(.top, px(14))
                stats.padding(.top, px(18))
                ShareGoalHeader(label: goalTitle, value: p.settledMetText).padding(.top, px(18))
                VStack(spacing: px(4)) {
                    ForEach(Array(p.monthGoals.enumerated()), id: \.offset) { _, g in
                        ShareHBarRow(label: ctx.format(g.monthStart, "MMM").uppercased(),
                                     fraction: g.progress.clampedFraction,
                                     value: g.isFuture ? "" : ctx.goalNumber(g.progress.current),
                                     isFuture: g.isFuture,
                                     labelColor: (g.progress.isMet || g.isCurrent) ? ink.fg : (g.isFuture ? ink.f3 : ink.f2),
                                     rowHeight: 7)
                            .opacity(g.isFuture ? 0.8 : 1)
                    }
                }
                .padding(.top, px(8))
                strip.padding(.top, px(16))
            }
        }
    }

    // E · Editorial — 아웃라인 숫자 + 모서리 연도·횟수
    private var editorial: some View {
        ShareCard(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    ShareCornerText(top: ctx.format(p.interval.start, "yyyy"), bottom: "Jan — " + ctx.format(throughMonth, "MMM"))
                    Spacer()
                    ShareCornerText(top: "Runs", bottom: "\(p.totals.runs)", alignment: .trailing)
                }
                Spacer(minLength: px(16))
                ShareLabel(text: ctx.unitWord)
                ShareOutlineText(text: hero, size: 67).padding(.top, px(14))
                ShareRule().padding(.top, px(18))
                ShareSplitRow(left: ShareFormat.shortDuration(minutes: p.totals.durationMinutes),
                              right: ctx.pace(p.totals) + " " + ctx.paceSuffix).padding(.top, px(12))
                ShareGoalHeader(label: "Monthly goal", value: p.settledMetText).padding(.top, px(20))
                ShareMonthGoalColumns(goals: p.monthGoals, height: 34, barWidth: 6).padding(.top, px(10))
                strip.padding(.top, px(16))
            }
        }
    }

    // F · Report — 월별 막대, x축은 숫자 1–12, 평균은 지난 달까지의 월 평균
    private var report: some View {
        let counted = max(p.monthGoals.filter { !$0.isFuture }.count, 1)
        return ShareReportLayout(header: ctx.format(p.interval.start, "yyyy"),
                                 totals: p.totals, ctx: ctx,
                                 valuesKm: p.months.map(\.distanceKm),
                                 averageKm: p.totals.distanceKm / Double(counted),
                                 xLabels: (0..<12).map { ($0, "\($0 + 1)") },
                                 barWidth: 11)
    }
}

/// 월 × 일 점 히트맵 (연간 C)
struct ShareYearGrid: View {
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext
    var rowHeight: CGFloat = 9
    @Environment(\.shareInk) private var ink

    var body: some View {
        let rowH = px(rowHeight), gutter = px(16)
        let dotSizes: [CGFloat] = [2, 3, 4.5, 6].map { px($0) }
        let byMonth: [[ShareBucket]] = (0..<12).map { m in
            p.days.filter { ctx.calendar.component(.month, from: $0.start) == m + 1 }
        }
        let goals = p.monthGoals
        GeometryReader { geo in
            let colW = (geo.size.width - gutter) / 31
            ZStack(alignment: .topLeading) {
                ForEach(0..<12, id: \.self) { m in
                    let g = m < goals.count ? goals[m] : nil
                    Text(ShareLayoutContext.monthLetters[m])
                        .font(ShareType.font(.bold, 7.5))
                        .foregroundColor((g?.progress.isMet ?? false) || (g?.isCurrent ?? false) ? ink.fg : ink.f3)
                        .position(x: gutter / 2, y: rowH * (CGFloat(m) + 0.5))
                }
                Canvas { context, _ in
                    for (m, days) in byMonth.enumerated() {
                        for (i, day) in days.enumerated() {
                            let size = day.totals.runs > 0 ? dotSizes[min(max(day.level, 1), 3)] : dotSizes[0]
                            let cx = gutter + colW * (CGFloat(i) + 0.5), cy = rowH * (CGFloat(m) + 0.5)
                            let color = day.totals.runs > 0 ? ink.fg : ink.f4.opacity(day.isFuture ? 0.5 : 1)
                            context.fill(Path(ellipseIn: CGRect(x: cx - size / 2, y: cy - size / 2, width: size, height: size)),
                                         with: .color(color))
                        }
                    }
                }
            }
        }
        .frame(height: rowH * 12)
    }
}
