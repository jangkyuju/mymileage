//
//  QuietWidgetViews.swift
//  MotivationRun (shared: main app + widget extension)
//
//  Quiet 위젯 디자인 — 공유 카드와 같은 말투:
//  Barlow Condensed 큰 숫자 하나, IBM Plex Mono 작은 라벨, 3pt 실선 진행 바.
//  색은 데이터를 나를 때만 쓴다 (진행, 달린 날, 막대).
//
//  앱(설정 › 위젯 레이아웃 미리보기)과 위젯 익스텐션이 같은 뷰를 쓴다.
//  위젯에서는 시스템 content margin이 바깥 여백을 주므로 뷰 자체에는 여백이 없다.
//

import SwiftUI

// MARK: - Fonts (고정 크기 — 위젯은 Dynamic Type으로 커지지 않게)

enum QuietWidgetFont {
    static func number(_ size: CGFloat) -> Font { .custom("BarlowCondensed-Bold", fixedSize: size) }
    static func unit(_ size: CGFloat) -> Font { .custom("BarlowCondensed-SemiBold", fixedSize: size) }
    static func mono(_ size: CGFloat, medium: Bool = false) -> Font {
        .custom(medium ? "IBMPlexMono-Medium" : "IBMPlexMono-Regular", fixedSize: size)
    }
}

// MARK: - Palette

struct QuietWidgetPalette {
    let ink: Color
    let sub: Color
    let faint: Color
    let accent: Color
    let onAccent: Color
    let background: Color

    /// - photo: Pro 배경 사진이 있을 때 (사진 밝기에 따라 흑/백 잉크)
    init(background: ThemeBackground, accent: ThemeAccent, photo: Bool = false, photoIsDark: Bool = false) {
        if photo {
            let base: Color = photoIsDark ? .white : .black
            ink = base
            sub = base.opacity(0.72)
            faint = base.opacity(0.28)
            self.accent = base
            onAccent = photoIsDark ? .black : .white
        } else {
            let tokens = ThemeTokens(background: background, accent: accent)
            ink = background.mainText
            sub = background.subText
            faint = background.grayBg
            self.accent = tokens.accentColor
            onAccent = tokens.accentForeground
        }
        self.background = background.cardBg
    }

    /// 달린 거리 단계(1~3)별 채움 — 캘린더 탭과 같은 세 단계
    func level(_ level: Int) -> Color {
        switch level {
        case 1: return accent.opacity(0.25)
        case 2: return accent.opacity(0.55)
        case 3: return accent
        default: return .clear
        }
    }
}

// MARK: - Data

struct QuietWidgetData {
    let date: Date
    /// 위젯 안의 글자(라벨·날짜·단위)는 앱 언어와 상관없이 항상 영어로 쓴다.
    let language: AppLanguage = .english
    let goalType: GoalType
    let distanceUnit: DistanceUnit
    let current: Double
    let goal: Double
    let remaining: Double
    let progress: Double
    let daysLeft: Int
    let perRun: Double
    let monthName: String
    let daysInMonth: Int
    let today: Int
    let leadingBlanks: Int
    let weekdaySymbols: [String]
    /// 일별 값 (목표 지표, 표시 단위) — index 0 = 1일
    let daily: [Double]
    /// 일별 거리 (표시 단위) — 캘린더 진하기용
    let dailyDistance: [Double]
    let runDays: Int

    init(stats: MonthlyStats?, date: Date, distanceUnit: DistanceUnit,
         runFrequency: RunFrequency, calendar: Calendar = .current) {
        self.date = date
        self.distanceUnit = distanceUnit
        let type = stats?.goalType ?? .distance
        goalType = type
        goal = stats?.goalTarget ?? type.defaultTarget
        // 달이 바뀐 뒤 앱을 아직 열지 않았으면 저장된 합계는 지난달 것 — 목표만 쓰고 합계는 0부터
        let ym = calendar.dateComponents([.year, .month], from: date)
        let live = stats.flatMap { $0.year == ym.year && $0.month == ym.month ? $0 : nil }
        switch type {
        case .distance: current = (live?.totalDistanceKm ?? 0) * distanceUnit.conversionFromKm
        case .calories: current = live?.totalCalories ?? 0
        case .duration: current = (live?.totalDurationMinutes ?? 0) / 60
        }
        remaining = max(goal - current, 0)
        progress = goal > 0 ? min(current / goal, 1) : 0
        daysLeft = remainingDaysInMonth(from: date, calendar: calendar)
        perRun = remaining / runFrequency.expectedSessions(remainingDays: daysLeft)

        let f = DateFormatter()
        f.locale = language.locale
        f.dateFormat = "LLLL"
        monthName = f.string(from: date)

        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
        daysInMonth = calendar.range(of: .day, in: .month, for: date)?.count ?? 30
        today = calendar.component(.day, from: date)
        let firstWeekday = calendar.component(.weekday, from: monthStart)
        leadingBlanks = (firstWeekday - calendar.firstWeekday + 7) % 7
        var symbols = f.veryShortStandaloneWeekdaySymbols ?? ["S", "M", "T", "W", "T", "F", "S"]
        let shift = calendar.firstWeekday - 1
        symbols = Array(symbols[shift...] + symbols[..<shift])
        weekdaySymbols = symbols

        var daily = Array(repeating: 0.0, count: daysInMonth)
        var dist = Array(repeating: 0.0, count: daysInMonth)
        for s in stats?.sessions ?? [] where calendar.isDate(s.date, equalTo: date, toGranularity: .month) {
            let i = calendar.component(.day, from: s.date) - 1
            guard daily.indices.contains(i) else { continue }
            let km = s.distanceKm * distanceUnit.conversionFromKm
            dist[i] += km
            switch type {
            case .distance: daily[i] += km
            case .calories: daily[i] += s.calories
            case .duration: daily[i] += s.durationMinutes / 60
            }
        }
        self.daily = daily
        dailyDistance = dist
        runDays = dist.filter { $0 > 0 }.count
    }

    // MARK: Formatting

    func format(_ v: Double) -> String {
        goalType == .calories ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }

    /// 목표처럼 딱 떨어지는 값은 소수점 없이
    func formatGoal(_ v: Double) -> String {
        v.rounded() == v ? String(format: "%.0f", v) : format(v)
    }

    var unit: String { goalType.displayUnit(distanceUnit: distanceUnit, lang: language) }
    var percent: String { "\(Int((progress * 100).rounded(.down)))%" }
    var daysLeftText: String { String(format: L(.daysLeftFmt, language), daysLeft) }
    var ofGoalText: String { String(format: L(.widgetOfGoalFmt, language), "\(formatGoal(goal)) \(unit)") }
    var toGoText: String { String(format: L(.widgetToGoFmt, language), "\(format(remaining)) \(unit)") }
    var runDaysText: String { String(format: L(.widgetRunDaysFmt, language), runDays) }

    /// 오늘까지 목표 페이스 대비 (+ 앞섬 / − 부족)
    var paceDelta: Double { current - goal * Double(today) / Double(max(daysInMonth, 1)) }

    var paceText: String {
        let d = paceDelta
        if abs(d) < 0.05 { return L(.widgetOnPace, language) }
        return String(format: L(d < 0 ? .widgetBehindPaceFmt : .widgetAheadPaceFmt, language),
                      "\(format(abs(d))) \(unit)")
    }

    /// 캘린더 탭과 같은 기준 (표시 단위로 3 / 6 미만)
    func level(day: Int) -> Int {
        guard dailyDistance.indices.contains(day - 1) else { return 0 }
        let v = dailyDistance[day - 1]
        if v <= 0 { return 0 }
        return v < 3 ? 1 : (v < 6 ? 2 : 3)
    }

    /// 최근 7일 (오늘 포함) — 이번 달 안의 날만
    var last7: [(symbol: String, value: Double, isToday: Bool)] {
        (0..<7).map { back in
            let day = today - 6 + back
            let col = (leadingBlanks + day - 1) % 7
            let sym = weekdaySymbols[(col + 7) % 7]
            let v = day >= 1 && day <= daysInMonth ? daily[day - 1] : 0
            return (sym, v, day == today)
        }
    }

    var last7Total: Double { last7.reduce(0) { $0 + $1.value } }
}

// MARK: - Building blocks

private struct MonoLabel: View {
    let text: String
    var size: CGFloat = 9.5
    var color: Color
    var body: some View {
        Text(text.uppercased())
            .font(QuietWidgetFont.mono(size))
            .kerning(size * 0.15)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

private struct BigNumber: View {
    let value: String
    let unit: String
    let size: CGFloat
    var unitSize: CGFloat? = nil
    var color: Color
    var unitColor: Color? = nil
    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: size * 0.05) {
            Text(value)
                .font(QuietWidgetFont.number(size))
                .kerning(-size * 0.022)
                .foregroundStyle(color)
            Text(unit)
                .font(QuietWidgetFont.unit(unitSize ?? max(size * 0.26, 11)))
                .foregroundStyle(unitColor ?? color)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

private struct Hairline: View {
    let progress: Double
    let p: QuietWidgetPalette
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(p.faint)
                Capsule().fill(p.accent).frame(width: max(geo.size.width * progress, progress > 0 ? 3 : 0))
            }
        }
        .frame(height: 3)
    }
}

/// 점 달력 (작은/중간 위젯)
private struct DotCalendar: View {
    let d: QuietWidgetData
    let p: QuietWidgetPalette
    let dot: CGFloat
    let rowSpacing: CGFloat
    var showHeader = false

    var body: some View {
        let cells = d.leadingBlanks + d.daysInMonth
        let rows = Int(ceil(Double(cells) / 7))
        VStack(spacing: rowSpacing) {
            if showHeader {
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { c in
                        Text(d.weekdaySymbols[c])
                            .font(QuietWidgetFont.mono(7.5))
                            .foregroundStyle(p.sub)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { c in
                        cell(day: r * 7 + c - d.leadingBlanks + 1)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    @ViewBuilder private func cell(day: Int) -> some View {
        if day < 1 || day > d.daysInMonth {
            Color.clear.frame(width: dot, height: dot)
        } else {
            let lv = d.level(day: day)
            Circle()
                .fill(p.level(lv))
                .overlay(Circle().strokeBorder(lv == 0 ? p.faint : .clear, lineWidth: 1))
                .frame(width: dot, height: dot)
                .opacity(day > d.today ? 0.45 : 1)
                .padding(1.5)
                .overlay(Circle().strokeBorder(day == d.today ? p.ink : .clear, lineWidth: 1.2))
        }
    }
}

/// 막대 (일별 값)
private struct Bars: View {
    let values: [Double]
    let highlightEmpty: (Int) -> Bool   // 빈 날을 트랙으로 표시할지
    let p: QuietWidgetPalette
    let spacing: CGFloat
    var body: some View {
        let top = max(values.max() ?? 0, 0.0001)
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: spacing) {
                ForEach(values.indices, id: \.self) { i in
                    let v = values[i]
                    UnevenRoundedRectangle(topLeadingRadius: 1.5, topTrailingRadius: 1.5)
                        .fill(v > 0 ? p.accent : (highlightEmpty(i) ? p.faint : .clear))
                        .frame(height: v > 0 ? max(geo.size.height * v / top, 3) : 2)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(p.faint).frame(height: 1) }
    }
}

// MARK: - Small

struct QuietSmallWidget: View {
    let design: SmallWidgetDesign
    let d: QuietWidgetData
    let p: QuietWidgetPalette

    var body: some View {
        switch design {
        case .total:
            VStack(alignment: .leading, spacing: 0) {
                MonoLabel(text: d.monthName, color: p.ink)
                Spacer(minLength: 0)
                BigNumber(value: d.format(d.current), unit: d.unit, size: 60, unitSize: 16, color: p.ink)
                MonoLabel(text: d.ofGoalText, size: 9, color: p.sub).padding(.top, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        case .ring:
            VStack(spacing: 8) {
                ZStack {
                    Circle().stroke(p.faint, lineWidth: 3)
                    Circle().trim(from: 0, to: d.progress)
                        .stroke(p.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    HStack(alignment: .lastTextBaseline, spacing: 1) {
                        Text("\(Int((d.progress * 100).rounded(.down)))").font(QuietWidgetFont.number(42))
                        Text("%").font(QuietWidgetFont.unit(15))
                    }
                    .foregroundStyle(p.ink)
                }
                .padding(2)
                MonoLabel(text: "\(d.format(d.current)) / \(d.formatGoal(d.goal)) \(d.unit)", size: 9, color: p.sub)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .calendar:
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    MonoLabel(text: d.monthName, color: p.ink)
                    Spacer(minLength: 4)
                    MonoLabel(text: d.runDaysText, size: 8.5, color: p.sub)
                }
                Spacer(minLength: 6)
                DotCalendar(d: d, p: p, dot: 10, rowSpacing: 3)
                Spacer(minLength: 6)
                BigNumber(value: d.format(d.current), unit: d.unit, size: 22, unitSize: 11, color: p.ink)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        case .week:
            VStack(alignment: .leading, spacing: 0) {
                MonoLabel(text: L(.widgetLast7Days, d.language), color: p.ink)
                BigNumber(value: d.format(d.last7Total), unit: d.unit, size: 34, unitSize: 12, color: p.ink)
                    .padding(.top, 6)
                Spacer(minLength: 8)
                let week = d.last7
                Bars(values: week.map(\.value), highlightEmpty: { _ in true }, p: p, spacing: 6)
                    .frame(height: 44)
                HStack(spacing: 6) {
                    ForEach(week.indices, id: \.self) { i in
                        Text(week[i].symbol)
                            .font(QuietWidgetFont.mono(8))
                            .foregroundStyle(week[i].isToday ? p.ink : p.sub)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Medium

struct QuietMediumWidget: View {
    let design: WidgetDesign
    let d: QuietWidgetData
    let p: QuietWidgetPalette

    var body: some View {
        Group {
            switch design {
            case .minimal: total
            case .compact: progress
            case .complete: plan
            case .calendar: calendar
            case .dailyBars: bars
            case .goalPace: pace
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var dateText: String {
        let f = DateFormatter()
        f.locale = d.language.locale
        f.setLocalizedDateFormatFromTemplate("EEE MMM d")
        return f.string(from: d.date)
    }

    private var total: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                MonoLabel(text: dateText, color: p.ink)
                Spacer()
                MonoLabel(text: "MyMileage", color: p.sub)
            }
            Spacer(minLength: 0)
            BigNumber(value: d.format(d.current), unit: d.unit, size: 82, unitSize: 20, color: p.ink)
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                MonoLabel(text: d.monthName, color: p.ink)
                Spacer()
                MonoLabel(text: d.daysLeftText, color: p.sub)
            }
            Spacer(minLength: 0)
            BigNumber(value: d.format(d.current), unit: "/ \(d.formatGoal(d.goal)) \(d.unit)",
                      size: 58, unitSize: 21, color: p.ink, unitColor: p.sub)
            Hairline(progress: d.progress, p: p).padding(.top, 12)
            HStack {
                MonoLabel(text: d.percent, size: 9, color: p.ink)
                Spacer()
                MonoLabel(text: d.toGoText, size: 9, color: p.sub)
            }
            .padding(.top, 8)
        }
    }

    private var plan: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                MonoLabel(text: d.monthName, color: p.ink)
                Spacer(minLength: 0)
                BigNumber(value: d.format(d.current), unit: d.unit, size: 58, unitSize: 16, color: p.ink)
                Hairline(progress: d.progress, p: p).padding(.top, 10)
            }
            Rectangle().fill(p.faint).frame(width: 1)
            VStack(alignment: .leading, spacing: 0) {
                stat(L(.widgetGoal, d.language), d.formatGoal(d.goal))
                Spacer(minLength: 4)
                stat(L(.widgetRemainingPrefix, d.language), d.format(d.remaining))
                Spacer(minLength: 4)
                stat(L(.widgetPerRun, d.language), d.format(d.perRun))
            }
            .frame(width: 104, alignment: .leading)
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            MonoLabel(text: label, size: 8.5, color: p.sub)
            BigNumber(value: value, unit: d.unit, size: 23, unitSize: 11, color: p.ink)
        }
    }

    private var calendar: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                MonoLabel(text: d.monthName, color: p.ink)
                Spacer(minLength: 0)
                BigNumber(value: d.format(d.current), unit: d.unit, size: 50, unitSize: 14, color: p.ink)
                MonoLabel(text: d.runDaysText, size: 9, color: p.sub).padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            DotCalendar(d: d, p: p, dot: 13, rowSpacing: 3, showHeader: true)
                .frame(width: 158)
                .frame(maxHeight: .infinity)
        }
    }

    private var bars: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                MonoLabel(text: d.monthName, color: p.ink)
                Spacer()
                BigNumber(value: d.format(d.current), unit: d.unit, size: 28, unitSize: 12, color: p.ink)
            }
            Spacer(minLength: 8)
            Bars(values: d.daily, highlightEmpty: { $0 + 1 <= d.today }, p: p, spacing: 2.5)
            HStack {
                Text("1"); Spacer(); Text("15"); Spacer(); Text("\(d.daysInMonth)")
            }
            .font(QuietWidgetFont.mono(8))
            .foregroundStyle(p.sub)
            .padding(.top, 5)
        }
    }

    private var pace: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 0) {
                MonoLabel(text: d.monthName, color: p.ink)
                Spacer(minLength: 0)
                BigNumber(value: d.format(d.current), unit: d.unit, size: 44, unitSize: 13, color: p.ink)
                Text(d.paceText.uppercased())
                    .font(QuietWidgetFont.mono(8.5))
                    .kerning(0.8)
                    .foregroundStyle(p.sub)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 6)
            }
            .frame(width: 118, alignment: .leading)
            PaceChart(d: d, p: p)
        }
    }
}

/// 누적 vs 목표 페이스(점선)
private struct PaceChart: View {
    let d: QuietWidgetData
    let p: QuietWidgetPalette
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let top = max(d.goal, d.current, 0.0001)
            let n = Double(max(d.daysInMonth, 1))
            ZStack(alignment: .topTrailing) {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h))
                    path.addLine(to: CGPoint(x: w, y: h - h * d.goal / top))
                }
                .stroke(p.sub, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                Path { path in
                    path.move(to: CGPoint(x: 0, y: h)); path.addLine(to: CGPoint(x: w, y: h))
                }
                .stroke(p.faint, lineWidth: 1)
                Path { path in
                    var cum = 0.0
                    path.move(to: CGPoint(x: 0, y: h))
                    for day in 1...max(min(d.today, d.daysInMonth), 1) {
                        cum += d.daily[day - 1]
                        path.addLine(to: CGPoint(x: w * Double(day) / n, y: h - h * cum / top))
                    }
                }
                .stroke(p.accent, style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round))
                Text(d.formatGoal(d.goal))
                    .font(QuietWidgetFont.mono(8))
                    .foregroundStyle(p.sub)
                    .offset(y: -12)
            }
        }
        .padding(.top, 12)
    }
}

// MARK: - Large

struct QuietLargeWidget: View {
    let d: QuietWidgetData
    let p: QuietWidgetPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                MonoLabel(text: monthYear, color: p.ink)
                Spacer()
                MonoLabel(text: d.daysLeftText, color: p.sub)
            }
            Spacer(minLength: 8)
            BigNumber(value: d.format(d.current), unit: "/ \(d.formatGoal(d.goal)) \(d.unit)",
                      size: 70, unitSize: 23, color: p.ink, unitColor: p.sub)
            Hairline(progress: d.progress, p: p).padding(.top, 12)
            Spacer(minLength: 12)
            calendarGrid
            Spacer(minLength: 12)
            Rectangle().fill(p.faint).frame(height: 1)
            HStack(alignment: .top) {
                stat(L(.widgetRunDays, d.language), "\(d.runDays)", unit: "")
                stat(L(.widgetRemainingPrefix, d.language), d.format(d.remaining), unit: d.unit)
                stat(L(.widgetPerRun, d.language), d.format(d.perRun), unit: d.unit)
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var monthYear: String {
        let f = DateFormatter()
        f.locale = d.language.locale
        f.setLocalizedDateFormatFromTemplate("LLLL yyyy")
        return f.string(from: d.date)
    }

    private func stat(_ label: String, _ value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            MonoLabel(text: label, size: 8.5, color: p.sub)
            BigNumber(value: value, unit: unit, size: 22, unitSize: 11, color: p.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var calendarGrid: some View {
        let rows = Int(ceil(Double(d.leadingBlanks + d.daysInMonth) / 7))
        return VStack(spacing: 4) {
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { c in
                    Text(d.weekdaySymbols[c])
                        .font(QuietWidgetFont.mono(8))
                        .foregroundStyle(p.sub)
                        .frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { c in
                        dayCell(r * 7 + c - d.leadingBlanks + 1)
                    }
                }
            }
        }
    }

    @ViewBuilder private func dayCell(_ day: Int) -> some View {
        if day < 1 || day > d.daysInMonth {
            Color.clear.frame(maxWidth: .infinity).frame(height: 20)
        } else {
            let lv = d.level(day: day)
            Text("\(day)")
                .font(QuietWidgetFont.mono(9))
                .foregroundStyle(lv >= 2 ? p.onAccent : (day > d.today ? p.sub : p.ink))
                .frame(maxWidth: .infinity)
                .frame(height: 20)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(p.level(lv)))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(day == d.today ? p.ink : (lv == 0 ? p.faint : .clear),
                                      lineWidth: day == d.today ? 1.5 : 1)
                )
                .opacity(day > d.today ? 0.5 : 1)
        }
    }
}

// MARK: - Lock screen (시스템이 색을 입히므로 단색)

struct QuietLockCircular: View {
    let d: QuietWidgetData
    var body: some View {
        ZStack {
            Circle().stroke(.primary.opacity(0.3), lineWidth: 3)
            Circle().trim(from: 0, to: d.progress)
                .stroke(.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(d.format(d.current))
                    .font(QuietWidgetFont.number(20))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(d.unit.uppercased())
                    .font(QuietWidgetFont.mono(7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 8)
        }
        .padding(2)
    }
}

struct QuietLockRectangular: View {
    let d: QuietWidgetData
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(d.monthName.uppercased()).font(QuietWidgetFont.mono(9)).kerning(1.1)
                Spacer()
                Text(d.percent).font(QuietWidgetFont.mono(9)).opacity(0.7)
            }
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(d.format(d.current)).font(QuietWidgetFont.number(28))
                Text("/ \(d.formatGoal(d.goal)) \(d.unit)").font(QuietWidgetFont.unit(13)).opacity(0.7)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.3))
                    Capsule().fill(.primary).frame(width: max(geo.size.width * d.progress, d.progress > 0 ? 3 : 0))
                }
            }
            .frame(height: 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct QuietLockInline: View {
    let d: QuietWidgetData
    var body: some View {
        Label("\(d.format(d.current)) / \(d.formatGoal(d.goal)) \(d.unit) · \(d.daysLeftText)",
              systemImage: "figure.run")
    }
}

// MARK: - Locked (Pro 필요)

struct QuietLockedWidget: View {
    let d: QuietWidgetData
    let p: QuietWidgetPalette
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MonoLabel(text: "MyMileage Pro", color: p.ink)
            Spacer(minLength: 0)
            Image(systemName: "lock")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(p.sub)
            Text(L(.lockWidgetProRequired, d.language))
                .font(QuietWidgetFont.mono(10))
                .foregroundStyle(p.sub)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - App preview (설정 화면 미리보기 — 위젯 여백·배경까지 흉내)

enum QuietWidgetPreviewSize {
    case small, medium, large
    var size: CGSize {
        switch self {
        case .small: return CGSize(width: 170, height: 170)
        case .medium: return CGSize(width: 364, height: 170)
        case .large: return CGSize(width: 364, height: 382)
        }
    }
}

struct QuietWidgetPreview<Content: View>: View {
    let size: QuietWidgetPreviewSize
    let palette: QuietWidgetPalette
    var scale: CGFloat = 1
    @ViewBuilder let content: () -> Content

    var body: some View {
        let s = size.size
        content()
            .padding(16)
            .frame(width: s.width, height: s.height)
            .background(palette.background)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(palette.faint, lineWidth: 1 / max(scale, 0.01)))
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: s.width * scale, height: s.height * scale, alignment: .topLeading)
            .environment(\.dynamicTypeSize, .large)
    }
}
