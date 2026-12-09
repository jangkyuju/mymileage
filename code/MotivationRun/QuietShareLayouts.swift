//
//  QuietShareLayouts.swift
//  MotivationRun
//
//  Quiet 공유 카드 (디자인 캔버스 "MyMileage Share — Quiet layouts").
//  디자인 카드 175×311을 360×640 캔버스로 옮긴다: 디자인 px × (360/175) = 캔버스 pt.
//  카드마다 한 가지 정보만 말하고, 다음 카드가 한두 개씩만 더한다.
//  글자색 한 가지(ShareInk) + 투명 배경. 큰 숫자 Barlow Condensed, 라벨 IBM Plex Mono.
//

import SwiftUI

// MARK: - Layout ids

enum QuietLayout: String, CaseIterable {
    case r1, r2, r3, r4, r5, r10, r11, r12
    case w1, w2, w3, w4, w5, w12
    case m1, m2, m3, m4, m5, m6, m7, m8, m9, m11, m12
    case q1, q2, q3, q4, q5, q6, q9, q10, q11, q12
    case y1, y2, y3, y5, y6, y7, y8, y9, y10, y11, y12
}

// MARK: - Design units

/// 디자인 px → 캔버스 pt
private let quietK: CGFloat = ShareCanvas.size.width / 175
private func q(_ v: CGFloat) -> CGFloat { v * quietK }

private enum QF {
    static func num(_ s: CGFloat) -> Font { .custom("BarlowCondensed-Bold", fixedSize: q(s)) }
    static func numSemi(_ s: CGFloat) -> Font { .custom("BarlowCondensed-SemiBold", fixedSize: q(s)) }
    static func mono(_ s: CGFloat) -> Font { .custom("IBMPlexMono-Regular", fixedSize: q(s)) }
    static func sans(_ s: CGFloat) -> Font { AppFont.face(.semiBold, size: q(s)) }
}

// MARK: - Card root

/// Quiet 카드 하나 (360×640 투명). 위 26 / 옆 16 / 아래 44 (디자인 px) 안에 내용, 왼쪽 아래 MYMILEAGE.
struct QuietShareLayoutView: View {
    let layout: QuietLayout
    let data: ShareLayoutData
    let context: ShareLayoutContext
    @Environment(\.shareInk) private var ink

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            content
                .padding(EdgeInsets(top: q(layout == .y10 ? 22 : 26), leading: q(16),
                                    bottom: q(layout == .y10 ? 40 : 44), trailing: q(16)))
                .frame(width: ShareCanvas.size.width, height: ShareCanvas.size.height)
            Text("MYMILEAGE")
                .font(QF.mono(6))
                .tracking(q(1.6))
                .opacity(0.7)
                .padding(.leading, q(16))
                .padding(.bottom, q(20))
        }
        .frame(width: ShareCanvas.size.width, height: ShareCanvas.size.height)
        .foregroundStyle(ink.fg)
        .shadow(color: ink.shadowColor, radius: ShareCanvas.d(4) / 2, x: 0, y: ShareCanvas.d(1))
        .environment(\.dynamicTypeSize, .large)
    }

    @ViewBuilder private var content: some View {
        switch data {
        case .run(let s):
            QuietRunCard(layout: layout, s: s, ctx: context)
        case .period(let p):
            switch p.kind {
            case .week:    QuietWeekCard(layout: layout, p: p, ctx: context)
            case .month:   QuietMonthCard(layout: layout, p: p, ctx: context)
            case .quarter: QuietQuarterCard(layout: layout, p: p, ctx: context)
            case .year:    QuietYearCard(layout: layout, p: p, ctx: context)
            case .run:     EmptyView()
            }
        }
    }
}

// MARK: - Pieces

/// 큰 숫자 + 단위. 줄 높이는 디자인처럼 글자 크기 × lh.
private struct QBig: View {
    let value: String
    var unit: String? = nil
    let size: CGFloat
    var unitSize: CGFloat = 15
    var tracking: CGFloat = -1.5
    var lh: CGFloat = 0.85
    var gap: CGFloat = 3
    /// "/30"처럼 흐린 단위
    var dimUnit = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: q(gap)) {
            Text(value)
                .font(QF.num(size))
                .tracking(q(tracking))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .layoutPriority(1)
            if let unit {
                Text(unit)
                    .font(QF.numSemi(unitSize))
                    .opacity(dimUnit ? 0.55 : 1)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .frame(height: q(size * lh))
    }
}

/// 작은 대문자 라벨 (IBM Plex Mono)
private struct QKick: View {
    let text: String
    var size: CGFloat = 7
    var tracking: CGFloat = 1.4
    var opacity: Double = 1

    var body: some View {
        Text(text)
            .font(QF.mono(size))
            .tracking(q(tracking))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .opacity(opacity)
    }
}

private struct QRule: View {
    var opacity: Double = 1
    var body: some View {
        Rectangle().frame(height: q(1)).opacity(opacity)
    }
}

/// 위 선 + 큰 숫자 + 오른쪽 라벨 (Totals 카드)
private struct QLedgerRow: View {
    let value: String
    let label: String
    var size: CGFloat = 34
    var last = false

    var body: some View {
        VStack(spacing: 0) {
            QRule()
            HStack(alignment: .firstTextBaseline) {
                Text(value)
                    .font(QF.num(size))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(height: q(size * 0.9))
                Spacer(minLength: q(8))
                QKick(text: label, tracking: 1.2)
            }
            .padding(.top, q(8))
            .padding(.bottom, last ? 0 : q(8))
        }
    }
}

/// 목표 막대: 이전 몫(흐리게) + 이번 몫(진하게) + 남은 칸(테두리만)
private struct QSegments: View {
    let prior: Double
    let current: Double
    @Environment(\.shareInk) private var ink

    var body: some View {
        GeometryReader { g in
            let a = min(max(prior, 0), 1)
            let b = min(max(current, 0), 1 - a)
            HStack(spacing: 0) {
                Rectangle().fill(ink.fg).opacity(0.45).frame(width: g.size.width * a)
                Rectangle().fill(ink.fg).frame(width: g.size.width * b)
                if a + b < 1 {
                    Rectangle().strokeBorder(ink.fg, lineWidth: q(1)).opacity(0.3)
                }
            }
        }
        .frame(height: q(6))
    }
}

/// 지난 기간 vs 이번 기간 가로 막대 두 줄
private struct QCompareRow {
    let label: String
    let value: String
    let fraction: Double
    let isCurrent: Bool
}

private struct QCompare: View {
    let rows: [QCompareRow]
    @Environment(\.shareInk) private var ink

    var body: some View {
        VStack(alignment: .leading, spacing: q(7)) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                VStack(alignment: .leading, spacing: q(3)) {
                    HStack {
                        Text(r.label)
                        Spacer(minLength: 0)
                        Text(r.value)
                    }
                    .font(QF.mono(6.5))
                    .opacity(r.isCurrent ? 1 : 0.6)
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: q(1))
                            .fill(ink.fg)
                            .opacity(r.isCurrent ? 1 : 0.35)
                            .frame(width: g.size.width * min(max(r.fraction, 0), 1))
                    }
                    .frame(height: q(5))
                }
            }
        }
    }
}

/// 12시부터 채우는 링 (반지름 r, 상자 box, 두께 line — 디자인 px)
private struct QRing: View {
    let fraction: Double
    let r: CGFloat
    let box: CGFloat
    let line: CGFloat
    @Environment(\.shareInk) private var ink

    var body: some View {
        ZStack {
            Circle().stroke(ink.fg.opacity(0.2), lineWidth: q(line))
            Circle()
                .trim(from: 0, to: CGFloat(min(max(fraction, 0), 1)))
                .stroke(ink.fg, lineWidth: q(line))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: q(r * 2), height: q(r * 2))
        .frame(width: q(box), height: q(box))
    }
}

/// 뛴 날 = 채운 원, 안 뛴 날 = 흐린 테두리
private struct QDot: View {
    let on: Bool
    let size: CGFloat
    var dim: Double = 0.3
    @Environment(\.shareInk) private var ink

    var body: some View {
        Group {
            if on {
                Circle().fill(ink.fg)
            } else {
                Circle().strokeBorder(ink.fg, lineWidth: q(1)).opacity(dim)
            }
        }
        .frame(width: q(size), height: q(size))
    }
}

private struct QBar {
    let height: CGFloat   // 디자인 px
    var opacity: Double = 1
}

/// 아래 정렬 세로 막대 + 밑줄
private struct QBars: View {
    let bars: [QBar]
    let height: CGFloat
    let gap: CGFloat
    @Environment(\.shareInk) private var ink

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: q(gap)) {
                ForEach(Array(bars.enumerated()), id: \.offset) { _, b in
                    UnevenRoundedRectangle(topLeadingRadius: q(1), topTrailingRadius: q(1))
                        .fill(ink.fg)
                        .opacity(b.opacity)
                        .frame(maxWidth: .infinity)
                        .frame(height: q(max(b.height, 0)))
                }
            }
            .frame(height: q(height), alignment: .bottom)
            QRule()
        }
    }
}

/// 막대 그래프 y축: 0 · 중간 · 최대 세 눈금 (사용자 단위 값)
enum QAxis {
    static let labelWidth: CGFloat = 14

    /// 최댓값보다 크거나 같은 1·2·2.5·5·10 × 10ⁿ 중 가장 작은 값 (짝수 등분이 깔끔하게 떨어지도록)
    static func niceMax(_ v: Double) -> Double {
        guard v > 0 else { return 10 }
        let mag = pow(10, floor(log10(v)))
        for step in [1.0, 2, 2.5, 4, 5, 6, 8, 10] where step * mag >= v - 1e-9 {
            return step * mag
        }
        return 10 * mag
    }

    static func ticks(_ max: Double) -> [Double] { [max, max / 2, 0] }

    static func label(_ v: Double) -> String {
        v == v.rounded() ? "\(Int(v))" : String(format: "%.1f", v)
    }
}

private struct QAxisLabels: View {
    let ticks: [Double]
    let max: Double
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ForEach(Array(ticks.enumerated()), id: \.offset) { _, t in
                Text(QAxis.label(t))
                    .font(QF.mono(5.5)).opacity(0.55)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: q(QAxis.labelWidth), height: q(8), alignment: .trailing)
                    .offset(y: q(height * (1 - t / max) - 4))
            }
        }
        .frame(width: q(QAxis.labelWidth), height: q(height), alignment: .topTrailing)
    }
}

/// 막대 뒤 옅은 점선 눈금선 (최대 · 중간)
private struct QGridLines: View {
    let count: Int
    let height: CGFloat
    @Environment(\.shareInk) private var ink

    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { _ in
                Rectangle()
                    .fill(.clear)
                    .frame(height: q(height) / CGFloat(count), alignment: .top)
                    .overlay(alignment: .top) {
                        Line().stroke(ink.fg.opacity(0.18), style: StrokeStyle(lineWidth: q(0.5), dash: [q(2), q(2)]))
                            .frame(height: q(0.5))
                    }
            }
        }
        .frame(height: q(height), alignment: .top)
        .padding(.bottom, q(1)) // QBars 아래 기준선(QRule) 두께만큼
        .allowsHitTesting(false)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            return p
        }
    }
}

/// 143×110 (디자인 px) 누적 선 그래프
private struct QLineChart: View {
    /// 디자인 좌표 (0…143, 0…110)
    let points: [CGPoint]
    var goalDiagonal = false
    var endDot = false
    @Environment(\.shareInk) private var ink

    var body: some View {
        ZStack(alignment: .topLeading) {
            if goalDiagonal {
                Path { p in
                    p.move(to: CGPoint(x: 0, y: q(110)))
                    p.addLine(to: CGPoint(x: q(143), y: 0))
                }
                .stroke(ink.fg.opacity(0.45), style: StrokeStyle(lineWidth: q(1), dash: [q(3), q(3)]))
            }
            Path { p in
                guard let first = points.first else { return }
                p.move(to: CGPoint(x: q(first.x), y: q(first.y)))
                for pt in points.dropFirst() { p.addLine(to: CGPoint(x: q(pt.x), y: q(pt.y))) }
            }
            .stroke(ink.fg, style: StrokeStyle(lineWidth: q(1.6), lineJoin: .round))
            if endDot, let last = points.last {
                Circle().fill(ink.fg)
                    .frame(width: q(5), height: q(5))
                    .position(x: q(last.x), y: q(last.y))
            }
            Path { p in
                p.move(to: CGPoint(x: 0, y: q(110)))
                p.addLine(to: CGPoint(x: q(143), y: q(110)))
            }
            .stroke(ink.fg, lineWidth: q(1))
        }
        .frame(width: q(143), height: q(110))
    }
}

/// 세로 쌓기: 정렬(아래/가운데/위) + 간격
private struct QStack<Content: View>: View {
    enum Justify { case end, center, start }
    var justify: Justify = .end
    var gap: CGFloat = 0
    var center = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: center ? .center : .leading, spacing: q(gap)) { content() }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }

    private var alignment: Alignment {
        switch justify {
        case .end:    return center ? .bottom : .bottomLeading
        case .center: return center ? .center : .leading
        case .start:  return center ? .top : .topLeading
        }
    }
}

/// 위 블록 ↔ 아래 블록 (space-between)
private struct QSplit<Top: View, Bottom: View>: View {
    @ViewBuilder var top: () -> Top
    @ViewBuilder var bottom: () -> Bottom

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top()
            Spacer(minLength: q(8))
            bottom()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Formatting

private enum QFormat {
    static func grouped(_ v: Double, decimals: Int = 1) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US")
        f.numberStyle = .decimal
        f.minimumFractionDigits = decimals
        f.maximumFractionDigits = decimals
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.\(decimals)f", v)
    }
    static func distance(_ km: Double, _ ctx: ShareLayoutContext, decimals: Int = 1) -> String {
        grouped(km * ctx.unit.conversionFromKm, decimals: decimals)
    }
    /// 5'56" → 5’56” (Barlow has no prime glyphs; curly quotes keep the font)
    static func pace(_ t: ShareTotals, _ ctx: ShareLayoutContext) -> String {
        ctx.pace(t).replacingOccurrences(of: "'", with: "’").replacingOccurrences(of: "\"", with: "”")
    }
    static func signed(_ v: Double, decimals: Int = 1) -> String {
        (v >= 0 ? "+" : "-") + grouped(abs(v), decimals: decimals)
    }
    static func percentChange(_ current: Double, _ previous: Double) -> String {
        guard previous > 0 else { return "—" }
        let pct = Int(((current / previous - 1) * 100).rounded())
        return (pct >= 0 ? "+" : "-") + "\(abs(pct))%"
    }
    static let ordinals = ["FIRST", "SECOND", "THIRD", "FOURTH", "FIFTH", "SIXTH", "SEVENTH", "EIGHTH", "NINTH", "TENTH",
                           "ELEVENTH", "TWELFTH", "THIRTEENTH", "FOURTEENTH", "FIFTEENTH", "SIXTEENTH", "SEVENTEENTH",
                           "EIGHTEENTH", "NINETEENTH", "TWENTIETH"]
    static func ordinal(_ n: Int) -> String {
        if n >= 1 && n <= ordinals.count { return ordinals[n - 1] }
        let suffix: String
        switch (n % 10, n % 100) {
        case (1, let t) where t != 11: suffix = "ST"
        case (2, let t) where t != 12: suffix = "ND"
        case (3, let t) where t != 13: suffix = "RD"
        default: suffix = "TH"
        }
        return "\(n)\(suffix)"
    }
}

/// 버킷 합계
private func sumTotals(_ buckets: [ShareBucket]) -> ShareTotals {
    var t = ShareTotals()
    for b in buckets {
        t.runs += b.totals.runs
        t.distanceKm += b.totals.distanceKm
        t.durationMinutes += b.totals.durationMinutes
        t.calories += b.totals.calories
    }
    return t
}

/// 목표 단위 값 (거리: 사용자 단위, 칼로리 kcal, 시간 hr)
private func goalValue(_ t: ShareTotals, _ type: GoalType, _ ctx: ShareLayoutContext) -> Double {
    ShareGoalProgress.make(type: type, target: 0, totals: t, unit: ctx.unit).current
}

private extension ShareLayoutContext {
    var unitUpper: String { unitSymbol.uppercased() }
    var mondayCalendar: Calendar {
        var c = calendar
        c.firstWeekday = 2
        c.minimumDaysInFirstWeek = 4
        return c
    }
}

private extension PeriodShareSummary {
    var lastDay: Date { interval.end.addingTimeInterval(-1) }
    /// 이미 지난(또는 오늘) 날만
    var pastDays: [ShareBucket] { days.filter { !$0.isFuture } }
    var daysRun: Int { days.filter { $0.totals.runs > 0 }.count }
    /// 1주일 단위 칸 (월요일 시작, 기간 경계에서 자름)
    func weekChunks(_ cal: Calendar) -> [[ShareBucket]] {
        var chunks: [[ShareBucket]] = []
        var key: Date? = nil
        for d in days {
            let k = cal.dateInterval(of: .weekOfYear, for: d.start)?.start
            if k != key { chunks.append([]); key = k }
            chunks[chunks.count - 1].append(d)
        }
        return chunks
    }
}

// MARK: - Run

private struct QuietRunCard: View {
    let layout: QuietLayout
    let s: RunShareSummary
    let ctx: ShareLayoutContext

    private var km: Double { s.session.distanceKm }
    private var dist: String { QFormat.distance(km, ctx, decimals: 2) }
    private var totals: ShareTotals { ShareTotals([s.session]) }
    private var clock: String { ShareFormat.clock(minutes: s.session.durationMinutes) }
    private var pace: String { QFormat.pace(totals, ctx) }

    var body: some View {
        switch layout {
        case .r2:
            QSplit {
                QKick(text: ctx.format(s.session.date, "EEE · MMM d, yyyy").uppercased())
            } bottom: {
                QBig(value: dist, unit: ctx.unitSymbol, size: 70)
            }
        case .r3:
            QStack(gap: 10) {
                QKick(text: "TIME")
                Text(clock).font(QF.num(70)).tracking(q(-1)).lineLimit(1).minimumScaleFactor(0.5)
                    .frame(height: q(70 * 0.85))
                QRule().padding(.top, q(4))
                QKick(text: "\(dist) \(ctx.unitUpper)")
            }
        case .r4:
            QStack(justify: .center, gap: 10) {
                QKick(text: "AVG PACE")
                QBig(value: pace, unit: ctx.paceSuffix, size: 78, unitSize: 14, tracking: -1)
            }
        case .r5:
            QStack {
                QLedgerRow(value: dist, label: ctx.unitUpper, size: 36)
                QLedgerRow(value: clock, label: "TIME", size: 36)
                QLedgerRow(value: pace, label: "PACE /\(ctx.unitUpper)", size: 36, last: true)
            }
        case .r10:
            QSplit {
                VStack(alignment: .leading, spacing: q(8)) {
                    QKick(text: (ctx.format(s.session.date, "EEEE") + " " + partOfDay).uppercased())
                    QBig(value: ctx.format(s.session.date, "h:mm"), unit: ctx.format(s.session.date, "a").uppercased(),
                         size: 72, unitSize: 14, tracking: -1)
                }
            } bottom: {
                QBig(value: dist, unit: ctx.unitSymbol, size: 26, unitSize: 11, tracking: 0, lh: 0.9)
            }
        case .r11:
            QStack(gap: 10) {
                outlineNumber
                QKick(text: "\(QFormat.ordinal(s.runNumberInMonth)) RUN OF \(ctx.format(s.monthStart, "MMMM").uppercased())")
                QRule()
                QBig(value: dist, unit: ctx.unitSymbol, size: 26, unitSize: 11, tracking: 0, lh: 0.9)
            }
        case .r12:
            goalCard
        default: // r1
            QStack {
                QBig(value: dist, unit: ctx.unitSymbol, size: 70)
            }
        }
    }

    private var partOfDay: String {
        let h = ctx.calendar.component(.hour, from: s.session.date)
        switch h {
        case 5..<12: return "morning"
        case 12..<17: return "afternoon"
        case 17..<21: return "evening"
        default: return "night"
        }
    }

    private var outlineNumber: some View {
        let shape = OutlineGlyphShape(text: String(format: "%02d", s.runNumberInMonth),
                                      fontName: "BarlowCondensed-SemiBold",
                                      fontSize: q(128), kern: q(-3))
        return OutlineInk(shape: shape, lineWidth: q(1.2))
            .frame(width: shape.bounds.width, height: shape.bounds.height)
            .frame(height: q(128 * 0.8))
    }

    private var goalCard: some View {
        let goal = s.monthGoal
        let gctx = ctx.forGoal(goal.type)
        let thisRun = goalValue(totals, goal.type, ctx)
        let prior = max(goal.current - thisRun, 0)
        let t = goal.target
        return QStack(gap: 12) {
            QBig(value: dist, unit: ctx.unitSymbol, size: 58, unitSize: 13, tracking: -1.2)
            QSegments(prior: t > 0 ? prior / t : 0, current: t > 0 ? thisRun / t : 0)
                .padding(.top, q(6))
            HStack {
                QKick(text: "\(ctx.format(s.monthStart, "MMM").uppercased()) · \(gctx.goalNumber(goal.current)) \(gctx.goalUnit.uppercased())",
                      size: 6.5, tracking: 1)
                Spacer(minLength: q(4))
                QKick(text: "GOAL \(gctx.goalTargetText(goal))", size: 6.5, tracking: 1, opacity: 0.6)
            }
        }
    }
}

/// 외곽선 글자 (잉크색)
private struct OutlineInk: View {
    let shape: OutlineGlyphShape
    let lineWidth: CGFloat
    @Environment(\.shareInk) private var ink
    var body: some View { shape.stroke(ink.fg, lineWidth: lineWidth) }
}

// MARK: - Week

private struct QuietWeekCard: View {
    let layout: QuietLayout
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext

    private var total: String { QFormat.distance(p.totals.distanceKm, ctx) }
    private var range: String {
        let a = p.interval.start, b = p.lastDay
        let sameMonth = ctx.calendar.isDate(a, equalTo: b, toGranularity: .month)
        let right = sameMonth ? ctx.format(b, "d") : ctx.format(b, "MMM d")
        return (ctx.format(a, "MMM d") + " — " + right).uppercased()
    }
    private var maxDay: Double { p.days.map(\.distanceKm).max() ?? 0 }
    private func letter(_ d: ShareBucket) -> String { String(ctx.format(d.start, "EEEEE")) }

    var body: some View {
        switch layout {
        case .w2:
            QStack(justify: .center, gap: 14) {
                QKick(text: range)
                dotGrid(size: 16, letterSize: 6.5, rowGap: 7)
            }
        case .w3:
            QStack(gap: 16) {
                QBig(value: total, unit: ctx.unitSymbol, size: 64, unitSize: 14)
                dotGrid(size: 11, letterSize: 6, rowGap: 6)
            }
        case .w4:
            QStack(gap: 8) {
                QKick(text: "\(range) · \(total) \(ctx.unitUpper)").padding(.bottom, q(4))
                QBars(bars: p.days.map { QBar(height: $0.distanceKm > 0 && maxDay > 0 ? $0.distanceKm / maxDay * 116 : 1) },
                      height: 120, gap: 7)
                HStack(spacing: q(7)) {
                    ForEach(Array(p.days.enumerated()), id: \.offset) { _, d in
                        Text(letter(d)).font(QF.mono(6.5)).opacity(0.6).frame(maxWidth: .infinity)
                    }
                }
            }
        case .w5:
            QStack {
                QKick(text: range).padding(.bottom, q(10))
                ForEach(Array(p.days.enumerated()), id: \.offset) { _, d in
                    HStack {
                        Text(ctx.format(d.start, "EEE").uppercased())
                        Spacer(minLength: 0)
                        Text(d.distanceKm > 0 ? QFormat.distance(d.distanceKm, ctx) : "—")
                    }
                    .font(QF.mono(8))
                    .padding(.vertical, q(4))
                    .opacity(d.distanceKm > 0 ? 1 : 0.45)
                }
                VStack(spacing: 0) {
                    QRule()
                    HStack(alignment: .firstTextBaseline) {
                        QKick(text: "TOTAL", tracking: 1.2)
                        Spacer(minLength: 0)
                        Text(total).font(QF.num(28)).lineLimit(1).frame(height: q(28 * 0.9))
                    }
                    .padding(.top, q(8))
                }
                .padding(.top, q(6))
            }
        case .w12:
            monthShare
        default: // w1
            QStack {
                QBig(value: total, unit: ctx.unitSymbol, size: 76)
            }
        }
    }

    private func dotGrid(size: CGFloat, letterSize: CGFloat, rowGap: CGFloat) -> some View {
        VStack(spacing: q(rowGap)) {
            HStack(spacing: 0) {
                ForEach(Array(p.days.enumerated()), id: \.offset) { _, d in
                    QDot(on: d.totals.runs > 0, size: size).frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 0) {
                ForEach(Array(p.days.enumerated()), id: \.offset) { _, d in
                    Text(letter(d)).font(QF.mono(letterSize)).opacity(0.6).frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var monthShare: some View {
        let goal = p.monthGoals.first?.progress ?? ShareGoalProgress(type: ctx.goalType, target: 0, current: 0)
        let monthStart = p.monthGoals.first?.monthStart ?? p.interval.start
        let gctx = ctx.forGoal(goal.type)
        let inMonth = p.days.filter { ctx.calendar.isDate($0.start, equalTo: monthStart, toGranularity: .month) }
        let thisWeek = min(goalValue(sumTotals(inMonth), goal.type, ctx), goal.current)
        let prior = max(goal.current - thisWeek, 0)
        let t = goal.target
        let month = ctx.format(monthStart, "MMMM").uppercased()
        let label = p.isInProgress ? "\(month) SO FAR" : "\(month) · TO \(ctx.format(p.asOf, "MMM d").uppercased())"
        return QStack(gap: 12) {
            QKick(text: label)
            QBig(value: gctx.goalNumber(goal.current), unit: "/ \(gctx.goalTargetText(goal)) \(gctx.goalUnit)",
                 size: 54, unitSize: 13, tracking: -1)
            QSegments(prior: t > 0 ? prior / t : 0, current: t > 0 ? thisWeek / t : 0)
                .padding(.top, q(4))
            HStack {
                QKick(text: "THIS WEEK +\(gctx.goalNumber(thisWeek))", size: 6.5, tracking: 1)
                Spacer(minLength: q(4))
                QKick(text: "\(goal.percent)%", size: 6.5, tracking: 1, opacity: 0.6)
            }
        }
    }
}

// MARK: - Month

private struct QuietMonthCard: View {
    let layout: QuietLayout
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext

    private var total: String { QFormat.distance(p.totals.distanceKm, ctx) }
    private var month: String { ctx.format(p.interval.start, "MMMM").uppercased() }
    private var monthYear: String { ctx.format(p.interval.start, "MMMM yyyy").uppercased() }
    private var maxDay: Double { p.days.map(\.distanceKm).max() ?? 0 }
    private var goal: ShareGoalProgress {
        p.monthGoals.first?.progress ?? ShareGoalProgress(type: ctx.goalType, target: 0, current: 0)
    }

    var body: some View {
        switch layout {
        case .m2:
            QStack(gap: 10) {
                QKick(text: ctx.format(p.interval.start, "yyyy"))
                Text(ctx.format(p.interval.start, "MMMM"))
                    .font(QF.sans(34)).tracking(q(-1.6)).lineLimit(1).minimumScaleFactor(0.6)
                    .frame(height: q(34 * 0.95))
                QRule(opacity: 0.85)
                QBig(value: total, unit: ctx.unitSymbol, size: 26, unitSize: 11, tracking: 0, lh: 0.9)
            }
        case .m3:
            QStack(justify: .center, gap: 14) {
                QKick(text: monthYear)
                calendar(size: 12, rowGap: 9, header: true)
            }
        case .m4:
            QSplit {
                VStack(alignment: .leading, spacing: q(8)) {
                    QKick(text: monthYear)
                    QBig(value: total, unit: ctx.unitSymbol, size: 46, unitSize: 12, tracking: -1)
                }
            } bottom: {
                calendar(size: 9, rowGap: 7, header: false)
            }
        case .m5:
            QStack(justify: .center, gap: 12) {
                QBig(value: "\(p.daysRun)", unit: "/\(p.pastDays.count)", size: 104, unitSize: 30,
                     tracking: -3, lh: 0.8, gap: 0, dimUnit: true)
                QKick(text: "DAYS RUN · \(month)")
            }
        case .m6:
            QStack(gap: 8) {
                QKick(text: "\(month) · \(total) \(ctx.unitUpper)")
                QBars(bars: p.days.map { QBar(height: $0.distanceKm > 0 && maxDay > 0 ? $0.distanceKm / maxDay * 88 : 1) },
                      height: 92, gap: 1.5)
                HStack {
                    Text("1")
                    Spacer(minLength: 0)
                    Text("15")
                    Spacer(minLength: 0)
                    Text("\(p.days.count)")
                }
                .font(QF.mono(6.5)).opacity(0.6)
            }
        case .m7:
            byWeek
        case .m8:
            QStack(justify: .center, gap: 16, center: true) {
                ZStack {
                    QRing(fraction: goal.fraction, r: 50, box: 108, line: 4)
                    Text("\(goal.percent)%").font(QF.num(34)).tracking(q(-0.5))
                }
                VStack(spacing: q(5)) {
                    let g = ctx.forGoal(goal.type)
                    Text("\(g.goalNumber(goal.current)) / \(g.goalTargetText(goal)) \(g.goalUnit)").font(QF.numSemi(15))
                    QKick(text: "\(month) GOAL", opacity: 0.6)
                }
            }
        case .m9:
            goalLine
        case .m11:
            QStack {
                QKick(text: monthYear).padding(.bottom, q(12))
                QLedgerRow(value: total, label: ctx.unitUpper)
                QLedgerRow(value: "\(p.totals.runs)", label: "RUNS")
                QLedgerRow(value: ShareFormat.shortDuration(minutes: p.totals.durationMinutes), label: "TIME", last: true)
            }
        case .m12:
            let prevStart = ctx.calendar.date(byAdding: .month, value: -1, to: p.interval.start) ?? p.interval.start
            let cur = p.totals.distanceKm, prev = p.previousTotals.distanceKm
            let top = max(cur, prev, 0.0001)
            QStack(gap: 14) {
                VStack(alignment: .leading, spacing: q(6)) {
                    QKick(text: "VS \(ctx.format(prevStart, "MMMM").uppercased())")
                    QBig(value: QFormat.signed((cur - prev) * ctx.unit.conversionFromKm), unit: ctx.unitSymbol,
                         size: 52, unitSize: 13, tracking: -1)
                }
                QCompare(rows: [
                    QCompareRow(label: ctx.format(prevStart, "MMM").uppercased(), value: QFormat.distance(prev, ctx),
                                fraction: prev / top, isCurrent: false),
                    QCompareRow(label: ctx.format(p.interval.start, "MMM").uppercased(), value: total,
                                fraction: cur / top, isCurrent: true)
                ])
            }
        default: // m1
            QSplit {
                QKick(text: monthYear)
            } bottom: {
                QBig(value: total, unit: ctx.unitSymbol, size: 66)
            }
        }
    }

    /// 일요일 시작 달력 (디자인 S M T W T F S)
    private func calendar(size: CGFloat, rowGap: CGFloat, header: Bool) -> some View {
        let first = ctx.calendar.component(.weekday, from: p.interval.start) - 1
        let cells = Int((Double(first + p.days.count) / 7).rounded(.up)) * 7
        let rows = cells / 7
        return VStack(spacing: q(rowGap)) {
            if header {
                HStack(spacing: 0) {
                    ForEach(Array(["S", "M", "T", "W", "T", "F", "S"].enumerated()), id: \.offset) { _, l in
                        Text(l).font(QF.mono(6.5)).opacity(0.6).frame(maxWidth: .infinity)
                    }
                }
            }
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { c in
                        let i = r * 7 + c - first
                        Group {
                            if i >= 0 && i < p.days.count {
                                let d = p.days[i]
                                QDot(on: d.totals.runs > 0, size: size, dim: d.isFuture ? 0.12 : 0.3)
                            } else {
                                Color.clear.frame(width: q(size), height: q(size))
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var byWeek: some View {
        // 1–7, 8–14, … 날짜 구간
        let chunks = stride(from: 0, to: p.days.count, by: 7).map { Array(p.days[$0..<min($0 + 7, p.days.count)]) }
        let kms = chunks.map { sumTotals($0).distanceKm }
        let top = max(kms.max() ?? 0, 0.0001)
        let mon = ctx.format(p.interval.start, "MMM").uppercased()
        return QStack(gap: 10) {
            QKick(text: "\(month) BY WEEK").padding(.bottom, q(4))
            ForEach(Array(chunks.enumerated()), id: \.offset) { i, chunk in
                let a = i * 7 + 1, b = i * 7 + chunk.count
                VStack(alignment: .leading, spacing: q(3)) {
                    HStack {
                        Text("\(mon) \(a == b ? "\(a)" : "\(a)–\(b)")").opacity(0.6)
                        Spacer(minLength: 0)
                        Text(QFormat.distance(kms[i], ctx))
                    }
                    .font(QF.mono(6.5))
                    WeekBar(fraction: kms[i] / top, best: kms[i] == kms.max() && kms[i] > 0)
                }
            }
        }
    }

    private var goalLine: some View {
        let g = ctx.forGoal(goal.type)
        let target = goal.target
        var sum = 0.0
        var pts = [CGPoint(x: 0, y: 110)]
        let values = p.pastDays.map { goalValue($0.totals, goal.type, ctx) }
        // 목표를 넘긴 달에는 선이 위로 뚫고 나가지 않게 합계에 맞춘다
        let scale = max(target, values.reduce(0, +), 0.0001)
        for (i, v) in values.enumerated() {
            sum += v
            pts.append(CGPoint(x: CGFloat(i + 1) / CGFloat(max(p.days.count, 1)) * 143,
                               y: 110 - CGFloat(sum / scale) * 110))
        }
        return QSplit {
            VStack(alignment: .leading, spacing: q(6)) {
                Text(g.goalNumber(goal.current)).font(QF.num(44)).tracking(q(-1)).lineLimit(1).minimumScaleFactor(0.5)
                    .frame(height: q(44 * 0.85))
                QKick(text: "OF \(g.goalTargetText(goal)) \(g.goalUnit.uppercased()) · \(month)")
            }
        } bottom: {
            QLineChart(points: pts, goalDiagonal: target > 0)
        }
    }
}

/// 비율 막대 (m7 주별)
private struct WeekBar: View {
    let fraction: Double
    let best: Bool
    @Environment(\.shareInk) private var ink
    var body: some View {
        GeometryReader { g in
            RoundedRectangle(cornerRadius: q(1)).fill(ink.fg)
                .opacity(best ? 1 : 0.45)
                .frame(width: g.size.width * min(max(fraction, 0), 1))
        }
        .frame(height: q(5))
    }
}

// MARK: - Quarter

private struct QuietQuarterCard: View {
    let layout: QuietLayout
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext

    private var total: String { QFormat.distance(p.totals.distanceKm, ctx) }
    private var quarterNumber: Int { (ctx.calendar.component(.month, from: p.interval.start) - 1) / 3 + 1 }
    private var qShort: String { "Q\(quarterNumber)" }
    private var qLabel: String { "Q\(quarterNumber) \(ctx.format(p.interval.start, "yyyy"))" }
    private var monthNames: [String] { p.months.map { ctx.format($0.start, "MMM").uppercased() } }
    private var bestMonthIndex: Int {
        p.months.indices.max { p.months[$0].distanceKm < p.months[$1].distanceKm } ?? 0
    }

    var body: some View {
        switch layout {
        case .q2:
            threeMonths
        case .q3:
            goalsHit
        case .q4:
            let weeks = p.weekChunks(ctx.mondayCalendar)
            let kms = weeks.map { sumTotals($0).distanceKm }
            let top = kms.max() ?? 0
            QStack(gap: 8) {
                QKick(text: "\(qLabel) · \(weeks.count) WEEKS").padding(.bottom, q(4))
                QBars(bars: kms.map { QBar(height: $0 > 0 && top > 0 ? $0 / top * 106 : 1, opacity: $0 == top && $0 > 0 ? 1 : 0.55) },
                      height: 110, gap: 3)
                monthLabels
            }
        case .q5:
            heatmap
        case .q6:
            bestMonth(kicker: "BEST MONTH OF \(qShort)", size: 36, tracking: -1.6)
        case .q9:
            climb
        case .q10:
            longest(kicker: "LONGEST RUN · \(qShort)")
        case .q11:
            QStack {
                QKick(text: qLabel).padding(.bottom, q(12))
                QLedgerRow(value: total, label: ctx.unitUpper)
                QLedgerRow(value: "\(p.totals.runs)", label: "RUNS")
                QLedgerRow(value: ShareFormat.shortDuration(minutes: p.totals.durationMinutes), label: "TIME", last: true)
            }
        case .q12:
            let prevStart = ctx.calendar.date(byAdding: .month, value: -3, to: p.interval.start) ?? p.interval.start
            let prevQ = (ctx.calendar.component(.month, from: prevStart) - 1) / 3 + 1
            compare(kicker: "VS Q\(prevQ) \(ctx.format(prevStart, "yyyy"))", prevLabel: "Q\(prevQ)", curLabel: qShort)
        default: // q1
            QStack {
                QBig(value: total, unit: ctx.unitSymbol, size: 66)
            }
        }
    }

    private var monthLabels: some View {
        HStack {
            ForEach(Array(monthNames.enumerated()), id: \.offset) { i, n in
                if i > 0 { Spacer(minLength: 0) }
                Text(n)
            }
        }
        .font(QF.mono(6.5)).opacity(0.6)
    }

    private var threeMonths: some View {
        let top = max(p.months.map(\.distanceKm).max() ?? 0, 0.0001)
        let best = bestMonthIndex
        return QStack(gap: 8) {
            QKick(text: qLabel).padding(.bottom, q(6))
            VStack(spacing: 0) {
                HStack(alignment: .bottom, spacing: q(12)) {
                    ForEach(Array(p.months.enumerated()), id: \.offset) { i, m in
                        VStack(alignment: .leading, spacing: q(5)) {
                            Text(m.isFuture ? "—" : QFormat.distance(m.distanceKm, ctx))
                                .font(QF.numSemi(13)).lineLimit(1).minimumScaleFactor(0.6)
                            MonthBarFill(height: m.distanceKm > 0 ? m.distanceKm / top * 120 : 1,
                                         opacity: i == best && m.distanceKm > 0 ? 1 : 0.45)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(height: q(150), alignment: .bottom)
                QRule()
            }
            HStack(spacing: q(12)) {
                ForEach(Array(monthNames.enumerated()), id: \.offset) { _, n in
                    Text(n).font(QF.mono(6.5)).tracking(q(1)).opacity(0.6).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var goalsHit: some View {
        QStack(gap: 16) {
            VStack(alignment: .leading, spacing: q(6)) {
                QKick(text: "MONTHLY GOALS · \(qShort)")
                QBig(value: "\(p.monthsMet)", unit: "/\(max(p.monthsCounted, 0))", size: 72, unitSize: 26,
                     lh: 0.85, gap: 0, dimUnit: true)
            }
            HStack {
                ForEach(Array(p.monthGoals.enumerated()), id: \.offset) { i, g in
                    if i > 0 { Spacer(minLength: 0) }
                    VStack(spacing: q(6)) {
                        QRing(fraction: g.isFuture ? 0 : g.progress.fraction, r: 16, box: 38, line: 3)
                        Text(ctx.format(g.monthStart, "MMM").uppercased()).font(QF.mono(6.5)).tracking(q(1))
                        Text(g.isFuture ? "—" : "\(g.progress.percent)%").font(QF.mono(6)).opacity(0.6)
                    }
                }
            }
        }
    }

    private var heatmap: some View {
        let cal = ctx.mondayCalendar
        // 월요일 = 0
        let lead = (cal.component(.weekday, from: p.interval.start) + 5) % 7
        let cols = Int((Double(lead + p.days.count) / 7).rounded(.up))
        let cell: CGFloat = 7.5, gap: CGFloat = 2.5
        let width = CGFloat(cols) * cell + CGFloat(cols - 1) * gap
        return QStack(justify: .center, gap: 12) {
            QKick(text: qLabel)
            HStack(alignment: .top, spacing: q(gap)) {
                ForEach(0..<cols, id: \.self) { c in
                    VStack(spacing: q(gap)) {
                        ForEach(0..<7, id: \.self) { r in
                            let i = c * 7 + r - lead
                            HeatCell(state: i >= 0 && i < p.days.count
                                     ? (p.days[i].totals.runs > 0 ? .ran : (p.days[i].isFuture ? .future : .rest))
                                     : .none, size: cell)
                        }
                    }
                }
            }
            monthLabels.frame(width: q(width))
        }
    }

    private var climb: some View {
        let weeks = p.weekChunks(ctx.mondayCalendar)
        let past = weeks.filter { !($0.first?.isFuture ?? true) }
        let totalKm = max(p.totals.distanceKm, 0.0001)
        var sum = 0.0
        var pts = [CGPoint(x: 0, y: 110)]
        for (i, w) in past.enumerated() {
            sum += sumTotals(w).distanceKm
            pts.append(CGPoint(x: CGFloat(i + 1) / CGFloat(max(weeks.count, 1)) * 143,
                               y: 110 - CGFloat(sum / totalKm) * 106))
        }
        let range = "\(ctx.format(p.interval.start, "MMM")) — \(ctx.format(p.lastDay, "MMM yyyy"))".uppercased()
        return QSplit {
            VStack(alignment: .leading, spacing: q(6)) {
                Text(total).font(QF.num(44)).tracking(q(-1)).lineLimit(1).minimumScaleFactor(0.5)
                    .frame(height: q(44 * 0.85))
                QKick(text: "\(ctx.unitUpper) · \(range)")
            }
        } bottom: {
            QLineChart(points: pts, endDot: pts.count > 1)
        }
    }

    private func bestMonth(kicker: String, size: CGFloat, tracking: CGFloat) -> some View {
        QuietBestMonth(kicker: kicker, month: p.months.isEmpty ? p.interval.start : p.months[bestMonthIndex].start,
                       km: p.months.isEmpty ? 0 : p.months[bestMonthIndex].distanceKm,
                       total: p.totals.distanceKm, size: size, tracking: tracking, ctx: ctx)
    }

    private func longest(kicker: String) -> some View {
        QuietLongest(kicker: kicker, km: p.longestRunKm, date: p.longestRunDate, ctx: ctx)
    }

    private func compare(kicker: String, prevLabel: String, curLabel: String) -> some View {
        QuietCompare(kicker: kicker, prevLabel: prevLabel, curLabel: curLabel,
                     prev: p.previousTotals.distanceKm, cur: p.totals.distanceKm, ctx: ctx)
    }
}

private struct MonthBarFill: View {
    let height: CGFloat
    let opacity: Double
    @Environment(\.shareInk) private var ink
    var body: some View {
        UnevenRoundedRectangle(topLeadingRadius: q(1), topTrailingRadius: q(1))
            .fill(ink.fg).opacity(opacity)
            .frame(maxWidth: .infinity)
            .frame(height: q(height))
    }
}

private struct HeatCell: View {
    enum Kind { case ran, rest, future, none }
    let state: Kind
    let size: CGFloat
    @Environment(\.shareInk) private var ink
    var body: some View {
        Group {
            switch state {
            case .ran: RoundedRectangle(cornerRadius: q(1.5)).fill(ink.fg)
            case .rest: RoundedRectangle(cornerRadius: q(1.5)).strokeBorder(ink.fg, lineWidth: q(0.8)).opacity(0.25)
            case .future: RoundedRectangle(cornerRadius: q(1.5)).strokeBorder(ink.fg, lineWidth: q(0.8)).opacity(0.12)
            case .none: Color.clear
            }
        }
        .frame(width: q(size), height: q(size))
    }
}

/// 가장 많이 뛴 달 (분기·연간)
private struct QuietBestMonth: View {
    let kicker: String
    let month: Date
    let km: Double
    let total: Double
    let size: CGFloat
    let tracking: CGFloat
    let ctx: ShareLayoutContext

    var body: some View {
        QStack(gap: 10) {
            QKick(text: kicker)
            Text(ctx.format(month, "MMMM")).font(QF.sans(size)).tracking(q(tracking)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(height: q(size * 0.95))
            QRule()
            HStack(alignment: .firstTextBaseline) {
                (Text(QFormat.distance(km, ctx)).font(QF.num(30))
                 + Text(" \(ctx.unitSymbol)").font(QF.numSemi(11)))
                    .lineLimit(1)
                    .frame(height: q(30 * 0.9))
                Spacer(minLength: q(4))
                QKick(text: "OF \(QFormat.distance(total, ctx))", size: 6.5, tracking: 0, opacity: 0.6)
            }
        }
    }
}

/// 가장 긴 러닝 (분기·연간)
private struct QuietLongest: View {
    let kicker: String
    let km: Double
    let date: Date?
    let ctx: ShareLayoutContext

    var body: some View {
        QStack(gap: 10) {
            QKick(text: kicker)
            QBig(value: km > 0 ? QFormat.distance(km, ctx) : "—", unit: ctx.unitSymbol, size: 70, unitSize: 14)
            if let date {
                QKick(text: ctx.format(date, "EEE · MMM d").uppercased(), opacity: 0.6)
            }
        }
    }
}

/// 지난 기간 대비 % (분기·연간)
private struct QuietCompare: View {
    let kicker: String
    let prevLabel: String
    let curLabel: String
    let prev: Double
    let cur: Double
    let ctx: ShareLayoutContext

    var body: some View {
        let top = max(cur, prev, 0.0001)
        QStack(gap: 14) {
            VStack(alignment: .leading, spacing: q(6)) {
                QKick(text: kicker)
                Text(QFormat.percentChange(cur, prev)).font(QF.num(72)).tracking(q(-1.5)).lineLimit(1)
                    .frame(height: q(72 * 0.85))
            }
            QCompare(rows: [
                QCompareRow(label: prevLabel, value: QFormat.distance(prev, ctx), fraction: prev / top, isCurrent: false),
                QCompareRow(label: curLabel, value: QFormat.distance(cur, ctx), fraction: cur / top, isCurrent: true)
            ])
        }
    }
}

// MARK: - Year

private struct QuietYearCard: View {
    let layout: QuietLayout
    let p: PeriodShareSummary
    let ctx: ShareLayoutContext

    private var total: String { QFormat.distance(p.totals.distanceKm, ctx) }
    private var year: String { ctx.format(p.interval.start, "yyyy") }
    private var bestMonthIndex: Int {
        p.months.indices.max { p.months[$0].distanceKm < p.months[$1].distanceKm } ?? 0
    }
    private var pastMonths: [ShareBucket] { p.months.filter { !$0.isFuture } }

    var body: some View {
        switch layout {
        case .y2:
            // y축 눈금은 사용자 단위(km/mi) 기준의 깔끔한 값으로 잡는다
            let conv = ctx.unit.conversionFromKm
            let axisMax = QAxis.niceMax(((p.months.map(\.distanceKm).max() ?? 0) * conv))
            let best = bestMonthIndex
            QStack(gap: 8) {
                QKick(text: "\(year) · \(ctx.unitUpper)").padding(.bottom, q(4))
                HStack(alignment: .top, spacing: q(4)) {
                    QAxisLabels(ticks: QAxis.ticks(axisMax), max: axisMax, height: 120)
                    ZStack(alignment: .bottom) {
                        QGridLines(count: 2, height: 120)
                        QBars(bars: p.months.enumerated().map { (i, m) -> QBar in
                            if m.isFuture { return QBar(height: 2, opacity: 0.25) }
                            let v = m.distanceKm * conv
                            return QBar(height: v > 0 ? max(v / axisMax * 120, 2) : 2,
                                        opacity: i == best && m.distanceKm > 0 ? 1 : 0.5)
                        }, height: 120, gap: 4)
                    }
                }
                HStack(spacing: q(4)) {
                    Color.clear.frame(width: q(QAxis.labelWidth), height: 0)
                    HStack(spacing: q(4)) {
                        ForEach(Array(p.months.enumerated()), id: \.offset) { _, m in
                            // 10·11·12는 막대보다 넓어서 줄바꿈 없이 막대 사이 간격까지 쓰게 한다
                            Text(verbatim: "\(ctx.calendar.component(.month, from: m.start))")
                                .font(QF.mono(6)).opacity(0.6).lineLimit(1).fixedSize()
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        case .y3:
            dots
        case .y5:
            QStack(justify: .center, gap: 10) {
                Text(QFormat.grouped(p.totals.distanceKm / 42.195)).font(QF.num(96)).tracking(q(-2.5))
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .frame(height: q(96 * 0.8))
                QKick(text: "MARATHONS, END TO END")
                QRule().padding(.top, q(8))
                QKick(text: "\(total) \(ctx.unitUpper) IN \(year)", size: 6.5, tracking: 1, opacity: 0.6)
            }
        case .y6:
            QuietBestMonth(kicker: "BEST MONTH OF \(year)",
                           month: p.months.isEmpty ? p.interval.start : p.months[bestMonthIndex].start,
                           km: p.months.isEmpty ? 0 : p.months[bestMonthIndex].distanceKm,
                           total: p.totals.distanceKm, size: 32, tracking: -1.5, ctx: ctx)
        case .y7:
            QuietLongest(kicker: "LONGEST RUN · \(year)", km: p.longestRunKm, date: p.longestRunDate, ctx: ctx)
        case .y8:
            QStack(justify: .center, gap: 12) {
                QBig(value: "\(p.daysRun)", unit: "/\(p.pastDays.count)", size: 92, unitSize: 24,
                     tracking: -2.5, lh: 0.8, gap: 0, dimUnit: true)
                QKick(text: "DAYS RUN IN \(year)")
            }
        case .y9:
            climb
        case .y10:
            QStack {
                QKick(text: year).padding(.bottom, q(8))
                ForEach(Array(pastMonths.enumerated()), id: \.offset) { _, m in
                    HStack {
                        Text(ctx.format(m.start, "MMM").uppercased()).opacity(0.6)
                        Spacer(minLength: 0)
                        Text(QFormat.distance(m.distanceKm, ctx))
                    }
                    .font(QF.mono(7.5))
                    .padding(.vertical, q(2.5))
                }
                VStack(spacing: 0) {
                    QRule()
                    HStack(alignment: .firstTextBaseline) {
                        QKick(text: "TOTAL", tracking: 1.2)
                        Spacer(minLength: 0)
                        Text(total).font(QF.num(24)).lineLimit(1).frame(height: q(24 * 0.9))
                    }
                    .padding(.top, q(7))
                }
                .padding(.top, q(5))
            }
        case .y11:
            QStack {
                QKick(text: year).padding(.bottom, q(12))
                QLedgerRow(value: total, label: ctx.unitUpper)
                QLedgerRow(value: "\(p.totals.runs)", label: "RUNS")
                QLedgerRow(value: ShareFormat.shortDuration(minutes: p.totals.durationMinutes), label: "TIME", last: true)
            }
        case .y12:
            let prevYear = ctx.calendar.date(byAdding: .year, value: -1, to: p.interval.start) ?? p.interval.start
            let prev = ctx.format(prevYear, "yyyy")
            QuietCompare(kicker: "VS \(prev)", prevLabel: prev, curLabel: year,
                         prev: p.previousTotals.distanceKm, cur: p.totals.distanceKm, ctx: ctx)
        default: // y1
            QStack {
                QBig(value: total, unit: ctx.unitSymbol, size: 58, unitSize: 14)
            }
        }
    }

    private var dots: some View {
        let cal = ctx.calendar
        return QStack(justify: .center, gap: 12) {
            QKick(text: year)
            VStack(alignment: .leading, spacing: q(4)) {
                ForEach(Array(p.months.enumerated()), id: \.offset) { _, m in
                    let days = p.days.filter { cal.isDate($0.start, equalTo: m.start, toGranularity: .month) }
                    HStack(spacing: q(4)) {
                        Text(verbatim: "\(cal.component(.month, from: m.start))").font(QF.mono(5.5)).opacity(0.6)
                            .lineLimit(1).fixedSize()
                            .frame(width: q(8), alignment: .trailing)
                        HStack(spacing: q(0.9)) {
                            ForEach(0..<31, id: \.self) { i in
                                Circle()
                                    .frame(width: q(3.3), height: q(3.3))
                                    .opacity(i < days.count
                                             ? (days[i].isFuture ? 0.12 : (days[i].totals.runs > 0 ? 1 : 0.18))
                                             : 0)
                            }
                        }
                    }
                }
            }
        }
    }

    private var climb: some View {
        let totalKm = max(p.totals.distanceKm, 0.0001)
        var sum = 0.0
        var pts = [CGPoint(x: 0, y: 110)]
        for (i, m) in pastMonths.enumerated() {
            sum += m.distanceKm
            pts.append(CGPoint(x: CGFloat(i + 1) / CGFloat(max(p.months.count, 1)) * 143,
                               y: 110 - CGFloat(sum / totalKm) * 106))
        }
        let lastMonth = pastMonths.last?.start ?? p.interval.start
        let range = "\(ctx.format(p.interval.start, "MMM")) — \(ctx.format(lastMonth, "MMM yyyy"))".uppercased()
        return QSplit {
            VStack(alignment: .leading, spacing: q(6)) {
                Text(total).font(QF.num(44)).tracking(q(-1)).lineLimit(1).minimumScaleFactor(0.5)
                    .frame(height: q(44 * 0.85))
                QKick(text: "\(ctx.unitUpper) · \(range)")
            }
        } bottom: {
            QLineChart(points: pts, endDot: pts.count > 1)
        }
    }
}
