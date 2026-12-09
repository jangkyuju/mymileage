//
//  ShareSummary.swift
//  MotivationRun
//
//  공유 화면(투명 PNG 레이아웃)용 데이터 계산.
//  UI와 저장소에 의존하지 않는 순수 계산만 둔다 — 단위 테스트 대상.
//
//  - 기록 단위: 개별 Run / 주간(월요일 시작) / 월간 / 분기 / 연간
//  - 거리는 km로 계산하고, 목표 진행률만 사용자 단위(km/mi)로 비교한다
//    (goalTarget은 표시 단위로 저장되어 있음 — ContentView의 진행률 계산과 동일).
//  - 진행 중인 기간은 "오늘까지(asOf)" 기준으로 계산한다.
//

import Foundation

// MARK: - Period kind

enum SharePeriodKind: String, CaseIterable, Identifiable {
    case run, week, month, quarter, year
    var id: String { rawValue }
}

// MARK: - Totals

struct ShareTotals: Equatable {
    var runs: Int = 0
    var distanceKm: Double = 0
    var durationMinutes: Double = 0
    var calories: Double = 0

    init() {}

    init(_ sessions: [RunSession]) {
        runs = sessions.count
        distanceKm = sessions.reduce(0) { $0 + $1.distanceKm }
        durationMinutes = sessions.reduce(0) { $0 + $1.durationMinutes }
        calories = sessions.reduce(0) { $0 + $1.calories }
    }

    /// 평균 페이스 (분/km). 거리 0이면 0.
    var paceMinPerKm: Double {
        distanceKm > 0 ? durationMinutes / distanceKm : 0
    }

    /// 러닝 1회 평균 거리 (km). 러닝 0회면 0.
    var avgDistancePerRunKm: Double {
        runs > 0 ? distanceKm / Double(runs) : 0
    }
}

// MARK: - Goal progress

struct ShareGoalProgress: Equatable {
    let type: GoalType
    /// 목표 (거리는 사용자 표시 단위, 칼로리는 kcal, 시간은 hr)
    let target: Double
    /// 현재 값 (target과 같은 단위)
    let current: Double

    /// 진행률 (1.0 = 100%, 초과 가능 — 표시할 때 막대는 1.0에서 자름)
    var fraction: Double { target > 0 ? current / target : 0 }
    var clampedFraction: Double { min(max(fraction, 0), 1) }
    /// 표시용 정수 % (내림: 99.6% → 99, 목표 미달인데 100으로 보이지 않게)
    var percent: Int { Int((fraction * 100 + 1e-10).rounded(.down)) }
    var isMet: Bool { target > 0 && current >= target }

    static func make(type: GoalType, target: Double, totals: ShareTotals, unit: DistanceUnit) -> ShareGoalProgress {
        let current: Double
        switch type {
        case .distance: current = totals.distanceKm * unit.conversionFromKm
        case .calories: current = totals.calories
        case .duration: current = totals.durationMinutes / 60
        }
        return ShareGoalProgress(type: type, target: target, current: current)
    }
}

/// 한 달의 목표 진행 상황 (분기·연간 카드의 월별 막대, 주간·개별 카드의 "Oct goal")
struct ShareMonthGoal: Equatable {
    let monthStart: Date
    let progress: ShareGoalProgress
    /// asOf보다 뒤에 시작하는 달 (아직 오지 않은 달 — 흐리게 표시)
    let isFuture: Bool
    /// asOf가 속한 달 (진행 중)
    let isCurrent: Bool
}

// MARK: - Buckets

/// 하루 또는 한 달 단위 집계 칸 (막대·히트맵용)
struct ShareBucket: Equatable {
    let start: Date
    let totals: ShareTotals
    /// asOf 이후의 칸 (아직 오지 않음)
    let isFuture: Bool
    /// asOf가 들어 있는 칸 (오늘 / 이번 달)
    let isCurrent: Bool
    /// 히트맵 강도 0…3 (0 = 안 뜀). 일별 칸에서만 의미 있음.
    let level: Int

    var distanceKm: Double { totals.distanceKm }
}

// MARK: - Summaries

struct RunShareSummary: Equatable {
    let session: RunSession
    /// 이 러닝이 속한 달의 목표 진행률 — 그 달 1일부터 이 러닝까지 누적 (이 러닝 포함)
    let monthGoal: ShareGoalProgress
    let monthStart: Date
    /// 그 달의 몇 번째 러닝인지 (1부터, 이 러닝 포함)
    var runNumberInMonth: Int = 1

    static func == (a: RunShareSummary, b: RunShareSummary) -> Bool {
        a.session.id == b.session.id && a.monthGoal == b.monthGoal && a.monthStart == b.monthStart
            && a.runNumberInMonth == b.runNumberInMonth
    }
}

struct PeriodShareSummary: Equatable {
    let kind: SharePeriodKind
    /// [start, end) — end는 다음 기간의 시작
    let interval: DateInterval
    /// 계산 기준 시각: 끝난 기간이면 마지막 순간, 진행 중이면 now
    let asOf: Date
    let isInProgress: Bool
    let totals: ShareTotals
    /// 기간 안의 모든 날 (주 7칸, 월 28–31칸, 분기 ~91칸, 연 365/366칸)
    let days: [ShareBucket]
    /// 기간 안의 달 (주·월 1칸, 분기 3칸, 연 12칸)
    let months: [ShareBucket]
    /// months와 같은 순서의 월별 목표 진행률. 주간은 asOf가 속한 달 하나.
    let monthGoals: [ShareMonthGoal]
    /// 바로 앞 기간(지난주·지난달·지난 분기·작년) 전체 합계
    var previousTotals: ShareTotals = ShareTotals()
    /// 기간 안에서 가장 긴 러닝 (거리 km, 시작 시각). 러닝이 없으면 nil.
    var longestRunKm: Double = 0
    var longestRunDate: Date? = nil

    /// 끝난 달 중 목표를 달성한 달 수 / 끝났거나 진행 중인 달 수 ("3 of 9 met")
    var monthsMet: Int { monthGoals.filter { !$0.isFuture && $0.progress.isMet }.count }
    var monthsCounted: Int { monthGoals.filter { !$0.isFuture }.count }
}

// MARK: - Builder

extension RunSession {
    /// 같은 러닝인지 — 앱 id, Health 운동 id, 또는 시작 시각·거리가 같은 기록.
    /// 화면마다 기록을 따로 불러와 id가 다를 수 있어서 id만으로는 비교하지 않는다.
    func isSameRun(as other: RunSession) -> Bool {
        id == other.id
            || (hkWorkoutID != nil && hkWorkoutID == other.hkWorkoutID)
            || (date == other.date && distanceKm == other.distanceKm)
    }
}

struct ShareSummaryBuilder {
    let sessions: [RunSession]
    let goalType: GoalType
    let distanceUnit: DistanceUnit
    /// Target fallback for callers without monthly history.
    /// monthlyGoal supplies both historical goal kind and target when available.
    let goalTarget: (Date) -> Double
    let monthlyGoal: ((Date) -> (type: GoalType, target: Double))?
    let now: Date
    let calendar: Calendar

    init(sessions: [RunSession],
         goalType: GoalType,
         goalTarget: @escaping (Date) -> Double,
         distanceUnit: DistanceUnit,
         now: Date = Date(),
         calendar: Calendar = .current,
         monthlyGoal: ((Date) -> (type: GoalType, target: Double))? = nil) {
        self.sessions = sessions.sorted { $0.date < $1.date }
        self.goalType = goalType
        self.goalTarget = goalTarget
        self.monthlyGoal = monthlyGoal
        self.distanceUnit = distanceUnit
        self.now = now
        var cal = calendar
        cal.firstWeekday = 2 // 주간은 월요일 시작 (디자인 기준)
        cal.minimumDaysInFirstWeek = 4
        self.calendar = cal
    }

    // MARK: Intervals

    /// `date`가 들어 있는 기간. `.run`은 그날 하루.
    func interval(of kind: SharePeriodKind, containing date: Date) -> DateInterval {
        switch kind {
        case .run:
            return calendar.dateInterval(of: .day, for: date)!
        case .week:
            return calendar.dateInterval(of: .weekOfYear, for: date)!
        case .month:
            return calendar.dateInterval(of: .month, for: date)!
        case .quarter:
            let comps = calendar.dateComponents([.year, .month], from: date)
            let firstMonth = ((comps.month! - 1) / 3) * 3 + 1
            let start = calendar.date(from: DateComponents(year: comps.year, month: firstMonth, day: 1))!
            let end = calendar.date(byAdding: .month, value: 3, to: start)!
            return DateInterval(start: start, end: end)
        case .year:
            return calendar.dateInterval(of: .year, for: date)!
        }
    }

    /// 지금이 들어 있는 기간에서 `offset`만큼 이동한 기간 (-1 = 지난 기간)
    func interval(of kind: SharePeriodKind, offset: Int) -> DateInterval {
        let current = interval(of: kind, containing: now)
        guard offset != 0 else { return current }
        let component: Calendar.Component
        var value = offset
        switch kind {
        case .run:     component = .day
        case .week:    component = .weekOfYear
        case .month:   component = .month
        case .quarter: component = .month; value = offset * 3
        case .year:    component = .year
        }
        let moved = calendar.date(byAdding: component, value: value, to: current.start)!
        return interval(of: kind, containing: moved)
    }

    // MARK: Single run

    func runSummary(for session: RunSession) -> RunShareSummary {
        let month = interval(of: .month, containing: session.date)
        var upToRun = sessions.filter { $0.date >= month.start && $0.date <= session.date }
        // 다른 화면에서 받은 러닝이 목록에 아직 없으면(동기화 직후 등) 그 러닝도 목표에 넣는다
        if !sessions.contains(where: { $0.isSameRun(as: session) }) { upToRun.append(session) }
        let goal = monthlyGoal?(month.start) ?? (type: goalType, target: goalTarget(month.start))
        let progress = ShareGoalProgress.make(type: goal.type,
                                              target: goal.target,
                                              totals: ShareTotals(upToRun),
                                              unit: distanceUnit)
        return RunShareSummary(session: session, monthGoal: progress, monthStart: month.start,
                               runNumberInMonth: max(upToRun.count, 1))
    }

    /// 가장 최근 러닝 (개별 Run 탭 기본값)
    var latestSession: RunSession? { sessions.last }

    // MARK: Periods

    func periodSummary(_ kind: SharePeriodKind, offset: Int = 0) -> PeriodShareSummary {
        periodSummary(kind, interval: interval(of: kind, offset: offset))
    }

    func periodSummary(_ kind: SharePeriodKind, interval range: DateInterval) -> PeriodShareSummary {
        let inProgress = range.contains(now)
        // 끝난 기간: 마지막 순간 / 진행 중: now / 아직 안 온 기간: 시작 직전(아무 날도 지나지 않음)
        let asOf: Date
        if inProgress { asOf = now }
        else if range.end <= now { asOf = range.end.addingTimeInterval(-1) }
        else { asOf = range.start.addingTimeInterval(-1) }

        // 끝 시각은 다음 기간의 시작 — 정확히 그 시각의 러닝이 두 기간에 다 잡히지 않게 뺀다
        let inPeriod = sessions.filter { $0.date >= range.start && $0.date < range.end }
        let totals = ShareTotals(inPeriod)

        // 일별 칸
        let todayStart = calendar.startOfDay(for: asOf)
        var dayBuckets: [(start: Date, totals: ShareTotals)] = []
        var cursor = range.start
        while cursor < range.end {
            // 자정이 없는 날(일부 지역의 서머타임)에도 다음 칸이 그날의 시작에 맞도록
            guard let step = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            let next = max(calendar.startOfDay(for: step), cursor.addingTimeInterval(3600))
            let daySessions = inPeriod.filter { $0.date >= cursor && $0.date < next }
            dayBuckets.append((cursor, ShareTotals(daySessions)))
            cursor = next
        }
        let runDays = dayBuckets.filter { $0.totals.runs > 0 }
        let avgDayKm = runDays.isEmpty ? 0 : runDays.reduce(0) { $0 + $1.totals.distanceKm } / Double(runDays.count)
        let days = dayBuckets.map { b in
            ShareBucket(start: b.start,
                        totals: b.totals,
                        isFuture: b.start > todayStart,
                        isCurrent: b.start == todayStart,
                        level: Self.intensityLevel(km: b.totals.distanceKm, runs: b.totals.runs, averageKm: avgDayKm))
        }

        // 월별 칸 (주간은 asOf가 속한 달 하나 — "Oct goal · to 10/9")
        let monthStarts: [Date]
        if kind == .week || kind == .run {
            monthStarts = [interval(of: .month, containing: max(asOf, range.start)).start]
        } else {
            var starts: [Date] = []
            var m = range.start
            while m < range.end {
                starts.append(m)
                m = calendar.date(byAdding: .month, value: 1, to: m)!
            }
            monthStarts = starts
        }
        let currentMonthStart = interval(of: .month, containing: asOf).start

        var months: [ShareBucket] = []
        var goals: [ShareMonthGoal] = []
        for start in monthStarts {
            let monthEnd = calendar.date(byAdding: .month, value: 1, to: start)!
            let isFuture = start > asOf
            let isCurrent = start == currentMonthStart
            // 주간 카드의 월 목표는 그 달 1일부터 asOf까지 (주 밖의 날 포함)
            let goalUpTo = min(monthEnd, asOf.addingTimeInterval(1))
            let monthSessions = sessions.filter { $0.date >= start && $0.date < goalUpTo }
            let monthTotals = ShareTotals(monthSessions)
            let inPeriodMonth = inPeriod.filter { $0.date >= start && $0.date < monthEnd }
            months.append(ShareBucket(start: start,
                                      totals: (kind == .week) ? monthTotals : ShareTotals(inPeriodMonth),
                                      isFuture: isFuture,
                                      isCurrent: isCurrent,
                                      level: 0))
            let goal = monthlyGoal?(start) ?? (type: goalType, target: goalTarget(start))
            goals.append(ShareMonthGoal(monthStart: start,
                                        progress: .make(type: goal.type,
                                                        target: goal.target,
                                                        totals: monthTotals,
                                                        unit: distanceUnit),
                                        isFuture: isFuture,
                                        isCurrent: isCurrent))
        }

        let previousRange = interval(of: kind, containing: range.start.addingTimeInterval(-1))
        let previousTotals = ShareTotals(sessions.filter { $0.date >= previousRange.start && $0.date < previousRange.end })
        let longest = inPeriod.max { $0.distanceKm < $1.distanceKm }

        return PeriodShareSummary(kind: kind,
                                  interval: range,
                                  asOf: asOf,
                                  isInProgress: inProgress,
                                  totals: totals,
                                  days: days,
                                  months: months,
                                  monthGoals: goals,
                                  previousTotals: previousTotals,
                                  longestRunKm: longest?.distanceKm ?? 0,
                                  longestRunDate: longest?.date)
    }

    // MARK: Heatmap level

    /// 그날 거리를 기간 내 "뛴 날 평균"과 비교해 1…3 단계로. 안 뛴 날은 0.
    static func intensityLevel(km: Double, runs: Int, averageKm: Double) -> Int {
        guard runs > 0 else { return 0 }
        guard averageKm > 0 else { return 1 }
        let ratio = km / averageKm
        if ratio < 0.75 { return 1 }
        if ratio < 1.25 { return 2 }
        return 3
    }
}

// MARK: - Formatting

enum ShareFormat {
    /// 거리 숫자 (단위 변환 포함). 개별 러닝은 소수 2자리("8.00"), 나머지는 1자리.
    static func distance(_ km: Double, unit: DistanceUnit, decimals: Int = 1) -> String {
        String(format: "%.\(decimals)f", km * unit.conversionFromKm)
    }

    /// 페이스 5'36" (사용자 단위당)
    static func pace(minPerKm: Double, unit: DistanceUnit) -> String {
        guard minPerKm > 0 else { return "-" }
        let perUnit = minPerKm / unit.conversionFromKm
        let total = Int((perUnit * 60).rounded())
        return "\(total / 60)'\(String(format: "%02d", total % 60))\""
    }

    /// 시계 형식 1:15:02 / 44:48 (1시간 미만이면 분:초)
    static func clock(minutes: Double) -> String {
        let total = Int((minutes * 60).rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// 짧은 형식 1h15m / 44m
    static func shortDuration(minutes: Double) -> String {
        let total = Int(minutes.rounded())
        let h = total / 60, m = total % 60
        return h > 0 ? "\(h)h\(String(format: "%02d", m))m" : "\(m)m"
    }
}
