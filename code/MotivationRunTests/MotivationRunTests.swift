//
//  MotivationRunTests.swift
//  MotivationRunTests
//
//  Created by 주장규 on 2/10/26.
//

import XCTest
import SwiftUI
import UIKit
@testable import MotivationRun

final class MotivationRunTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() throws {
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
        // Any test you write for XCTest can be annotated as throws and async.
        // Mark your test throws to produce an unexpected failure when your test encounters an uncaught error.
        // Mark your test async to allow awaiting for asynchronous code to complete. Check the results with assertions afterwards.
    }

    func testRunJournalEntryRoundTrip() throws {
        let original = RunJournalEntry(difficulty: 0.75, diary: "힘들었지만 완주!", updatedAt: Date(timeIntervalSince1970: 0))
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(RunJournalEntry.self, from: data)
        XCTAssertEqual(decoded.difficulty, 0.75)
        XCTAssertEqual(decoded.diary, "힘들었지만 완주!")
        XCTAssertEqual(decoded.updatedAt, Date(timeIntervalSince1970: 0))
    }

    func testRunSessionDecodesWithoutHkWorkoutID() throws {
        // 구형 JSON에 hkWorkoutID 없어도 nil로 복원되어야 함
        let json = """
        {"id":"E621E1F8-C36C-495A-93FC-0C247A3E6E5F","date":0,"distanceKm":3.5,"calories":200,"durationMinutes":30}
        """
        let data = json.data(using: .utf8)!
        let session = try JSONDecoder().decode(RunSession.self, from: data)
        XCTAssertNil(session.hkWorkoutID)
        XCTAssertEqual(session.distanceKm, 3.5)
    }

    // MARK: - remainingDaysInMonth (오늘 포함)

    private func makeDate(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, cal: Calendar) -> Date {
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = h
        return cal.date(from: comps)!
    }

    private var testCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return cal
    }

    func testRemainingDaysMidMonthIncludesToday() throws {
        let cal = testCalendar
        // 6/15 → 오늘 포함 16일 (15~30)
        let date = makeDate(2026, 6, 15, 12, cal: cal)
        XCTAssertEqual(remainingDaysInMonth(from: date, calendar: cal), 16)
    }

    func testRemainingDaysLastDayIsOne() throws {
        let cal = testCalendar
        // 6/30 23시 → 오늘만 남음 = 1
        let date = makeDate(2026, 6, 30, 23, cal: cal)
        XCTAssertEqual(remainingDaysInMonth(from: date, calendar: cal), 1)
    }

    func testRemainingDaysFirstDayIsFullMonth() throws {
        let cal = testCalendar
        // 6/1 00시 → 6월 전체 30일
        let date = makeDate(2026, 6, 1, 0, cal: cal)
        XCTAssertEqual(remainingDaysInMonth(from: date, calendar: cal), 30)
    }

    func testRemainingDaysTimeOfDayIrrelevant() throws {
        let cal = testCalendar
        let early = remainingDaysInMonth(from: makeDate(2026, 6, 15, 0, cal: cal), calendar: cal)
        let late  = remainingDaysInMonth(from: makeDate(2026, 6, 15, 23, cal: cal), calendar: cal)
        XCTAssertEqual(early, late)
        XCTAssertEqual(early, 16)
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        self.measure {
            // Put the code you want to measure the time of here.
        }
    }

    // MARK: - ThemeStore fallback (1번: 기존 기본값 유지)

    func testThemeFallbackDefaultsMatchLegacy() throws {
        XCTAssertEqual(ThemeStore.fallbackAccent(raw: nil), .blue)
        XCTAssertEqual(ThemeStore.fallbackBackground(raw: nil), .white)
        XCTAssertEqual(ThemeStore.fallbackAccent(raw: "nonsense"), .blue)
        XCTAssertEqual(ThemeStore.fallbackBackground(raw: "nonsense"), .white)
        for accent in ThemeAccent.allCases {
            XCTAssertEqual(ThemeStore.fallbackAccent(raw: accent.rawValue), accent)
        }
        for background in ThemeBackground.allCases {
            XCTAssertEqual(ThemeStore.fallbackBackground(raw: background.rawValue), background)
        }
    }

    func testThemeBackgroundCaseCountUnchanged() throws {
        // 새 케이스 추가는 기존 사용자의 저장값·위젯에 영향을 주므로 명시적 결정 필요
        XCTAssertEqual(ThemeBackground.allCases.count, 2)
    }

    func testResetPreservesProEntitlement() throws {
        XCTAssertFalse(SharedDataManager.resettableKeys.contains("isPro"))
        XCTAssertTrue(SharedDataManager.resettableKeys.contains("themeAccent"))
        XCTAssertTrue(SharedDataManager.resettableKeys.contains("themeBackground"))
        XCTAssertTrue(SharedDataManager.resettableKeys.contains("journalEntries"))
        XCTAssertTrue(SharedDataManager.resettableKeys.contains("galleryImageIDs"))
    }

    func testThemeStoreExplicitInit() throws {
        let store = ThemeStore(accent: .green, background: .black)
        XCTAssertEqual(store.accent, .green)
        XCTAssertEqual(store.background, .black)
        XCTAssertEqual(store.tokens.background, .black)
    }

}

// MARK: - 공유 화면 데이터 계산 (ShareSummary)

final class ShareSummaryTests: XCTestCase {

    // 디자인 샘플과 같은 데이터: 10/3 3.4 km, 10/6(화) 8.0 km, 10/8(목) 5.4 km, 페이스 5'36"/km, 오늘 10/9(금)
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 7) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    private func run(_ y: Int, _ m: Int, _ d: Int, km: Double, pace: Double = 5.6) -> RunSession {
        RunSession(id: UUID(), hkWorkoutID: nil, date: date(y, m, d), distanceKm: km,
                   calories: km * 60, durationMinutes: km * pace)
    }

    private var octoberRuns: [RunSession] {
        [run(2026, 10, 3, km: 3.4), run(2026, 10, 6, km: 8.0), run(2026, 10, 8, km: 5.4)]
    }

    private func builder(_ sessions: [RunSession],
                         now: Date? = nil,
                         unit: DistanceUnit = .km,
                         goal: Double = 115,
                         calendar: Calendar? = nil) -> ShareSummaryBuilder {
        ShareSummaryBuilder(sessions: sessions,
                            goalType: .distance,
                            goalTarget: { _ in goal },
                            distanceUnit: unit,
                            now: now ?? date(2026, 10, 9, 12),
                            calendar: calendar ?? cal)
    }

    func testWeekStartsMondayAndCountsOnlyThatWeek() {
        var sundayFirst = cal
        sundayFirst.firstWeekday = 1
        let week = builder(octoberRuns, calendar: sundayFirst).periodSummary(.week)

        XCTAssertEqual(week.interval.start, cal.startOfDay(for: date(2026, 10, 5)))
        XCTAssertEqual(week.interval.end, cal.startOfDay(for: date(2026, 10, 12)))
        XCTAssertTrue(week.isInProgress)
        XCTAssertEqual(week.totals.runs, 2)
        XCTAssertEqual(week.totals.distanceKm, 13.4, accuracy: 0.001)
        XCTAssertEqual(week.days.count, 7)
        XCTAssertEqual(week.days.map(\.distanceKm), [0, 8.0, 0, 5.4, 0, 0, 0])
        XCTAssertTrue(week.days[4].isCurrent)       // 금 10/9 = 오늘
        XCTAssertFalse(week.days[4].isFuture)
        XCTAssertTrue(week.days[5].isFuture)        // 토
        XCTAssertEqual(ShareFormat.clock(minutes: week.totals.durationMinutes), "1:15:02")
        XCTAssertEqual(ShareFormat.pace(minPerKm: week.totals.paceMinPerKm, unit: .km), "5'36\"")
    }

    func testWeekMonthGoalCountsWholeMonthToDate() {
        // "Oct goal · to 10/9" — 주 밖의 10/3 러닝도 포함해 16.8 / 115 km
        let week = builder(octoberRuns).periodSummary(.week)
        XCTAssertEqual(week.monthGoals.count, 1)
        let goal = week.monthGoals[0].progress
        XCTAssertEqual(goal.current, 16.8, accuracy: 0.001)
        XCTAssertEqual(goal.target, 115)
        XCTAssertEqual(goal.percent, 14)
        XCTAssertFalse(goal.isMet)
    }

    func testRunSummaryGoalCountsUpToThisRun() {
        let runs = octoberRuns   // 계산 속성이라 한 번만 만들어 같은 기록을 쓴다
        let b = builder(runs)
        let tuesday = runs[1]
        let summary = b.runSummary(for: tuesday)
        // 10/1 ~ 10/6 러닝까지: 3.4 + 8.0 = 11.4 km (10/8은 제외)
        XCTAssertEqual(summary.monthGoal.current, 11.4, accuracy: 0.001)
        XCTAssertEqual(summary.monthGoal.percent, 9)
        XCTAssertEqual(b.latestSession?.distanceKm, 5.4)
        XCTAssertEqual(ShareFormat.distance(tuesday.distanceKm, unit: .km, decimals: 2), "8.00")
        XCTAssertEqual(ShareFormat.clock(minutes: tuesday.durationMinutes), "44:48")
    }

    func testRunSummaryIncludesRunMissingFromList() {
        // Log 탭에서 받은 러닝이 아직 목록에 없을 때: 그 러닝 거리도 월 목표에 들어가야 함
        let b = builder(octoberRuns)
        let fresh = RunSession(id: UUID(), hkWorkoutID: UUID(), date: date(2026, 10, 9, 6),
                               distanceKm: 10, calories: 600, durationMinutes: 56)
        XCTAssertEqual(b.runSummary(for: fresh).monthGoal.current, 16.8 + 10, accuracy: 0.001)

        // 같은 Health 운동이면 (id가 달라도) 두 번 세지 않음
        let withHK = octoberRuns.map { s -> RunSession in var s = s; s.hkWorkoutID = s.hkWorkoutID ?? UUID(); return s }
        var logCopy = withHK[1]
        logCopy.id = UUID()
        XCTAssertEqual(builder(withHK).runSummary(for: logCopy).monthGoal.current, 11.4, accuracy: 0.001)
    }

    func testSameRunMatching() {
        let run = octoberRuns[1]
        // Log 탭 복사본: id가 달라도 Health 운동 id가 같으면 같은 러닝
        var hkCopy = run; hkCopy.id = UUID(); hkCopy.hkWorkoutID = UUID()
        var hkOriginal = run; hkOriginal.hkWorkoutID = hkCopy.hkWorkoutID
        XCTAssertTrue(hkCopy.isSameRun(as: hkOriginal))
        // Health id가 없어도 시작 시각·거리가 같으면 같은 러닝
        var plainCopy = run; plainCopy.id = UUID()
        XCTAssertTrue(plainCopy.isSameRun(as: run))
        // 거리가 다르면 다른 러닝, Health id가 둘 다 없다고 같은 러닝은 아님
        var other = run; other.id = UUID(); other.hkWorkoutID = nil; other.distanceKm += 1
        XCTAssertFalse(other.isSameRun(as: run))
    }

    func testPickedRunStaysPutWhenNewRunSyncs() {
        let runs = octoberRuns.sorted { $0.date > $1.date }   // 최신순: 10/8, 10/6, 10/3
        let picked = runs[1]
        XCTAssertEqual(ShareView.pickedRunIndex(picked, in: runs), 1)
        XCTAssertEqual(ShareView.pickedRunIndex(nil, in: runs), 0)

        // 새 러닝이 동기화돼 맨 앞에 들어오고 id도 새로 만들어져도 같은 러닝을 가리킨다
        let fresh = RunSession(id: UUID(), hkWorkoutID: UUID(), date: date(2026, 10, 9, 6),
                               distanceKm: 10, calories: 600, durationMinutes: 56)
        let reloaded = [fresh] + runs.map { s -> RunSession in var s = s; s.id = UUID(); return s }
        let i = ShareView.pickedRunIndex(picked, in: reloaded)
        XCTAssertEqual(i, 2)
        XCTAssertEqual(reloaded[i].date, picked.date)

        // 고른 러닝이 지워지면 그보다 이전 러닝 중 가장 최근 것
        let deleted = reloaded.filter { $0.date != picked.date }
        XCTAssertEqual(deleted[ShareView.pickedRunIndex(picked, in: deleted)].date, runs[2].date)
    }

    func testRunExactlyOnMonthBoundaryCountsOnlyInTheNewMonth() {
        // 10월 1일 0시 정각 — 9월의 끝 시각이자 10월의 시작
        let boundary = RunSession(id: UUID(), hkWorkoutID: nil, date: date(2026, 10, 1, 0),
                                  distanceKm: 7, calories: 400, durationMinutes: 40, source: .manual)
        let b = builder(octoberRuns + [boundary])
        XCTAssertEqual(b.periodSummary(.month, offset: -1).totals.runs, 0, "9월에 잡히면 안 된다")
        XCTAssertEqual(b.periodSummary(.month).totals.runs, 4)
        XCTAssertEqual(b.periodSummary(.month).previousTotals.runs, 0)
    }

    func testPickedRunIndexTellsDuplicateRunsApart() {
        let first = run(2026, 10, 6, km: 8.0)
        var twin = first
        twin.id = UUID()
        let runs = [run(2026, 10, 8, km: 5.4), first, twin, run(2026, 10, 3, km: 3.4)]
        XCTAssertEqual(ShareView.pickedRunIndex(first, in: runs), 1)
        XCTAssertEqual(ShareView.pickedRunIndex(twin, in: runs), 2, "같은 시각·거리여도 id로 구분해야 이전 버튼이 넘어간다")
    }

    func testGoalNumberTextNeverTruncatesOrTraps() {
        XCTAssertEqual(goalNumberText(100), "100")
        XCTAssertEqual(goalNumberText(1.5), "1.5")
        XCTAssertEqual(goalNumberText(62.1371), "62.1")
        XCTAssertEqual(goalNumberText(49.99999999999999), "50")
        XCTAssertEqual(goalNumberText(.infinity), "0")
        XCTAssertFalse(goalNumberText(1e30).isEmpty)
    }

    func testStoredGoalOutOfRangeFallsBackToDefault() throws {
        let suite = "MotivationRunTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SharedDataManager(userDefaults: defaults)
        defaults.set(Double.infinity, forKey: "goalTarget")
        XCTAssertEqual(store.getGoalTarget(), 100)
        defaults.set(1e30, forKey: "goalTarget")
        XCTAssertEqual(store.getGoalTarget(), 100)
        defaults.set(120.0, forKey: "goalTarget")
        XCTAssertEqual(store.getGoalTarget(), 120)
    }

    func testMonthInProgressAndPreviousEmptyMonth() {
        let b = builder(octoberRuns)
        let oct = b.periodSummary(.month)
        XCTAssertTrue(oct.isInProgress)
        XCTAssertEqual(oct.days.count, 31)
        XCTAssertEqual(oct.totals.runs, 3)
        XCTAssertEqual(oct.totals.distanceKm, 16.8, accuracy: 0.001)
        XCTAssertEqual(oct.monthGoals.count, 1)
        XCTAssertTrue(oct.monthGoals[0].isCurrent)
        XCTAssertEqual(oct.days.filter(\.isFuture).count, 22) // 10/10 ~ 10/31

        let sep = b.periodSummary(.month, offset: -1)
        XCTAssertFalse(sep.isInProgress)
        XCTAssertEqual(sep.days.count, 30)
        XCTAssertEqual(sep.totals.runs, 0)
        XCTAssertEqual(sep.days.filter(\.isFuture).count, 0)
        XCTAssertEqual(sep.monthGoals[0].progress.percent, 0)
    }

    func testQuarterMonthGoalsMetAndFuture() {
        let sessions = [run(2026, 7, 10, km: 120), run(2026, 8, 10, km: 80),
                        run(2026, 9, 10, km: 118.4)] + octoberRuns
        let b = builder(sessions)

        let q3 = b.periodSummary(.quarter, offset: -1)
        XCTAssertFalse(q3.isInProgress)
        XCTAssertEqual(q3.interval.start, cal.startOfDay(for: date(2026, 7, 1)))
        XCTAssertEqual(q3.months.count, 3)
        XCTAssertEqual(q3.months.map(\.distanceKm), [120, 80, 118.4])
        XCTAssertEqual(q3.monthsMet, 2)
        XCTAssertEqual(q3.monthsCounted, 3)
        XCTAssertEqual(q3.monthGoals[2].progress.percent, 102)

        let q4 = b.periodSummary(.quarter)
        XCTAssertTrue(q4.isInProgress)
        XCTAssertEqual(q4.monthGoals.map(\.isFuture), [false, true, true])
        XCTAssertEqual(q4.monthGoals.map(\.isCurrent), [true, false, false])
        XCTAssertEqual(q4.monthsCounted, 1)
        XCTAssertEqual(q4.monthGoals[1].progress.current, 0)
    }

    func testYearHasEveryDayAndTwelveMonths() {
        let year = builder(octoberRuns).periodSummary(.year)
        XCTAssertEqual(year.days.count, 365)
        XCTAssertEqual(year.months.count, 12)
        XCTAssertEqual(year.monthGoals.filter(\.isFuture).count, 2) // 11월, 12월
        XCTAssertEqual(year.days.filter { $0.level > 0 }.count, 3)
    }

    func testMileGoalComparesInDisplayUnit() {
        // 목표는 사용자 단위(mi)로 저장됨: 16.8 km = 10.44 mi → 50 mi의 20%
        let week = builder(octoberRuns, unit: .mile, goal: 50).periodSummary(.week)
        XCTAssertEqual(week.monthGoals[0].progress.current, 16.8 * 0.621371, accuracy: 0.001)
        XCTAssertEqual(week.monthGoals[0].progress.percent, 20)
        XCTAssertEqual(ShareFormat.pace(minPerKm: 5.6, unit: .mile), "9'01\"")
        XCTAssertEqual(ShareFormat.distance(16.8, unit: .mile), "10.4")
    }

    func testPercentRoundsDownBelowGoal() {
        let p = ShareGoalProgress(type: .distance, target: 100, current: 99.9)
        XCTAssertEqual(p.percent, 99)
        XCTAssertFalse(p.isMet)
        XCTAssertEqual(ShareGoalProgress(type: .distance, target: 0, current: 5).fraction, 0)
    }

    func testIntensityLevels() {
        XCTAssertEqual(ShareSummaryBuilder.intensityLevel(km: 0, runs: 0, averageKm: 6.7), 0)
        XCTAssertEqual(ShareSummaryBuilder.intensityLevel(km: 3.4, runs: 1, averageKm: 6.7), 1)
        XCTAssertEqual(ShareSummaryBuilder.intensityLevel(km: 6.7, runs: 1, averageKm: 6.7), 2)
        XCTAssertEqual(ShareSummaryBuilder.intensityLevel(km: 9.0, runs: 1, averageKm: 6.7), 3)
    }

    // MARK: - 그리기 부품 (ShareOverlayKit)

    func testNiceTicksMatchDesign() {
        XCTAssertEqual(ShareReportChart.niceTicks(maxValue: 8.0), [0, 3, 6, 9])       // 주간
        XCTAssertEqual(ShareReportChart.niceTicks(maxValue: 10.2), [0, 4, 8, 12])     // 월간
        XCTAssertEqual(ShareReportChart.niceTicks(maxValue: 121.6), [0, 50, 100, 150]) // 연간
        XCTAssertEqual(ShareReportChart.niceTicks(maxValue: 0), [0, 1, 2, 3])
    }

    func testOutlineGlyphShapeHasPath() {
        let shape = OutlineGlyphShape(text: "13.4", fontName: PretendardWeight.extraBold.postScriptName,
                                      fontSize: 100, kern: -6)
        XCTAssertGreaterThan(shape.bounds.width, 50)
        XCTAssertFalse(shape.path(in: .zero).isEmpty)
    }

    @MainActor
    func testExportIsTransparent1080x1920PNG() throws {
        let card = ShareCard {
            VStack(alignment: .leading) {
                ShareHero(value: "13.4", unit: "km", size: 59)
                ShareGoalBar(fraction: 0.146)
            }
        }
        for ink in ShareInk.allCases {
            let data = try XCTUnwrap(ShareExporter.pngData(card, ink: ink))
            let image = try XCTUnwrap(UIImage(data: data)?.cgImage)
            XCTAssertEqual(image.width, 1080)
            XCTAssertEqual(image.height, 1920)

            let (corner, maxAlpha) = alphaStats(image)
            XCTAssertEqual(corner, 0, "배경은 투명해야 함 (\(ink))")
            XCTAssertGreaterThan(maxAlpha, 200, "글자·막대가 그려져야 함 (\(ink))")
        }
    }

    // MARK: - 레이아웃 전체 렌더링 (3단계)

    /// 1–9월 디자인 샘플(월 총량·횟수) + 10월 3회
    private var yearRuns: [RunSession] {
        let months: [(days: Int, km: Double, runs: Int)] = [
            (31, 62.4, 9), (28, 70.8, 10), (31, 84.2, 12), (30, 117.3, 14), (31, 78.2, 11),
            (30, 121.6, 14), (31, 101.0, 14), (31, 88.4, 12), (30, 118.4, 15)]
        var out: [RunSession] = []
        for (i, m) in months.enumerated() {
            for k in 0..<m.runs {
                let day = min(m.days, (k * m.days) / m.runs + 1)
                let wobble = Double((k * 7 + i * 3) % 5) - 2   // 하루 거리 변화 (합계는 대략 유지)
                out.append(run(2026, i + 1, day, km: max(2, m.km / Double(m.runs) + wobble * 0.6), pace: 5.9))
            }
        }
        return out + octoberRuns
    }

    @MainActor
    func testEveryLayoutRendersInBothInks() throws {
        let b = builder(yearRuns)
        let ctx = ShareLayoutContext(unit: .km, goalType: .distance, calendar: cal)
        var cases: [(name: String, kind: SharePeriodKind, data: ShareLayoutData)] = []
        cases.append(("1-run", .run, .run(b.runSummary(for: octoberRuns[1]))))
        cases.append(("2-week", .week, .period(b.periodSummary(.week))))
        cases.append(("3-month", .month, .period(b.periodSummary(.month))))
        cases.append(("3-month-sep", .month, .period(b.periodSummary(.month, offset: -1))))
        cases.append(("4-quarter-q3", .quarter, .period(b.periodSummary(.quarter, offset: -1))))
        cases.append(("4-quarter-q4", .quarter, .period(b.periodSummary(.quarter))))
        cases.append(("5-year", .year, .period(b.periodSummary(.year))))

        let mixed = ShareSummaryBuilder(sessions: yearRuns, goalType: .distance, goalTarget: { _ in 115 },
            distanceUnit: .km, now: date(2026, 10, 9, 12), calendar: cal, monthlyGoal: { day in
                switch self.cal.component(.month, from: day) {
                case ...7: return (.distance, 100)
                case 8: return (.calories, 5000)
                default: return (.duration, 10)
                }
            })
        cases.append(("4-quarter-mixed-goals", .quarter, .period(mixed.periodSummary(.quarter, offset: -1))))
        cases.append(("5-year-mixed-goals", .year, .period(mixed.periodSummary(.year))))

        // CI가 TEST_RUNNER_SHARE_RENDER_DIR를 주면 미리보기 PNG를 저장 (체크무늬 배경 위)
        let outDir = ProcessInfo.processInfo.environment["SHARE_RENDER_DIR"]
        if let outDir { try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true) }

        var rendered = 0
        for c in cases {
            for v in ShareLayoutCatalog.layouts(for: c.kind) {
                for ink in ShareInk.allCases {
                    let layout = ShareLayoutView(layout: v, data: c.data, context: ctx)
                    let image = try XCTUnwrap(ShareExporter.image(layout, ink: ink)?.cgImage, "\(c.name) \(v.id) \(ink)")
                    XCTAssertEqual(image.width, 1080)
                    XCTAssertEqual(image.height, 1920)
                    let (corner, maxAlpha) = alphaStats(image, step: 11)
                    XCTAssertEqual(corner, 0, "\(c.name) \(v.id) \(ink): 배경 투명")
                    XCTAssertGreaterThan(maxAlpha, 200, "\(c.name) \(v.id) \(ink): 내용이 그려져야 함")
                    rendered += 1

                    if let outDir {
                        let preview = ZStack {
                            ShareCheckerboard(ink: ink)
                            layout.environment(\.shareInk, ink)
                        }
                        .frame(width: ShareCanvas.size.width, height: ShareCanvas.size.height)
                        let renderer = ImageRenderer(content: preview)
                        renderer.scale = 2
                        if let png = renderer.uiImage?.pngData() {
                            let name = "\(c.name)-\(v.id)-\(ink.rawValue).png"
                            try png.write(to: URL(fileURLWithPath: outDir).appendingPathComponent(name))
                        }
                    }
                }
            }
        }
        XCTAssertEqual(rendered, cases.reduce(0) { $0 + ShareLayoutCatalog.layouts(for: $1.kind).count } * 2)
    }

    @MainActor
    func testLayoutsRenderWithNoRuns() throws {
        let b = builder([])
        let ctx = ShareLayoutContext(unit: .mile, goalType: .calories, calendar: cal)
        let empty = RunSession(id: UUID(), hkWorkoutID: nil, date: date(2026, 10, 9), distanceKm: 0,
                               calories: 0, durationMinutes: 0)
        for kind in SharePeriodKind.allCases {
            let data: ShareLayoutData = kind == .run ? .run(b.runSummary(for: empty)) : .period(b.periodSummary(kind))
            for v in ShareLayoutCatalog.layouts(for: kind) {
                XCTAssertNotNil(ShareExporter.image(ShareLayoutView(layout: v, data: data, context: ctx), ink: .black),
                                "\(kind) \(v.id)")
            }
        }
    }

    /// (왼쪽 위 픽셀 alpha, 전체 최대 alpha)
    private func alphaStats(_ cg: CGImage, step: Int = 1) -> (UInt8, UInt8) {
        let w = cg.width, h = cg.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        pixels.withUnsafeMutableBytes { buf in
            let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var maxAlpha: UInt8 = 0
        var i = 3
        while i < pixels.count { if pixels[i] > maxAlpha { maxAlpha = pixels[i] }; i += 4 * step }
        // CGContext는 아래 왼쪽이 원점이지만 버퍼 첫 줄은 이미지 위쪽 줄
        return (pixels[3], maxAlpha)
    }

    func testShareStringsFormatInEveryLanguage() {
        for lang in AppLanguage.allCases {
            XCTAssertTrue(String(format: L(.shareWeeksAgoFmt, lang), 3).contains("3"), "\(lang)")
            XCTAssertTrue(String(format: L(.shareMonthsAgoFmt, lang), 4).contains("4"), "\(lang)")
            XCTAssertTrue(String(format: L(.shareYearsAgoFmt, lang), 2).contains("2"), "\(lang)")
            let pos = String(format: L(.sharePositionFmt, lang), 2, 6)
            XCTAssertTrue(pos.contains("2") && pos.contains("6"), "\(lang): \(pos)")
            XCTAssertTrue(String(format: L(.shareLayoutA11yFmt, lang), "B · Split").contains("B · Split"), "\(lang)")
            XCTAssertNotEqual(L(.shareSaveImage, lang), "shareSaveImage", "\(lang)")
        }
        XCTAssertEqual(L(.shareSaveImage, .korean), "이미지 저장")
        for kind in SharePeriodKind.allCases {
            let list = ShareLayoutCatalog.layouts(for: kind)
            XCTAssertEqual(Set(list).count, list.count, "\(kind): 중복 없음")
            XCTAssertFalse(ShareLayoutCatalog.isPro(list[0], in: kind))
            XCTAssertFalse(ShareLayoutCatalog.isPro(list[1], in: kind))
            XCTAssertTrue(ShareLayoutCatalog.isPro(list[2], in: kind))
            if case .quiet = list[0] {} else { XCTFail("\(kind): Quiet 카드가 먼저") }
            for layout in list { XCTAssertFalse(ShareLayoutCatalog.facts(layout, in: kind).isEmpty, "\(kind) \(layout.id)") }
        }
        XCTAssertEqual(ShareLayoutCatalog.layouts(for: .run).count, 11)
        XCTAssertEqual(ShareLayoutCatalog.layouts(for: .week).count, 7)
        XCTAssertEqual(ShareLayoutCatalog.layouts(for: .month).count, 16)
        XCTAssertEqual(ShareLayoutCatalog.layouts(for: .quarter).count, 13)
        XCTAssertEqual(ShareLayoutCatalog.layouts(for: .year).count, 15)
        XCTAssertNotEqual(L(.shareChoosePhoto, .korean), "shareChoosePhoto")
    }

    // MARK: - 월별 목표 기록

    func testPastMonthsUseTheirOwnGoal() {
        // 1–6월 100 km, 7월부터 150 km (거리는 km 기준 저장)
        let history = [GoalHistoryEntry(month: "2026-01", type: .distance, value: 100),
                       GoalHistoryEntry(month: "2026-07", type: .distance, value: 150)]
        func goal(_ m: Int, unit: DistanceUnit = .km, type: GoalType = .distance, current: Double = 150) -> Double {
            SharedDataManager.goalTarget(for: date(2026, m, 1, 0), history: history, currentType: type,
                                         currentTarget: current, unit: unit, calendar: cal)
        }
        XCTAssertEqual(goal(3), 100)
        XCTAssertEqual(goal(6), 100)
        XCTAssertEqual(goal(7), 150)
        XCTAssertEqual(goal(10), 150)
        // 기록보다 앞선 달은 현재 목표
        XCTAssertEqual(SharedDataManager.goalTarget(for: date(2025, 12, 1, 0), history: history, currentType: .distance,
                                                    currentTarget: 150, unit: .km, calendar: cal), 150)
        // 마일로 바꿔도 같은 거리 목표 (100 km = 62.1 mi)
        XCTAssertEqual(goal(3, unit: .mile, current: 93.2), 62.1371, accuracy: 0.001)
        // 목표 종류가 다르면 현재 목표를 쓴다
        XCTAssertEqual(goal(3, type: .calories, current: 20000), 20000)
    }

    func testGoalHistoryKeysAndNormalization() {
        XCTAssertEqual(SharedDataManager.monthKey(date(2026, 3, 9), calendar: cal), "2026-03")
        XCTAssertEqual(SharedDataManager.normalizedGoal(62.1371, type: .distance, unit: .mile), 100, accuracy: 0.001)
        XCTAssertEqual(SharedDataManager.normalizedGoal(500, type: .calories, unit: .mile), 500)
        XCTAssertTrue(SharedDataManager.resettableKeys.contains("goalHistory"))
        XCTAssertFalse(SharedDataManager.resettableKeys.contains("isPro"))
    }

    func testYearCardCountsPastMonthsAgainstTheirGoal() {
        // 1–6월 각 110 km: 100 km 목표였던 달은 달성, 150 km로 바꾼 뒤에는 미달
        var runs: [RunSession] = []
        for m in 1...9 { runs.append(run(2026, m, 15, km: 110)) }
        let history = [GoalHistoryEntry(month: "2026-01", type: .distance, value: 100),
                       GoalHistoryEntry(month: "2026-07", type: .distance, value: 150)]
        let b = ShareSummaryBuilder(sessions: runs, goalType: .distance,
                                    goalTarget: { SharedDataManager.goalTarget(for: $0, history: history, currentType: .distance,
                                                                               currentTarget: 150, unit: .km, calendar: self.cal) },
                                    distanceUnit: .km, now: date(2026, 10, 9, 12), calendar: cal)
        let year = b.periodSummary(.year)
        XCTAssertEqual(year.monthGoals.prefix(6).filter { $0.progress.isMet }.count, 6)
        XCTAssertEqual(year.monthGoals[6...8].filter { $0.progress.isMet }.count, 0)
        XCTAssertEqual(year.settledMetText, "6 of 9 met")
    }

    func testPhotoFileName() {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        let d = c.date(from: DateComponents(year: 2026, month: 10, day: 9, hour: 7, minute: 12))!
        XCTAssertEqual(SharePhotoSaver.fileName(date: d), "MyMileage-20261009-0712.png")
    }

    func testShortDurationFormat() {
        XCTAssertEqual(ShareFormat.shortDuration(minutes: 75.04), "1h15m")
        XCTAssertEqual(ShareFormat.shortDuration(minutes: 44.8), "45m")
        XCTAssertEqual(ShareFormat.shortDuration(minutes: 84 * 60 + 29), "84h29m")
    }

    func testLegacyDashboardHistoryMigratesWithoutLosingUnitsOrKinds() throws {
        let legacy = GoalHistory(baseline: MonthGoal(type: .distance, target: 62.1371, unit: .mile),
            months: ["2026-03": MonthGoal(type: .calories, target: 5000, unit: .km)])
        let history = SharedDataManager.migratedGoalHistory(try JSONEncoder().encode(legacy),
            fallback: GoalHistoryEntry(month: "", type: .duration, value: 8))
        let baseline = SharedDataManager.resolvedGoal(for: date(2025, 1, 1), history: history,
            currentType: .duration, currentTarget: 8, unit: .km, calendar: cal)
        XCTAssertEqual(baseline.type, .distance)
        XCTAssertEqual(baseline.target, 100, accuracy: 0.001)
        let later = SharedDataManager.resolvedGoal(for: date(2026, 4, 1), history: history,
            currentType: .duration, currentTarget: 8, unit: .mile, calendar: cal)
        XCTAssertEqual(later.type, .calories)
        XCTAssertEqual(later.target, 5000)
    }

    func testShareArrayMigrationIsIdempotentAndFixesBaseline() throws {
        let old = [GoalHistoryEntry(month: "2026-03", type: .distance, value: 100)]
        let first = SharedDataManager.migratedGoalHistory(try JSONEncoder().encode(old),
            fallback: GoalHistoryEntry(month: "", type: .distance, value: 150))
        let second = SharedDataManager.migratedGoalHistory(try JSONEncoder().encode(first),
            fallback: GoalHistoryEntry(month: "", type: .calories, value: 9999))
        XCTAssertEqual(first, second)
        XCTAssertEqual(second.first?.value, 150)
        XCTAssertEqual(second.last, old.first)
    }

    func testChangingCurrentGoalPreservesPastBaselineAndPhysicalDistance() throws {
        let suite = "MotivationRunTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SharedDataManager(userDefaults: defaults)
        store.saveGoal(type: .distance, target: 100, unit: .km)
        store.saveGoal(type: .distance, target: 62.1371, unit: .mile)
        let current = try XCTUnwrap(store.getGoalHistory().last)
        XCTAssertEqual(current.value, 100, accuracy: 0.001)
        store.saveGoal(type: .calories, target: 5000)
        let history = store.getGoalHistory()
        XCTAssertEqual(history.filter { $0.month == SharedDataManager.monthKey(Date()) }.count, 1)
        let past = SharedDataManager.resolvedGoal(for: date(2020, 1, 1), history: history,
            currentType: .calories, currentTarget: 5000, unit: .km, calendar: cal)
        XCTAssertEqual(past.type, .distance)
        XCTAssertEqual(past.target, 100)
    }

    // MARK: - Release review fixes

    func testWidgetDoesNotShowLastMonthTotalAfterMonthRollover() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let dec = MonthlyStats(year: 2026, month: 12, totalDistanceKm: 120, totalCalories: 9000,
                               totalDurationMinutes: 700, goalType: .distance, goalTarget: 100,
                               lastSyncTime: Date(), activitiesCount: 12, sessions: [],
                               totalSteps: nil, avgHeartRateBpm: nil)
        let jan1 = cal.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 9))!
        let stale = QuietWidgetData(stats: dec, date: jan1, distanceUnit: .km,
                                    runFrequency: .everyOther, calendar: cal)
        XCTAssertEqual(stale.current, 0, "지난달 합계를 새 달에 보여 주면 안 된다")
        XCTAssertEqual(stale.goal, 100, "목표는 그대로 이어진다")
        XCTAssertEqual(stale.progress, 0)

        let dec20 = cal.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9))!
        let live = QuietWidgetData(stats: dec, date: dec20, distanceUnit: .km,
                                   runFrequency: .everyOther, calendar: cal)
        XCTAssertEqual(live.current, 120)
    }

    func testWidgetTextIsAlwaysEnglish() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let dec = MonthlyStats(year: 2026, month: 12, totalDistanceKm: 40, totalCalories: 3000,
                               totalDurationMinutes: 240, goalType: .duration, goalTarget: 10,
                               lastSyncTime: Date(), activitiesCount: 5, sessions: [],
                               totalSteps: nil, avgHeartRateBpm: nil)
        let dec20 = cal.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9))!
        let d = QuietWidgetData(stats: dec, date: dec20, distanceUnit: .km,
                                runFrequency: .everyOther, calendar: cal)
        XCTAssertEqual(d.language, .english, "앱 언어와 상관없이 위젯은 영어")
        XCTAssertEqual(d.monthName, "December")
        XCTAssertEqual(d.weekdaySymbols.count, 7)
        XCTAssertTrue(d.toGoText.hasSuffix("to go"), d.toGoText)
        XCTAssertTrue(d.daysLeftText.contains("days left"), d.daysLeftText)
        for text in [d.toGoText, d.ofGoalText, d.daysLeftText, d.runDaysText, d.unit, d.monthName] {
            XCTAssertNil(text.range(of: "\\p{Hangul}", options: .regularExpression), text)
        }
    }

    func testManualRunInputRejectsNonFiniteAndOutOfRangeValues() {
        XCTAssertNil(ManualRunEditor.number("nan"))
        XCTAssertNil(ManualRunEditor.number("inf"))
        XCTAssertNil(ManualRunEditor.number("1e400"))
        XCTAssertNil(ManualRunEditor.number("-3"))
        XCTAssertNil(ManualRunEditor.number("abc"))
        XCTAssertEqual(ManualRunEditor.number(" 10,5 "), 10.5)
        // 아주 큰 수도 Int 변환에서 죽지 않고 잘린다
        XCTAssertEqual(ManualRunEditor.whole("999999999999999999999999999"), 100_000)
        XCTAssertEqual(ManualRunEditor.whole("nan"), 0)
        XCTAssertEqual(ManualRunEditor.whole("45"), 45)

        XCTAssertTrue(ManualRunEditor.isValid(distance: 10.5, durationSec: 3330))
        XCTAssertFalse(ManualRunEditor.isValid(distance: 0, durationSec: 600))
        XCTAssertFalse(ManualRunEditor.isValid(distance: 0.000_000_001, durationSec: 600))
        XCTAssertFalse(ManualRunEditor.isValid(distance: 5000, durationSec: 600))
        XCTAssertFalse(ManualRunEditor.isValid(distance: 5, durationSec: 0))
        XCTAssertFalse(ManualRunEditor.isValid(distance: 5, durationSec: 101 * 3600))
    }

    func testResetClearsSmallWidgetDesign() throws {
        let suite = "MotivationRunTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SharedDataManager(userDefaults: defaults)
        store.saveSmallWidgetDesign(.ring)
        store.saveIsPro(true)
        store.resetAll()
        XCTAssertEqual(store.getSmallWidgetDesign(), .total)
        XCTAssertTrue(store.getIsPro(), "초기화가 구매 상태를 지우면 안 된다")
    }

    // MARK: - Widget appearance

    func testWidgetAppearanceResolvesBackgroundAndPhotoInk() throws {
        XCTAssertEqual(WidgetAppearance.auto.background(.black), .black)
        XCTAssertEqual(WidgetAppearance.light.background(.black), .white)
        XCTAssertEqual(WidgetAppearance.dark.background(.white), .black)
        XCTAssertTrue(WidgetAppearance.auto.photoIsDark(true))
        XCTAssertTrue(WidgetAppearance.dark.photoIsDark(false))
        XCTAssertFalse(WidgetAppearance.light.photoIsDark(true))

        let suite = "MotivationRunTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SharedDataManager(userDefaults: defaults)
        XCTAssertEqual(store.getWidgetAppearance(), .auto)
        store.saveWidgetAppearance(.dark)
        XCTAssertEqual(store.getWidgetAppearance(), .dark)
        store.resetAll()
        XCTAssertEqual(store.getWidgetAppearance(), .auto)
    }

    // MARK: - Manual runs

    func testOldRunSessionDataDecodesAsHealthKit() throws {
        let json = #"[{"id":"\#(UUID().uuidString)","date":0,"distanceKm":5,"calories":300,"durationMinutes":30}]"#
        let runs = try JSONDecoder().decode([RunSession].self, from: Data(json.utf8))
        XCTAssertFalse(runs[0].isManual)
        XCTAssertNil(runs[0].journalID)
    }

    func testManualRunsAreStoredEditedAndDeleted() throws {
        let suite = "MotivationRunTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SharedDataManager(userDefaults: defaults)
        let now = date(2026, 12, 8)
        var run = RunSession(id: UUID(), hkWorkoutID: UUID(), date: date(2026, 12, 3),
                             distanceKm: 5, calories: 0, durationMinutes: 30)
        store.saveManualRun(run, now: now)
        XCTAssertEqual(store.getManualRuns().count, 1)
        XCTAssertTrue(store.getManualRuns()[0].isManual)
        XCTAssertNil(store.getManualRuns()[0].hkWorkoutID)
        XCTAssertEqual(store.getManualRuns()[0].journalID, run.id)

        run.distanceKm = 8
        store.saveManualRun(run, now: now)
        XCTAssertEqual(store.getManualRuns().map(\.distanceKm), [8])

        store.deleteManualRun(id: run.id, now: now)
        XCTAssertTrue(store.getManualRuns().isEmpty)
    }

    func testMergedSessionsAreNewestFirstAndIncludeManual() {
        let hk = [run(2026, 12, 1, km: 3), run(2026, 12, 5, km: 4)]
        var manual = run(2026, 12, 3, km: 10); manual.source = .manual
        let all = SharedDataManager.merged(healthKit: hk, manual: [manual])
        XCTAssertEqual(all.map(\.distanceKm), [4, 10, 3])
    }

    func testMonthlyStatsIncludeManualRunsOnceAndOnlyThisMonth() {
        let now = date(2026, 12, 8)
        let hk = run(2026, 12, 2, km: 5)
        let stats = MonthlyStats(year: 2026, month: 12, totalDistanceKm: 5, totalCalories: 300,
                                 totalDurationMinutes: 30, goalType: .distance, goalTarget: 100,
                                 lastSyncTime: now, activitiesCount: 1, sessions: [hk],
                                 totalSteps: nil, avgHeartRateBpm: nil)
        var thisMonth = run(2026, 12, 6, km: 7); thisMonth.source = .manual
        var lastMonth = run(2026, 11, 20, km: 9); lastMonth.source = .manual
        let once = SharedDataManager.applyingManualRuns([thisMonth, lastMonth], to: stats, now: now,
            goalType: .distance, goalTarget: 100, calendar: cal)
        XCTAssertEqual(once.totalDistanceKm, 12, accuracy: 0.001)
        XCTAssertEqual(once.activitiesCount, 2)
        // 다시 적용해도 두 번 더해지지 않는다
        let twice = SharedDataManager.applyingManualRuns([thisMonth, lastMonth], to: once, now: now,
            goalType: .distance, goalTarget: 100, calendar: cal)
        XCTAssertEqual(twice.totalDistanceKm, 12, accuracy: 0.001)
        // 삭제하면 건강 기록만 남는다
        let removed = SharedDataManager.applyingManualRuns([], to: twice, now: now,
            goalType: .distance, goalTarget: 100, calendar: cal)
        XCTAssertEqual(removed.totalDistanceKm, 5, accuracy: 0.001)
        XCTAssertEqual(removed.activitiesCount, 1)
        // 지난 달 합계였다면 이번 달 수기 기록만으로 새로 만든다
        let rolled = SharedDataManager.applyingManualRuns([thisMonth], to: stats, now: date(2027, 1, 2),
            goalType: .distance, goalTarget: 100, calendar: cal)
        XCTAssertEqual(rolled.month, 1)
        XCTAssertEqual(rolled.totalDistanceKm, 0)
    }

    func testEditingPastMonthGoalOnlyChangesThatMonth() throws {
        let suite = "MotivationRunTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SharedDataManager(userDefaults: defaults)
        // 기록 기능 이전: 기준값 100 km만 있고, 이번 달(12월)에 100 km가 기록된 상태
        store.saveGoal(type: .distance, target: 100, unit: .km)
        let now = date(2026, 12, 8)
        store.recordGoal(type: .distance, target: 100, unit: .km, month: now)
        store.setPastGoal(forMonth: date(2026, 11, 1), type: .distance, target: 120, unit: .km,
                          now: now, calendar: cal)
        let h = store.getGoalHistory()
        func goal(_ y: Int, _ m: Int) -> Double {
            SharedDataManager.resolvedGoal(for: date(y, m, 1), history: h, currentType: .distance,
                currentTarget: 100, unit: .km, calendar: cal).target
        }
        XCTAssertEqual(goal(2026, 11), 120)
        XCTAssertEqual(goal(2026, 10), 100)
        XCTAssertEqual(goal(2026, 12), 100)
        XCTAssertEqual(store.getGoalTarget(), 100)

        // 중간 달을 고쳐도 그 다음 달은 원래 보이던 값을 유지한다
        store.setPastGoal(forMonth: date(2026, 8, 1), type: .distance, target: 50, unit: .km,
                          now: now, calendar: cal)
        let h2 = store.getGoalHistory()
        XCTAssertEqual(SharedDataManager.resolvedGoal(for: date(2026, 9, 1), history: h2,
            currentType: .distance, currentTarget: 100, unit: .km, calendar: cal).target, 100)

        // 이번 달은 이 경로로 바뀌지 않는다
        store.setPastGoal(forMonth: now, type: .distance, target: 5, unit: .km, now: now, calendar: cal)
        XCTAssertFalse(store.getGoalHistory().contains { $0.value == 5 })
    }

    func testExistingGoalBecomesBaselineBeforeFirstChange() throws {
        let suite = "MotivationRunTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(GoalType.duration.rawValue, forKey: "goalType")
        defaults.set(12.0, forKey: "goalTarget")
        let store = SharedDataManager(userDefaults: defaults)
        store.saveGoal(type: .calories, target: 5000)
        XCTAssertEqual(store.getGoalHistory().first?.type, .duration)
        XCTAssertEqual(store.getGoalHistory().first?.value, 12)
    }

    func testHistoricalGoalKindsApplyToRunAndYearShares() {
        let history = [GoalHistoryEntry(month: "0000-00", type: .distance, value: 10),
                       GoalHistoryEntry(month: "2026-07", type: .calories, value: 500)]
        let runs = [run(2026, 3, 10, km: 12), run(2026, 8, 10, km: 1)]
        let builder = ShareSummaryBuilder(sessions: runs, goalType: .duration, goalTarget: { _ in 99 },
            distanceUnit: .km, now: date(2026, 10, 1), calendar: cal, monthlyGoal: {
                SharedDataManager.resolvedGoal(for: $0, history: history, currentType: .duration,
                    currentTarget: 99, unit: .km, calendar: self.cal)
            })
        XCTAssertEqual(builder.runSummary(for: runs[0]).monthGoal.type, .distance)
        XCTAssertEqual(builder.runSummary(for: runs[0]).monthGoal.target, 10)
        XCTAssertTrue(builder.runSummary(for: runs[0]).monthGoal.isMet)
        let year = builder.periodSummary(.year)
        XCTAssertEqual(year.monthGoals[7].progress.type, .calories)
        XCTAssertEqual(year.monthGoals[7].progress.target, 500)
    }

    func testRunHeartRateBackwardCompatibilityAndRoundTrip() throws {
        let json = """
        {"id":"E621E1F8-C36C-495A-93FC-0C247A3E6E5F","date":0,"distanceKm":3.5,"calories":200,"durationMinutes":30}
        """
        var session = try JSONDecoder().decode(RunSession.self, from: Data(json.utf8))
        XCTAssertNil(session.avgHeartRateBpm)
        session.avgHeartRateBpm = 151
        let decoded = try JSONDecoder().decode(RunSession.self, from: JSONEncoder().encode(session))
        XCTAssertEqual(decoded.avgHeartRateBpm, 151)
    }

    func testExactGoalPercentDoesNotDropWhenDistanceUnitChanges() {
        let totals = ShareTotals([run(2026, 10, 9, km: 8.1)])
        for unit in [DistanceUnit.km, .mile] {
            let goal = ShareGoalProgress.make(type: .distance, target: 30 * unit.conversionFromKm,
                totals: totals, unit: unit)
            XCTAssertEqual(goal.percent, 27)
        }
        XCTAssertEqual(ShareGoalProgress(type: .distance, target: 100, current: 99.99999).percent, 99)
    }


    func testQuietPaletteMaintainsReadableContrastInBothAppearances() {
        func luminance(_ color: Color) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
            UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &alpha)
            func linear(_ v: CGFloat) -> Double {
                let c = Double(v)
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }
        func contrast(_ a: Color, _ b: Color) -> Double {
            let first = luminance(a), second = luminance(b)
            return (max(first, second) + 0.05) / (min(first, second) + 0.05)
        }
        for background in ThemeBackground.allCases {
            for accent in ThemeAccent.allCases {
                let t = ThemeTokens(background: background, accent: accent)
                XCTAssertGreaterThanOrEqual(contrast(t.mainText, t.surface), 4.5)
                XCTAssertGreaterThanOrEqual(contrast(t.subText, t.surface), 4.5)
                XCTAssertGreaterThanOrEqual(contrast(t.accentColor, t.appBg), 4.5,
                    "\(background) \(accent): selected text must stay readable")
                XCTAssertGreaterThanOrEqual(contrast(t.accentForeground, t.accentColor), 4.5,
                    "\(background) \(accent): calendar selection must stay readable")
            }
        }
    }

    func testApprovedQuietFontsAreBundledAndResolveWithoutSubstitution() throws {
        for name in ["DMSans-9ptRegular", "BarlowCondensed-SemiBold", "BarlowCondensed-Bold",
                     "IBMPlexMono-Regular", "IBMPlexMono-Medium"] {
            let font = try XCTUnwrap(UIFont(name: name, size: 20), "Missing approved font: \(name)")
            XCTAssertEqual(font.fontName, name)
        }
        let dm = AppFont.uiFont(.semiBold, size: 29)
        XCTAssertTrue(dm.familyName.hasPrefix("DM Sans"))
        let variation = try XCTUnwrap(dm.fontDescriptor.fontAttributes[
            UIFontDescriptor.AttributeName(rawValue: "NSCTFontVariationAttribute")] as? [NSNumber: NSNumber])
        XCTAssertEqual(variation[NSNumber(value: 0x77676874)]?.doubleValue, 600)
        XCTAssertEqual(variation[NSNumber(value: 0x6F70737A)]?.doubleValue, 29)
    }

}
