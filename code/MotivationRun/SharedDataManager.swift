//
//  SharedDataManager.swift
//  MotivationRun
//
//  ⚠️ 메인 앱 타겟 + 위젯 타겟 양쪽 Target Membership 체크 필수
//

import Foundation
import UIKit
import WidgetKit

class SharedDataManager {
    static let shared = SharedDataManager()
    private init() {}  // [FIX LOW-003] singleton 보호

    /// Isolated storage for migration and persistence tests.
    init(userDefaults: UserDefaults) { self.userDefaults = userDefaults }

    private let appGroupID = "group.com.jangkyuju.motivationrun"

    // [FIX HIGH-001] 매 접근마다 재생성 → lazy 한 번만 생성
    private lazy var userDefaults: UserDefaults? = {
        let defaults = UserDefaults(suiteName: appGroupID)
        if defaults == nil {
            print("❌ [SharedDataManager] 앱 그룹 설정 없음: \(appGroupID)")
        }
        return defaults
    }()

    // MARK: - MonthlyStats

    func saveMonthlyStats(_ stats: MonthlyStats) {
        guard let data = try? JSONEncoder().encode(stats) else { return }
        userDefaults?.set(data, forKey: "monthlyStats")
        // [FIX MEDIUM-001] synchronize() 제거 — iOS 12+ 자동 처리
        print("💾 [SharedDataManager] 저장 완료: \(stats.currentValue)\(stats.goalType.unit)")
    }

    func getMonthlyStats() -> MonthlyStats? {
        guard let data = userDefaults?.data(forKey: "monthlyStats") else { return nil }
        return try? JSONDecoder().decode(MonthlyStats.self, from: data)
    }

    // MARK: - Goal (GoalType + Target)

    /// - Parameter unit: 거리 목표의 단위. nil이면 저장된 단위 (단위 변경 중에는 새 단위를 넘길 것)
    func saveGoal(type: GoalType, target: Double, unit: DistanceUnit? = nil) {
        // Capture the previous goal before overwriting it; first onboarding uses its chosen goal.
        if userDefaults?.object(forKey: "goalTarget") == nil,
           userDefaults?.data(forKey: goalHistoryKey) == nil {
            saveGoalHistory([GoalHistoryEntry(month: Self.goalBaselineMonth, type: type,
                value: Self.normalizedGoal(target, type: type, unit: unit ?? getDistanceUnit()))])
        } else {
            _ = getGoalHistory()
        }
        userDefaults?.set(type.rawValue, forKey: "goalType")
        userDefaults?.set(target, forKey: "goalTarget")
        // [FIX MEDIUM-001] synchronize() 제거
        recordGoal(type: type, target: target, unit: unit ?? getDistanceUnit())
    }

    // MARK: - Goal history (월별 목표 기록 — 공유 카드의 지난달 달성 판정용)

    private let goalHistoryKey = "goalHistory"

    static let goalBaselineMonth = "0000-00"

    /// Accept both existing share arrays and the uncommitted dashboard object format.
    static func migratedGoalHistory(_ data: Data?, fallback: GoalHistoryEntry) -> [GoalHistoryEntry] {
        var entries: [GoalHistoryEntry]
        if let data, let array = try? JSONDecoder().decode([GoalHistoryEntry].self, from: data) {
            entries = array
        } else if let data, let legacy = try? JSONDecoder().decode(GoalHistory.self, from: data) {
            entries = legacy.months.map { key, goal in
                GoalHistoryEntry(month: key, type: goal.type,
                    value: normalizedGoal(goal.target, type: goal.type, unit: goal.unit))
            }
            entries.append(GoalHistoryEntry(month: goalBaselineMonth, type: legacy.baseline.type,
                value: normalizedGoal(legacy.baseline.target, type: legacy.baseline.type, unit: legacy.baseline.unit)))
        } else {
            entries = []
        }
        if !entries.contains(where: { $0.month == goalBaselineMonth }) {
            entries.append(GoalHistoryEntry(month: goalBaselineMonth, type: fallback.type, value: fallback.value))
        }
        return entries.sorted { $0.month < $1.month }
    }

    private func saveGoalHistory(_ entries: [GoalHistoryEntry]) {
        if let data = try? JSONEncoder().encode(entries) { userDefaults?.set(data, forKey: goalHistoryKey) }
    }

    func getGoalHistory() -> [GoalHistoryEntry] {
        let entries = Self.migratedGoalHistory(userDefaults?.data(forKey: goalHistoryKey),
            fallback: GoalHistoryEntry(month: Self.goalBaselineMonth, type: getGoalType(),
                value: Self.normalizedGoal(getGoalTarget(), type: getGoalType(), unit: getDistanceUnit())))
        saveGoalHistory(entries)
        return entries
    }

    /// Historical goal kind and target travel together, including changes of goal metric.
    static func resolvedGoal(for date: Date, history: [GoalHistoryEntry],
                             currentType: GoalType, currentTarget: Double, unit: DistanceUnit,
                             calendar: Calendar = .current) -> (type: GoalType, target: Double) {
        let key = monthKey(date, calendar: calendar)
        guard let match = history.filter({ $0.month <= key }).max(by: { $0.month < $1.month }) else {
            return (currentType, currentTarget)
        }
        return (match.type, match.type == .distance ? match.value * unit.conversionFromKm : match.value)
    }

    func goal(forYear year: Int, month: Int, displayUnit: DistanceUnit, now: Date = Date()) -> (type: GoalType, target: Double) {
        let date = Calendar.current.date(from: DateComponents(year: year, month: month, day: 1))!
        if Self.monthKey(date) >= Self.monthKey(now) { return (getGoalType(), getGoalTarget()) }
        return Self.resolvedGoal(for: date, history: getGoalHistory(), currentType: getGoalType(),
                                currentTarget: getGoalTarget(), unit: displayUnit)
    }

    /// 그 달의 목표를 기록한다. 같은 달에 다시 바꾸면 마지막 값으로 덮어쓴다 (대시보드와 같은 기준).
    func recordGoal(type: GoalType, target: Double, unit: DistanceUnit, month: Date = Date()) {
        guard target > 0 else { return }
        let key = Self.monthKey(month)
        var list = getGoalHistory().filter { $0.month != key }
        list.append(GoalHistoryEntry(month: key, type: type,
                                     value: Self.normalizedGoal(target, type: type, unit: unit)))
        list.sort { $0.month < $1.month }
        if let data = try? JSONEncoder().encode(list) {
            userDefaults?.set(data, forKey: goalHistoryKey)
        }
    }

    /// 지난 달의 목표를 사후에 고친다 (기록 기능 이전 달 등). 이번 달·미래는 saveGoal을 쓴다.
    /// 그 다음 달에 기록이 없으면 지금까지 보이던 값을 먼저 고정해, 고친 값이 뒤로 번지지 않게 한다.
    func setPastGoal(forMonth month: Date, type: GoalType, target: Double, unit: DistanceUnit,
                     now: Date = Date(), calendar: Calendar = .current) {
        let key = Self.monthKey(month, calendar: calendar)
        let currentKey = Self.monthKey(now, calendar: calendar)
        guard target > 0, key < currentKey else { return }
        var list = getGoalHistory()
        if let next = calendar.date(byAdding: .month, value: 1, to: month) {
            let nextKey = Self.monthKey(next, calendar: calendar)
            if !list.contains(where: { $0.month == nextKey }) {
                let carried: GoalHistoryEntry
                if nextKey >= currentKey {
                    carried = GoalHistoryEntry(month: nextKey, type: getGoalType(),
                        value: Self.normalizedGoal(getGoalTarget(), type: getGoalType(), unit: getDistanceUnit()))
                } else {
                    let r = Self.resolvedGoal(for: next, history: list, currentType: getGoalType(),
                                              currentTarget: getGoalTarget(), unit: .km, calendar: calendar)
                    carried = GoalHistoryEntry(month: nextKey, type: r.type, value: r.target)
                }
                list.append(carried)
            }
        }
        list.removeAll { $0.month == key }
        list.append(GoalHistoryEntry(month: key, type: type,
                                     value: Self.normalizedGoal(target, type: type, unit: unit)))
        list.sort { $0.month < $1.month }
        saveGoalHistory(list)
    }

    /// 앱을 연 달마다 현재 목표를 한 번 남긴다 (목표를 바꾸지 않은 달도 기록되도록).
    func ensureGoalRecordedForCurrentMonth(now: Date = Date()) {
        let key = Self.monthKey(now)
        guard !getGoalHistory().contains(where: { $0.month == key }) else { return }
        recordGoal(type: getGoalType(), target: getGoalTarget(), unit: getDistanceUnit(), month: now)
    }

    static func monthKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    /// 거리 목표는 km로 바꿔 저장 — 나중에 단위를 바꿔도 비교할 수 있게
    static func normalizedGoal(_ target: Double, type: GoalType, unit: DistanceUnit) -> Double {
        type == .distance ? target / unit.conversionFromKm : target
    }

    /// 해당 달의 목표 (현재 표시 단위). 그 달까지의 가장 최근 기록을 쓰고,
    /// 기록이 없거나 목표 종류가 다르면 현재 목표를 쓴다.
    static func goalTarget(for monthStart: Date,
                           history: [GoalHistoryEntry],
                           currentType: GoalType,
                           currentTarget: Double,
                           unit: DistanceUnit,
                           calendar: Calendar = .current) -> Double {
        let key = monthKey(monthStart, calendar: calendar)
        let match = history
            .filter { $0.type == currentType && $0.month <= key }
            .max { $0.month < $1.month }
        guard let match else { return currentTarget }
        return currentType == .distance ? match.value * unit.conversionFromKm : match.value
    }

    func getGoalType() -> GoalType {
        guard let raw = userDefaults?.string(forKey: "goalType"),
              let type = GoalType(rawValue: raw) else { return .distance }
        return type
    }

    func getGoalTarget() -> Double {
        let stored = userDefaults?.double(forKey: "goalTarget") ?? 0
        return stored.isFinite && stored > 0 && stored <= 1_000_000 ? stored : getGoalType().defaultTarget
    }

    // MARK: - RunFrequency

    func saveRunFrequency(_ frequency: RunFrequency) {
        userDefaults?.set(frequency.rawValue, forKey: "runFrequency")
        // [FIX MEDIUM-001] synchronize() 제거
    }

    func getRunFrequency() -> RunFrequency {
        // [FIX MEDIUM-002] 명시적 키 존재 여부 확인 → nil이면 기본값 .everyOther
        guard userDefaults?.object(forKey: "runFrequency") != nil,
              let raw = userDefaults?.integer(forKey: "runFrequency"),
              let frequency = RunFrequency(rawValue: raw) else {
            return .everyOther
        }
        return frequency
    }

    // MARK: - Theme

    func saveTheme(accent: ThemeAccent, background: ThemeBackground) {
        userDefaults?.set(accent.rawValue, forKey: "themeAccent")
        userDefaults?.set(background.rawValue, forKey: "themeBackground")
    }

    func getThemeAccent() -> ThemeAccent {
        guard let raw = userDefaults?.string(forKey: "themeAccent"),
              let accent = ThemeAccent(rawValue: raw) else { return .blue }
        return accent
    }

    func getThemeBackground() -> ThemeBackground {
        guard let raw = userDefaults?.string(forKey: "themeBackground"),
              let bg = ThemeBackground(rawValue: raw) else { return .white }
        return bg
    }

    // MARK: - DistanceUnit

    func saveDistanceUnit(_ unit: DistanceUnit) {
        userDefaults?.set(unit.rawValue, forKey: "distanceUnit")
    }

    func getDistanceUnit() -> DistanceUnit {
        guard let raw = userDefaults?.string(forKey: "distanceUnit"),
              let unit = DistanceUnit(rawValue: raw) else { return .km }
        return unit
    }

    // MARK: - NotificationSettings

    func saveNotificationSettings(_ settings: NotificationSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        userDefaults?.set(data, forKey: "notificationSettings")
    }

    func getNotificationSettings() -> NotificationSettings {
        guard let data = userDefaults?.data(forKey: "notificationSettings"),
              let settings = try? JSONDecoder().decode(NotificationSettings.self, from: data) else {
            return NotificationSettings()
        }
        return settings
    }

    // MARK: - Language

    func saveLanguage(_ lang: AppLanguage) {
        userDefaults?.set(lang.rawValue, forKey: "appLanguage")
    }

    func getLanguage() -> AppLanguage {
        // 저장된 설정 우선, 없으면 시스템 언어에서 추론
        if let raw = userDefaults?.string(forKey: "appLanguage"),
           let lang = AppLanguage(rawValue: raw) {
            return lang
        }
        let systemCode = Locale.current.language.languageCode?.identifier ?? "en"
        return AppLanguage(rawValue: systemCode) ?? .english
    }

    // MARK: - Widget Design

    func saveWidgetDesign(_ design: WidgetDesign) {
        userDefaults?.set(design.rawValue, forKey: "widgetDesign")
    }

    func getWidgetDesign() -> WidgetDesign {
        guard let raw = userDefaults?.string(forKey: "widgetDesign"),
              let design = WidgetDesign(storedValue: raw) else { return .complete }
        return design
    }

    func saveWidgetAppearance(_ appearance: WidgetAppearance) {
        userDefaults?.set(appearance.rawValue, forKey: "widgetAppearance")
    }

    func getWidgetAppearance() -> WidgetAppearance {
        guard let raw = userDefaults?.string(forKey: "widgetAppearance"),
              let value = WidgetAppearance(rawValue: raw) else { return .auto }
        return value
    }

    func saveSmallWidgetDesign(_ design: SmallWidgetDesign) {
        userDefaults?.set(design.rawValue, forKey: "smallWidgetDesign")
    }

    func getSmallWidgetDesign() -> SmallWidgetDesign {
        guard let raw = userDefaults?.string(forKey: "smallWidgetDesign"),
              let design = SmallWidgetDesign(rawValue: raw) else { return .total }
        return design
    }

    // MARK: - Pro 상태

    func saveIsPro(_ value: Bool) {
        userDefaults?.set(value, forKey: "isPro")
    }

    func getIsPro() -> Bool {
        userDefaults?.bool(forKey: "isPro") ?? false
    }

    // MARK: - Widget Photo Gallery

    private var galleryDirectoryURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent("widget_gallery", isDirectory: true)
    }

    private func galleryImageURL(id: String) -> URL? {
        galleryDirectoryURL?.appendingPathComponent("gallery_\(id).jpg")
    }

    private func ensureGalleryDirectoryExists() {
        guard let dir = galleryDirectoryURL else { return }
        guard !FileManager.default.fileExists(atPath: dir.path) else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private var galleryImageIDs: [String] {
        get {
            guard let data = userDefaults?.data(forKey: "galleryImageIDs"),
                  let ids = try? JSONDecoder().decode([String].self, from: data) else { return [] }
            return ids
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            userDefaults?.set(data, forKey: "galleryImageIDs")
        }
    }

    var galleryCount: Int { galleryImageIDs.count }

    @discardableResult
    func saveGalleryImage(_ image: UIImage) -> String? {
        var ids = galleryImageIDs
        guard ids.count < 10 else { return nil }
        ensureGalleryDirectoryExists()
        let id = UUID().uuidString
        guard let url = galleryImageURL(id: id) else { return nil }
        let resized = image.resizedToFit(maxDimension: 1200)
        guard let data = resized.jpegData(compressionQuality: 0.8) else { return nil }
        guard (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        ids.insert(id, at: 0)
        galleryImageIDs = ids
        return id
    }

    func loadGalleryImages() -> [(id: String, image: UIImage)] {
        let ids = galleryImageIDs
        var result: [(id: String, image: UIImage)] = []
        for id in ids {
            guard let url = galleryImageURL(id: id),
                  let data = try? Data(contentsOf: url),
                  let image = UIImage(data: data) else {
                continue
            }
            result.append((id: id, image: image))
        }
        if result.count < ids.count {
            galleryImageIDs = result.map { $0.id }
        }
        return result
    }

    func deleteGalleryImage(id: String) {
        if let url = galleryImageURL(id: id) {
            try? FileManager.default.removeItem(at: url)
        }
        galleryImageIDs = galleryImageIDs.filter { $0 != id }
        if getActiveGalleryID() == id { setActiveGalleryID(nil) }
    }

    func setActiveGalleryID(_ id: String?) {
        if let id = id {
            userDefaults?.set(id, forKey: "activeGalleryID")
        } else {
            userDefaults?.removeObject(forKey: "activeGalleryID")
        }
    }

    func getActiveGalleryID() -> String? {
        userDefaults?.string(forKey: "activeGalleryID")
    }

    // MARK: - Widget Background Image

    /// App Group 컨테이너 내 위젯 배경 이미지 파일 URL
    private var widgetBgImageURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent("widget_bg.jpg")
    }

    /// 위젯 배경 이미지 저장 (JPEG 압축, 최대 800px 리사이즈 + 밝기 자동 감지)
    func saveWidgetBackgroundImage(_ image: UIImage) {
        guard let url = widgetBgImageURL else { return }
        let resized = image.resizedToFit(maxDimension: 800)
        guard let data = resized.jpegData(compressionQuality: 0.7) else { return }
        try? data.write(to: url, options: .atomic)
        userDefaults?.set(true, forKey: "hasWidgetBgImage")
        let isDark = resized.averageBrightness() < 0.55
        userDefaults?.set(isDark, forKey: "widgetBgIsDark")
        print("🖼️ [SharedDataManager] 위젯 배경 이미지 저장 완료 (isDark: \(isDark))")
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// 위젯 배경 이미지 삭제
    func removeWidgetBackgroundImage() {
        guard let url = widgetBgImageURL else { return }
        try? FileManager.default.removeItem(at: url)
        userDefaults?.removeObject(forKey: "hasWidgetBgImage")
        userDefaults?.removeObject(forKey: "widgetBgIsDark")
        print("🗑️ [SharedDataManager] 위젯 배경 이미지 삭제 완료")
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// 위젯 배경 이미지 존재 여부
    func hasWidgetBackgroundImage() -> Bool {
        userDefaults?.bool(forKey: "hasWidgetBgImage") ?? false
    }

    /// 위젯 배경 이미지가 어두운지 여부 (기본: true)
    func isWidgetBgDark() -> Bool {
        guard let defaults = userDefaults,
              defaults.object(forKey: "widgetBgIsDark") != nil else { return true }
        return defaults.bool(forKey: "widgetBgIsDark")
    }

    /// 위젯 배경 이미지 로드 (UIImage)
    func loadWidgetBackgroundImage() -> UIImage? {
        guard let data = loadWidgetBackgroundImageData() else { return nil }
        return UIImage(data: data)
    }

    /// 위젯 배경 이미지 로드 (Data — 위젯 타겟에서 사용)
    func loadWidgetBackgroundImageData() -> Data? {
        guard let url = widgetBgImageURL else { return nil }
        return try? Data(contentsOf: url)
    }

    // MARK: - WorkoutSourcePreference

    func saveWorkoutSourcePreference(_ pref: WorkoutSourcePreference) {
        guard let data = try? JSONEncoder().encode(pref) else { return }
        userDefaults?.set(data, forKey: "workoutSourcePreference")
    }

    func getWorkoutSourcePreference() -> WorkoutSourcePreference {
        guard let data = userDefaults?.data(forKey: "workoutSourcePreference"),
              let pref = try? JSONDecoder().decode(WorkoutSourcePreference.self, from: data) else {
            return WorkoutSourcePreference()
        }
        return pref
    }

    // MARK: - Manual runs (앱에서 직접 입력한 러닝)
    //
    // 이 앱에 저장되는 러닝 기록은 수기 입력분뿐이다. Apple 건강 기록은 저장하지 않고
    // 매번 읽어 오며, 읽어 오는 곳(HealthKitService)에서 수기 기록과 합친다.

    private let manualRunsKey = "manualRuns"
    static let manualRunsDidChange = Notification.Name("manualRunsDidChange")

    func getManualRuns() -> [RunSession] {
        guard let data = userDefaults?.data(forKey: manualRunsKey),
              let runs = try? JSONDecoder().decode([RunSession].self, from: data) else { return [] }
        return runs
    }

    private func setManualRuns(_ runs: [RunSession]) {
        guard let data = try? JSONEncoder().encode(runs) else { return }
        userDefaults?.set(data, forKey: manualRunsKey)
    }

    /// 추가 또는 수정 (같은 id면 덮어쓴다)
    func saveManualRun(_ run: RunSession, now: Date = Date()) {
        var run = run
        run.source = .manual
        run.hkWorkoutID = nil
        var runs = getManualRuns().filter { $0.id != run.id }
        runs.append(run)
        setManualRuns(runs)
        manualRunsChanged(now: now)
    }

    func deleteManualRun(id: UUID, now: Date = Date()) {
        setManualRuns(getManualRuns().filter { $0.id != id })
        var journal = loadAllJournalEntries()
        if journal.removeValue(forKey: id.uuidString) != nil,
           let data = try? JSONEncoder().encode(journal) {
            userDefaults?.set(data, forKey: journalKey)
        }
        manualRunsChanged(now: now)
    }

    /// 이번 달 합계(위젯·대시보드)를 다시 계산하고 화면들에 알린다
    private func manualRunsChanged(now: Date) {
        saveMonthlyStats(Self.applyingManualRuns(getManualRuns(), to: getMonthlyStats(), now: now,
                                                 goalType: getGoalType(), goalTarget: getGoalTarget()))
        let post = { NotificationCenter.default.post(name: Self.manualRunsDidChange, object: nil) }
        if Thread.isMainThread { post() } else { DispatchQueue.main.async(execute: post) }
    }

    /// 건강 기록 + 수기 기록, 최신순
    static func merged(healthKit: [RunSession], manual: [RunSession]) -> [RunSession] {
        (healthKit.filter { !$0.isManual } + manual).sorted { $0.date > $1.date }
    }

    /// 이번 달 합계에 수기 기록을 반영한다. 이미 들어 있던 수기 분은 빼고 다시 더하므로
    /// 몇 번을 불러도 결과가 같다. 지난 달 합계였다면 이번 달 수기 기록만으로 새로 만든다.
    static func applyingManualRuns(_ manual: [RunSession], to stats: MonthlyStats?, now: Date,
                                   goalType: GoalType, goalTarget: Double,
                                   calendar: Calendar = .current) -> MonthlyStats {
        let c = calendar.dateComponents([.year, .month], from: now)
        let year = c.year ?? 0, month = c.month ?? 0
        var base = stats.flatMap { $0.year == year && $0.month == month ? $0 : nil }
            ?? MonthlyStats(year: year, month: month, totalDistanceKm: 0, totalCalories: 0,
                            totalDurationMinutes: 0, goalType: goalType, goalTarget: goalTarget,
                            lastSyncTime: stats?.lastSyncTime ?? now, activitiesCount: 0, sessions: [],
                            totalSteps: nil, avgHeartRateBpm: nil)
        let old = base.sessions.filter(\.isManual)
        let new = manual.filter {
            let m = calendar.dateComponents([.year, .month], from: $0.date)
            return m.year == year && m.month == month
        }
        base.totalDistanceKm      += new.reduce(0) { $0 + $1.distanceKm } - old.reduce(0) { $0 + $1.distanceKm }
        base.totalCalories        += new.reduce(0) { $0 + $1.calories } - old.reduce(0) { $0 + $1.calories }
        base.totalDurationMinutes += new.reduce(0) { $0 + $1.durationMinutes } - old.reduce(0) { $0 + $1.durationMinutes }
        base.activitiesCount      += new.count - old.count
        base.sessions = merged(healthKit: base.sessions, manual: new)
        base.goalType = goalType
        base.goalTarget = goalTarget
        return base
    }

    // MARK: - 전체 초기화
    //
    // 반드시 유지: "isPro"를 포함하지 않는다. 데이터 초기화가 유료 구매 상태를
    // 해제하면 안 되며, Pro 해제는 '구매 복원' 경로에서만 수행한다.
    // "onboardingCompleted"/"celebratedMonth_*"/"hkAuthRequested"는
    // UserDefaults.standard 영역이라 여기서 다루지 않는다.
    static let resettableKeys: Set<String> = ["monthlyStats", "goalType", "goalTarget",
                    "runFrequency", "themeAccent", "themeBackground", "distanceUnit",
                    "notificationSettings", "hasWidgetBgImage",
                    "widgetBgIsDark", "widgetDesign", "smallWidgetDesign", "widgetAppearance", "workoutSourcePreference",
                    "galleryImageIDs", "activeGalleryID",
                    "appLanguage", "journalEntries", "goalHistory", "manualRuns"]

    func resetAll() {
        Self.resettableKeys.forEach { userDefaults?.removeObject(forKey: $0) }
        if let url = widgetBgImageURL { try? FileManager.default.removeItem(at: url) }
        if let dir = galleryDirectoryURL { try? FileManager.default.removeItem(at: dir) }
        UserDefaults.standard.removeObject(forKey: "hkAuthRequested")
        UserDefaults.standard.removeObject(forKey: ThemeBackground.followSystemKey)
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix("celebratedMonth_") {
            UserDefaults.standard.removeObject(forKey: key)
        }
        print("🗑️ [SharedDataManager] 전체 데이터 초기화 완료")
    }

    // MARK: - RunJournalEntry

    private let journalKey = "journalEntries"

    func saveJournalEntry(_ entry: RunJournalEntry, for workoutID: UUID) {
        var dict = loadAllJournalEntries()
        dict[workoutID.uuidString] = entry
        guard let data = try? JSONEncoder().encode(dict) else { return }
        userDefaults?.set(data, forKey: journalKey)
    }

    func loadJournalEntry(for workoutID: UUID) -> RunJournalEntry? {
        loadAllJournalEntries()[workoutID.uuidString]
    }

    private func loadAllJournalEntries() -> [String: RunJournalEntry] {
        guard let data = userDefaults?.data(forKey: journalKey),
              let dict = try? JSONDecoder().decode([String: RunJournalEntry].self, from: data)
        else { return [:] }
        return dict
    }
}

// MARK: - UIImage Resize Helper

extension UIImage {
    func resizedToFit(maxDimension: CGFloat) -> UIImage {
        let ratio = min(maxDimension / size.width, maxDimension / size.height)
        guard ratio < 1 else { return self }
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in draw(in: CGRect(origin: .zero, size: newSize)) }
    }

    /// EXIF orientation을 적용하여 .up으로 정규화 (CGImage.cropping 안전하게 사용 가능)
    func normalizedOrientation() -> UIImage {
        guard imageOrientation != .up else { return self }
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in draw(at: .zero) }
    }

    /// 이미지의 평균 밝기(0.0=검정, 1.0=흰색) — 위젯 배경 텍스트 색상 결정용
    func averageBrightness() -> CGFloat {
        let side = 40
        let bytesPerRow = side * 4
        // 명시적 RGBA big-endian + premultipliedLast 컨텍스트 사용 → ptr[0]=R, ptr[1]=G, ptr[2]=B, ptr[3]=A
        guard let context = CGContext(
            data: nil,
            width: side, height: side,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let cgSelf = self.cgImage else { return 0.5 }

        context.draw(cgSelf, in: CGRect(x: 0, y: 0, width: side, height: side))

        guard let ptr = context.data?.assumingMemoryBound(to: UInt8.self) else { return 0.5 }
        let totalPixels = side * side

        var totalLuminance: Double = 0
        for i in 0..<totalPixels {
            let offset = i * 4
            let r = Double(ptr[offset])     / 255.0
            let g = Double(ptr[offset + 1]) / 255.0
            let b = Double(ptr[offset + 2]) / 255.0
            // ITU-R BT.709 luminance
            totalLuminance += 0.2126 * r + 0.7152 * g + 0.0722 * b
        }
        return CGFloat(totalLuminance / Double(totalPixels))
    }
}
