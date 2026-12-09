//
//  ContentView.swift
//  MotivationRun — Dynamic Theme + Multi-language Design
//

import SwiftUI
import UIKit
import StoreKit
import WidgetKit

// MARK: - 차트 지표 탭

enum ChartMetric: CaseIterable {
    case distance, duration, calories

    func label(lang: AppLanguage) -> String {
        switch self {
        case .distance: return L(.dashboardTotalDistance, lang)
        case .duration: return L(.dashboardTotalDuration, lang)
        case .calories: return L(.dashboardTotalCalories, lang)
        }
    }

    func unit(distanceUnit: DistanceUnit) -> String {
        switch self {
        case .distance: return distanceUnit.symbol
        case .duration: return "min"
        case .calories: return "kcal"
        }
    }
}

/// 대시보드 차트에서 누른 날짜 (그날 러닝 시트)
struct DashboardDay: Identifiable {
    let day: Int
    var id: Int { day }
}

// MARK: - 공유 헬퍼

private func streakFromSessions(_ sessions: [RunSession]) -> Int {
    let cal = Calendar.current
    var streak = 0
    var checkDate = cal.startOfDay(for: Date())
    let runDays = Set(sessions.map { cal.startOfDay(for: $0.date) })
    while runDays.contains(checkDate) {
        streak += 1
        guard let prev = cal.date(byAdding: .day, value: -1, to: checkDate) else { break }
        checkDate = prev
    }
    return streak
}

// MARK: - 메인 뷰

/// 목표 숫자 표시 — 딱 떨어지면 소수점 없이, 아니면 한 자리 (1.5시간, 62.1mi).
/// Int()로 바꾸지 않으므로 아주 큰 값에도 죽지 않는다.
func goalNumberText(_ v: Double) -> String {
    guard v.isFinite else { return "0" }
    return abs(v - v.rounded()) < 0.05 ? String(format: "%.0f", v) : String(format: "%.1f", v)
}

struct ContentView: View {
    @StateObject private var storeManager = StoreManager.shared
    @StateObject private var themeStore = ThemeStore()
    @StateObject private var guide = GuideStore()

    @State private var goalTarget: Double = 100.0
    @State private var goalType: GoalType = .distance
    @State private var runFrequency: RunFrequency = .everyOther
    @State private var lastSync: Date?
    @State private var isSyncing: Bool = false
    @State private var isAuthorized: Bool = false
    @State private var showGoalSheet: Bool = false
    @State private var showHelpSheet: Bool = false
    @State private var showOnboarding: Bool = false
    @State private var themeAccent: ThemeAccent = .blue
    @State private var themeBackground: ThemeBackground = .white
    @AppStorage(ThemeBackground.followSystemKey) private var followSystemTheme = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var distanceUnit: DistanceUnit = .km
    @State private var appLanguage: AppLanguage = .english
    @State private var notificationSettings: NotificationSettings = NotificationSettings()
    @State private var selectedTab: Int = 0
    /// 러닝 상세 → 공유 탭 요청
    @State private var shareRequest: ShareRunRequest? = nil
    /// 월별 목표 기록 (공유 카드의 지난달 판정)
    @State private var goalHistory: [GoalHistoryEntry] = []
    @State private var toastMessage: String = ""
    @State private var showToast: Bool = false
    @State private var showCelebration: Bool = false

    // MARK: - 월 네비게이션
    @State private var allSessions: [RunSession] = []
    @State private var selectedYear: Int = Calendar.current.component(.year, from: Date())
    @State private var selectedMonth: Int = Calendar.current.component(.month, from: Date())
    @State private var isLoadingSessions: Bool = false
    /// 마지막으로 확인한 '이번 달' (yyyyMM) — 앱을 켜 둔 채 달이 바뀐 것을 알아채는 데 쓴다
    @State private var currentMonthStamp: Int = Calendar.current.component(.year, from: Date()) * 100
        + Calendar.current.component(.month, from: Date())
    @State private var wasInBackground = false
    @State private var chartMetric: ChartMetric = .distance
    @AppStorage("dashboardChartCumulative") private var chartCumulative: Bool = false
    @State private var selectedChartDay: DashboardDay?
    @State private var isInitialSyncing: Bool = false
    /// 사용자가 시작한 동기화가 끝날 때마다 바뀐다 (Settings 토스트용)
    @State private var syncResult: SyncResult? = nil
    @State private var monthlyStats: MonthlyStats?

    // MARK: - 테마 색상 (동적)
    private var cAccent:   Color { themeBackground.isDark ? themeAccent.colorDark : themeAccent.color }
    private var cBg:       Color { themeBackground.appBg }
    private var cCard:     Color { themeBackground.cardBg }
    private var cGray:     Color { themeBackground.grayBg }
    private var cText:     Color { themeBackground.mainText }
    private var cSub:      Color { themeBackground.subText }

    /// 현재 언어로 번역
    private func t(_ key: LK) -> String { L(key, appLanguage) }

    // MARK: - 현재 월 여부
    private var isCurrentMonth: Bool {
        let cal = Calendar.current
        let now = Date()
        return selectedYear == cal.component(.year, from: now) &&
               selectedMonth == cal.component(.month, from: now)
    }

    // MARK: - 선택된 월의 세션
    private var selectedMonthSessions: [RunSession] {
        let cal = Calendar.current
        return allSessions.filter { session in
            let comps = cal.dateComponents([.year, .month], from: session.date)
            return comps.year == selectedYear && comps.month == selectedMonth
        }.sorted { $0.date > $1.date }
    }

    // MARK: - 선택된 월 통계
    private var monthTotalDistanceKm: Double {
        selectedMonthSessions.reduce(0) { $0 + $1.distanceKm }
    }
    private var monthTotalCalories: Double {
        selectedMonthSessions.reduce(0) { $0 + $1.calories }
    }
    private var monthTotalDurationMin: Double {
        selectedMonthSessions.reduce(0) { $0 + $1.durationMinutes }
    }
    private var monthSessionCount: Int { selectedMonthSessions.count }

    private var monthDisplayDistance: Double {
        monthTotalDistanceKm * distanceUnit.conversionFromKm
    }

    private var monthAvgPaceStr: String {
        guard monthTotalDistanceKm > 0 else { return "-" }
        let dist = monthTotalDistanceKm * distanceUnit.conversionFromKm
        let pacePerUnit = monthTotalDurationMin / dist
        let totalSec = Int(pacePerUnit * 60)
        let m = totalSec / 60
        let s = totalSec % 60
        return "\(m)'\(String(format: "%02d", s))\""
    }

    private var monthAvgDistancePerRun: Double {
        guard monthSessionCount > 0 else { return 0 }
        return monthDisplayDistance / Double(monthSessionCount)
    }

    private var monthDurationStr: String {
        let total = Int(monthTotalDurationMin)
        let h = total / 60
        let m = total % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    private var monthTotalStepsStr: String {
        guard let steps = monthlyStats?.totalSteps, steps > 0 else { return "-" }
        if steps >= 10_000 { return String(format: "%.1fk", Double(steps) / 1_000) }
        return "\(steps)"
    }

    /// 선택한 달 러닝별 평균 심박의 평균 (심박이 기록된 러닝만)
    private var monthAvgHeartRateStr: String {
        let hrs = selectedMonthSessions.compactMap(\.avgHeartRateBpm).filter { $0 > 0 }
        guard !hrs.isEmpty else { return "-" }
        return "\(Int((hrs.reduce(0, +) / Double(hrs.count)).rounded()))"
    }

    private var remainingDays: Int {
        remainingDaysInMonth(from: Date())
    }

    // MARK: - 선택된 월 표시 문자열
    /// 대시보드 머리말은 언어 설정과 무관하게 항상 영어 ("December 2026")
    private var headerMonthString: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMMM yyyy"
        var comps = DateComponents()
        comps.year = selectedYear
        comps.month = selectedMonth
        comps.day = 1
        guard let date = Calendar.current.date(from: comps) else { return "" }
        return f.string(from: date)
    }

    private var selectedMonthString: String {
        let f = DateFormatter()
        f.locale = appLanguage.locale
        f.dateFormat = t(.monthYearDateFormat)
        var comps = DateComponents()
        comps.year = selectedYear
        comps.month = selectedMonth
        comps.day = 1
        guard let date = Calendar.current.date(from: comps) else { return "" }
        return f.string(from: date)
    }

    private var todayDayString: String {
        let f = DateFormatter()
        f.locale = appLanguage.locale
        f.dateFormat = "d MMM"
        return f.string(from: Date())
    }

    private var celebrationPrimaryValue: Double {
        switch goalType {
        case .distance: return monthTotalDistanceKm * distanceUnit.conversionFromKm
        case .calories: return monthTotalCalories
        case .duration: return monthTotalDurationMin / 60
        }
    }

    private var celebrationPrimaryUnit: String {
        switch goalType {
        case .distance: return distanceUnit.symbol
        case .calories: return "kcal"
        case .duration: return "hr"
        }
    }

    private func navigateMonth(delta: Int) {
        var comps = DateComponents()
        comps.year = selectedYear
        comps.month = selectedMonth
        comps.day = 1
        guard let current = Calendar.current.date(from: comps),
              let next = Calendar.current.date(byAdding: .month, value: delta, to: current) else { return }
        let cal = Calendar.current
        selectedYear = cal.component(.year, from: next)
        selectedMonth = cal.component(.month, from: next)
    }

    private var canGoForward: Bool {
        let cal = Calendar.current
        let nowY = cal.component(.year, from: Date())
        let nowM = cal.component(.month, from: Date())
        return (selectedYear < nowY) || (selectedYear == nowY && selectedMonth < nowM)
    }

    var body: some View {
        // System tab bar: follows the platform look (Liquid Glass on iOS 26+),
        // and gives VoiceOver tab semantics and the large-label viewer for free.
        // Tab views stay alive between switches, so scroll state is kept.
        TabView(selection: $selectedTab) {
            dashboardTab()
                .tabItem { Label("Dashboard", systemImage: "chart.bar") }
                .tag(0)

            LogView(themeAccent: themeAccent, themeBackground: themeBackground,
                    distanceUnit: distanceUnit, appLanguage: appLanguage,
                    tabBarHeight: 0)
                .tabItem { Label("Log", systemImage: "list.bullet.rectangle") }
                .tag(1)

            CalendarView(themeAccent: themeAccent, themeBackground: themeBackground,
                         distanceUnit: distanceUnit, appLanguage: appLanguage,
                         allSessions: allSessions,
                         goalType: goalType, goalTarget: goalTarget, goalHistory: goalHistory,
                         tabBarHeight: 0)
                .tabItem { Label("Calendar", systemImage: "calendar") }
                .tag(2)

            ShareView(sessions: allSessions,
                      goalType: goalType,
                      goalTarget: goalTarget,
                      distanceUnit: distanceUnit,
                      themeAccent: themeAccent,
                      themeBackground: themeBackground,
                      tabBarHeight: 0,
                      appLanguage: appLanguage,
                      goalHistory: goalHistory,
                      isPro: storeManager.isPro,
                      runRequest: shareRequest)
                .equatable()
                .tabItem { Label("Share", systemImage: "square.and.arrow.up") }
                .tag(3)

            SettingsTabView(
                storeManager: storeManager,
                accent: $themeAccent,
                background: $themeBackground,
                distanceUnit: $distanceUnit,
                notificationSettings: $notificationSettings,
                language: $appLanguage,
                goalType: $goalType,
                goalTarget: $goalTarget,
                showHelpSheet: $showHelpSheet,
                showOnboarding: $showOnboarding,
                onSettingsChanged: {
                    rescheduleNotifications()
                    loadData()
                    WidgetCenter.shared.reloadAllTimelines()
                },
                onReset: {
                    loadData()
                    // 지운 수기 기록이 대시보드·캘린더에 남지 않게 다시 읽는다
                    isLoadingSessions = false
                    fetchAllSessions()
                    WidgetCenter.shared.reloadAllTimelines()
                },
                onSyncHealthKit: { syncWithHealthKit() },
                onResyncAll: { syncWithHealthKit(showBanner: true) },
                syncResult: syncResult,
                onSetGoal: { showGoalSheet = true },
                isSyncing: isSyncing,
                lastSync: lastSync,
                tabBarHeight: 0
            )
            .tabItem { Label("Settings", systemImage: "gearshape") }
            .tag(4)
        }
        .tint(cAccent)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { wasInBackground = true }
            guard phase == .active else { return }
            // 화면 스타일이 System이면 앱으로 돌아올 때 기기 설정을 다시 따른다
            if followSystemTheme {
                let system = ThemeBackground.system
                if system != themeBackground {
                    themeBackground = system
                    SharedDataManager.shared.saveTheme(accent: themeAccent, background: system)
                    WidgetCenter.shared.reloadAllTimelines()
                }
            }
            if wasInBackground {
                wasInBackground = false
                refreshAfterReturningToApp()
            }
        }
        .environment(\.openShareForRun) { run in
            shareRequest = ShareRunRequest(run: run)
            withAnimation(.easeInOut(duration: 0.15)) { selectedTab = 3 }
        }
        .environmentObject(themeStore)
        .environment(\.themeStore, themeStore)
        .environmentObject(guide)
        .environment(\.startGuide) { guide.start($0) }
        .onChange(of: themeAccent) { themeStore.update(accent: themeAccent, background: themeBackground) }
        .onChange(of: themeBackground) { themeStore.update(accent: themeAccent, background: themeBackground) }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView(
                language: $appLanguage,
                tokens: ThemeTokens(background: themeBackground, accent: themeAccent)
            ) {
                UserDefaults.standard.set(true, forKey: "onboardingCompleted")
                showOnboarding = false
                loadData()
                selectedTab = 0
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { guide.startDashboardOnce() }
                // 온보딩 완료 직후 알림 권한 요청 (daily reminder 기본 ON)
                NotificationManager.shared.requestAuthorization { _ in
                    rescheduleNotifications()
                }
            }
        }
        .onAppear {
            if !UserDefaults.standard.bool(forKey: "onboardingCompleted") {
                appLanguage = SharedDataManager.shared.getLanguage()
                showOnboarding = true
            } else {
                // 업데이트한 기존 사용자에게도 대시보드 안내를 한 번 보여준다
                if selectedTab == 0 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { guide.startDashboardOnce() }
                }
                // 기존 사용자 커버: 아직 권한을 안 물어봤고 알림이 켜져 있으면 1회 요청
                if SharedDataManager.shared.getNotificationSettings().isEnabled {
                    NotificationManager.shared.requestAuthorizationIfNotDetermined { granted in
                        if granted { rescheduleNotifications() }
                    }
                }
            }
        }
    }

    // MARK: - 대시보드 탭 콘텐츠

    private func dashboardTab() -> some View {
        NavigationStack {
            ZStack {
                cBg.ignoresSafeArea()

                ScrollViewReader { scrollProxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        QuietPageHeader(guide: .dashboard)
                            .padding(.bottom, 17)
                        if isInitialSyncing {
                            syncBanner
                                .padding(.bottom, 17)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        monthNavigator
                            .padding(.bottom, 17)

                        mileageGoalBanner
                            .guideAnchor(.dashGoal)
                            .padding(.bottom, 23)

                        dailyBarChart
                            .guideAnchor(.dashChart)
                            .padding(.bottom, 22)

                        monthlySummaryCards
                            .guideAnchor(.dashSummary)
                            .padding(.bottom, 20)

                        if let sync = lastSync {
                            HStack(spacing: 5) {
                                LucideIcon("refresh-cw", size: 11)
                                Text(syncedString(sync))
                                    .font(AppFont.mono(size: 11))
                            }
                            .foregroundColor(cSub)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, -7)
                        }

                        Color.clear.frame(height: 96)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .animation(.easeInOut(duration: 0.25), value: isInitialSyncing)
                }
                .background(cBg)
                // 아래로 당겨서 Apple Health 동기화 (iOS 기본 새로고침)
                .refreshable { await refreshFromPull() }
                .guideScroll(scrollProxy, screen: .dashboard)
                }
            }
            .guideHost(screen: .dashboard, language: appLanguage)
            .navigationTitle("Dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .preferredColorScheme(themeBackground.colorScheme)
            .onAppear { loadData(); autoRefreshIfAuthorized(); fetchAllSessions() }
            .sheet(item: $selectedChartDay) { selection in
                DayRunsSheet(
                    sessions: sessionsOn(day: selection.day),
                    allSessions: allSessions,
                    distanceUnit: distanceUnit,
                    appLanguage: appLanguage,
                    themeAccent: themeAccent,
                    themeBackground: themeBackground
                )
                .environment(\.openShareForRun) { run in
                    selectedChartDay = nil
                    shareRequest = ShareRunRequest(run: run)
                    selectedTab = 3
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showGoalSheet) {
            GoalSettingView(
                goalType: goalType,
                goalInput: goalNumberText(goalTarget),
                frequency: runFrequency,
                distanceUnit: distanceUnit,
                language: appLanguage
            ) { newType, newTarget, newFrequency in
                SharedDataManager.shared.saveGoal(type: newType, target: newTarget)
                SharedDataManager.shared.saveRunFrequency(newFrequency)
                goalType     = newType
                goalTarget   = newTarget
                runFrequency = newFrequency
                loadData()
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: SharedDataManager.manualRunsDidChange)) { _ in
            // 수기 기록이 바뀌면 합계·목록·위젯을 바로 다시 계산 (건강 데이터는 다시 읽지 않아도 됨)
            loadData()
            isLoadingSessions = false
            fetchAllSessions()
            WidgetCenter.shared.reloadAllTimelines()
        }
        .sheet(isPresented: $showHelpSheet) {
            HelpView(language: appLanguage,
                     cAccent: cAccent, cBg: cBg, cCard: cCard, cText: cText, cSub: cSub)
        }
        .fullScreenCover(isPresented: $showCelebration) {
            CelebrationView(
                primaryValue: celebrationPrimaryValue,
                primaryUnit: celebrationPrimaryUnit,
                monthLabel: selectedMonthString,
                goalTarget: goalTarget,
                sessionCount: monthSessionCount,
                streak: computeStreak()
            ) {
                showCelebration = false
            }
        }
        .overlay(alignment: .bottom) {
            if showToast {
                Text(toastMessage)
                    .font(AppFont.face(.medium, size: 14))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color.black.opacity(0.78))
                    .cornerRadius(24)
                    .padding(.bottom, 16)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: showToast)
    }
    }

    // MARK: - 월 네비게이터 (HMG Card Chevrons)

    private var chevronCardShadow: Color {
        themeBackground.isDark ? .black.opacity(0.4) : Color(hex: "#0D1220").opacity(0.04)
    }

    private var monthNavigator: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(headerMonthString).font(AppFont.title(.semiBold)).tracking(-1.1).foregroundStyle(cText)
                Text("Your monthly running overview").font(AppFont.caption()).foregroundStyle(cSub)
            }
            Spacer(minLength: 8)
            HStack(spacing: 2) {
                Button { navigateMonth(delta: -1) } label: {
                    LucideIcon("chevron-left", size: 16).frame(width: 16, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(t(.sharePrevious))
                Button { navigateMonth(delta: 1) } label: {
                    LucideIcon("chevron-right", size: 16).frame(width: 16, height: 44).contentShape(Rectangle())
                }
                .disabled(!canGoForward)
                .opacity(canGoForward ? 1 : 0.35)
                .accessibilityLabel(t(.shareNext))
            }
            .guideAnchor(.dashMonth)
        }
        .foregroundStyle(cText)
        .buttonStyle(.plain)
    }

    // MARK: - 목표 히어로 카드 (Navy Gradient · GoalProgressRing)

    /// 선택한 달의 목표 — 지난 달은 그 달에 정해져 있던 목표 (이번 달 목표를 바꿔도 영향 없음)
    private var selectedGoal: (type: GoalType, target: Double) {
        if isCurrentMonth { return (goalType, goalTarget) }
        return SharedDataManager.shared.goal(forYear: selectedYear, month: selectedMonth,
                                             displayUnit: distanceUnit)
    }

    private var goalProgressValue: Double {
        switch selectedGoal.type {
        case .distance: return min(monthDisplayDistance / selectedGoal.target, 1.0)
        case .calories: return min(monthTotalCalories / selectedGoal.target, 1.0)
        case .duration: return min((monthTotalDurationMin / 60) / selectedGoal.target, 1.0)
        }
    }

    private var goalCurrentStr: String {
        switch selectedGoal.type {
        case .distance:
            return String(format: "%.1f", monthDisplayDistance)
        case .calories:
            return String(format: "%.0f", monthTotalCalories)
        case .duration:
            let h = Int(monthTotalDurationMin / 60)
            let m = Int(monthTotalDurationMin.truncatingRemainder(dividingBy: 60))
            return h > 0 ? "\(h)h \(m)m" : "\(m)m"
        }
    }

    private var goalTargetStr: String {
        switch selectedGoal.type {
        case .distance: return "/ \(formatGoalNumber(selectedGoal.target)) \(distanceUnit.symbol)"
        case .calories: return "/ \(goalNumberText(selectedGoal.target)) kcal"
        case .duration: return "/ \(goalNumberText(selectedGoal.target)) \(t(.durationUnit))"
        }
    }

    /// "of **200 km** goal" — the target is emphasized in ink, as in the mockup.
    private var goalOfText: Text {
        let target = String(goalTargetStr.dropFirst(2))   // drop "/ "
        let parts = t(.quietGoalOfFmt).components(separatedBy: "%@")
        let bold = Text(target).font(AppFont.callout(.semiBold)).foregroundColor(cText)
        guard parts.count == 2 else { return bold }
        return Text(parts[0]) + bold + Text(parts[1])
    }

    /// "Synced just now" / "Synced 5 min. ago" in the app language
    private func syncedString(_ date: Date) -> String {
        if Date().timeIntervalSince(date) < 60 { return t(.quietSyncedNow) }
        let f = RelativeDateTimeFormatter()
        f.locale = appLanguage.locale
        f.unitsStyle = .short
        return String(format: t(.quietSyncedFmt), f.localizedString(for: date, relativeTo: Date()))
    }

    private var selectedMonthOnlyString: String {
        let f = DateFormatter()
        f.locale = appLanguage.locale
        f.setLocalizedDateFormatFromTemplate("LLLL")
        var comps = DateComponents()
        comps.year = selectedYear; comps.month = selectedMonth; comps.day = 1
        guard let date = Calendar.current.date(from: comps) else { return "" }
        return f.string(from: date)
    }

    /// "NOV 2026" — mono edition label beside the summary title
    private var selectedMonthEditionString: String {
        let f = DateFormatter()
        f.locale = appLanguage.locale
        f.setLocalizedDateFormatFromTemplate("MMM yyyy")
        var comps = DateComponents()
        comps.year = selectedYear; comps.month = selectedMonth; comps.day = 1
        guard let date = Calendar.current.date(from: comps) else { return "" }
        return f.string(from: date).uppercased()
    }

    private var mileageGoalBanner: some View {
        let tokens = ThemeTokens(background: themeBackground, accent: themeAccent)
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                EyebrowLabel(text: selectedGoal.type == .distance ? t(.quietMonthlyDistance) : selectedGoal.type.localizedDisplayName(lang: appLanguage), color: cSub)
                Spacer()
                Text(selectedMonthOnlyString).font(AppFont.caption()).foregroundStyle(cSub)
            }
            HStack(alignment: .center, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(goalCurrentStr)
                        .font(AppFont.number(size: selectedGoal.type == .duration ? 58 : 77))
                        .fixedSize(horizontal: false, vertical: true)
                        .tracking(-1.6)
                        .foregroundStyle(cText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    if selectedGoal.type != .duration {
                        Text(selectedGoal.type == .distance ? distanceUnit.symbol : "kcal")
                            .font(AppFont.scaled(.medium, size: 15, relativeTo: .callout)).foregroundStyle(cSub)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                GoalProgressRing(progress: goalProgressValue, isDark: themeBackground.isDark)
            }
            .frame(height: 73)
            .padding(.bottom, 4)
            HStack(alignment: .firstTextBaseline) {
                goalOfText
                    .font(AppFont.callout())
                    .foregroundStyle(cSub)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Text(String(format: t(.quietCompleteFmt), Int((goalProgressValue * 100 + 1e-10).rounded(.down))))
                    .font(AppFont.callout())
                    .foregroundStyle(cSub)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 18)
        .background(tokens.accentSurface, in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius))
    }

    // MARK: - 일별 바 차트

    private var daysInSelectedMonth: Int {
        let cal = Calendar.current
        var comps = DateComponents()
        comps.year = selectedYear
        comps.month = selectedMonth
        comps.day = 1
        guard let date = cal.date(from: comps),
              let range = cal.range(of: .day, in: .month, for: date) else { return 30 }
        return range.count
    }

    /// 일별 데이터 배열 (chartMetric에 따라)
    private var dailyChartData: [Double] {
        let cal = Calendar.current
        let days = daysInSelectedMonth
        var result = Array(repeating: 0.0, count: days)
        for session in selectedMonthSessions {
            let day = cal.component(.day, from: session.date)
            guard day >= 1 && day <= days else { continue }
            switch chartMetric {
            case .distance:
                result[day - 1] += session.distanceKm * distanceUnit.conversionFromKm
            case .duration:
                result[day - 1] += session.durationMinutes
            case .calories:
                result[day - 1] += session.calories
            }
        }
        return result
    }

    /// 누적 데이터 — 진행 중인 달은 오늘까지만
    private var cumulativeChartData: [Double] {
        let daily = dailyChartData
        let last = isCurrentMonth ? min(Calendar.current.component(.day, from: Date()), daily.count) : daily.count
        var running = 0.0
        return daily.prefix(last).map { running += $0; return running }
    }

    /// 누적 차트에서 비교할 월 목표 (차트 단위) — 지표가 목표 종류와 같을 때만
    private var chartGoalValue: Double? {
        guard selectedGoal.target > 0 else { return nil }
        switch (chartMetric, selectedGoal.type) {
        case (.distance, .distance): return selectedGoal.target
        case (.calories, .calories): return selectedGoal.target
        case (.duration, .duration): return selectedGoal.target * 60   // 목표는 시간, 차트는 분
        default: return nil
        }
    }

    private var dailyBarChart: some View {
        let data = dailyChartData
        let cumulative = cumulativeChartData
        let goal = chartCumulative ? chartGoalValue : nil
        let peak = max(chartCumulative ? (cumulative.last ?? 0) : (data.max() ?? 0), goal ?? 0, 1)
        // Mockup scale: step from [1, 2, 2.5, 5, 10] × magnitude, top rounded up to a whole step
        let raw = peak / 5
        let mag = pow(10, floor(log10(raw)))
        let step = ([1, 2, 2.5, 5, 10].first { $0 * mag >= raw } ?? 10) * mag
        let top = ceil(peak / step) * step
        let divisions = Int((top / step).rounded())
        let ticks: [Double] = (0...divisions).map { Double($0) * step }
        let totalDays = daysInSelectedMonth
        let todayDay: Int? = isCurrentMonth ? Calendar.current.component(.day, from: Date()) : nil
        let selectedDay = selectedChartDay?.day
        // 왼쪽에 y축 눈금 숫자, 오른쪽으로 가는 가로선
        let left: CGFloat = 30
        let right: CGFloat = 6
        let base: CGFloat = 125
        let plotH: CGFloat = 111

        return VStack(spacing: 12) {
            dashboardSectionHeader(t(.dashboardDailyChartTitle)) { chartStyleToggle }

            VStack(spacing: 0) {
                // Metric tabs — 11pt, ink + 2pt accent underline when selected
                HStack(spacing: 12) {
                    ForEach(ChartMetric.allCases, id: \.self) { metric in
                        let on = chartMetric == metric
                        Button { chartMetric = metric } label: {
                            Text(metric.label(lang: appLanguage))
                                .font(AppFont.face(on ? .bold : .regular, size: 11))
                                .foregroundColor(on ? cText : cSub)
                                .lineLimit(1)
                                .frame(minHeight: 29)
                                .overlay(alignment: .bottom) {
                                    Rectangle().fill(on ? cAccent : .clear).frame(height: 2)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? [.isSelected] : [])
                        if metric != ChartMetric.allCases.last { Spacer(minLength: 0) }
                    }
                }
                .overlay(alignment: .bottom) { Rectangle().fill(themeBackground.lineColor).frame(height: 1).offset(y: 1) }
                .padding(.bottom, 13)

                GeometryReader { geo in
                    let w = geo.size.width
                    let plotW = w - left - right
                    let x: (Double) -> CGFloat = { day in left + CGFloat(day / Double(totalDays)) * plotW }
                    let y: (Double) -> CGFloat = { v in base - CGFloat(v / top) * plotH }

                    ZStack(alignment: .topLeading) {
                        ForEach(ticks.indices, id: \.self) { i in
                            Path { p in
                                p.move(to: CGPoint(x: left, y: y(ticks[i])))
                                p.addLine(to: CGPoint(x: w - right, y: y(ticks[i])))
                            }
                            .stroke(themeBackground.lineColor, lineWidth: 0.6)
                        }

                        if chartCumulative {
                            let origin = CGPoint(x: left, y: base)
                            let pts = cumulative.indices.map { CGPoint(x: x(Double($0 + 1)), y: y(cumulative[$0])) }
                            if let last = pts.last {
                                Path { p in
                                    p.move(to: origin); pts.forEach { p.addLine(to: $0) }
                                    p.addLine(to: CGPoint(x: last.x, y: base)); p.closeSubpath()
                                }
                                .fill(cAccent.opacity(0.08))
                            }
                            if let goal {
                                Path { p in
                                    p.move(to: origin)
                                    p.addLine(to: CGPoint(x: w - right, y: y(goal)))
                                }
                                .stroke(cSub.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                            }
                            if let last = pts.last {
                                Path { p in p.move(to: origin); pts.forEach { p.addLine(to: $0) } }
                                    .stroke(cAccent, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                                Circle().fill(cAccent).frame(width: 6, height: 6).position(last)
                                if let d = selectedDay, d >= 1, d <= pts.count {
                                    Circle().fill(cAccent).frame(width: 9, height: 9)
                                        .overlay(Circle().stroke(cCard, lineWidth: 2))
                                        .position(pts[d - 1])
                                }
                            }
                        } else {
                            ForEach(0..<totalDays, id: \.self) { i in
                                let v = data[i]
                                if v > 0 {
                                    let strong = (i + 1) == (selectedDay ?? todayDay ?? totalDays)
                                    RoundedRectangle(cornerRadius: 1.8)
                                        .fill(cAccent)
                                        .opacity(strong ? 1 : 0.65)
                                        .frame(width: 5.5, height: max(base - y(v), 2))
                                        .position(x: x(Double(i + 1)) - 4 + 2.75, y: (y(v) + base) / 2)
                                }
                            }
                        }

                        // Tap a running day to open that day's runs
                        HStack(spacing: 0) {
                            ForEach(0..<totalDays, id: \.self) { i in
                                Color.clear
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        guard data[i] > 0 else { return }
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        selectedChartDay = DashboardDay(day: i + 1)
                                    }
                                    .accessibilityElement()
                                    .accessibilityHidden(data[i] <= 0)
                                    .accessibilityLabel(Text("\(selectedMonth)/\(i + 1)"))
                                    .accessibilityAddTraits(.isButton)
                            }
                        }
                        .frame(width: plotW, height: base)
                        .offset(x: left)

                        ForEach(ticks.indices, id: \.self) { i in
                            Text(chartAxisLabel(ticks[i], top: top))
                                .font(AppFont.mono(size: 9.5))
                                .foregroundColor(cSub)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .frame(width: left - 6, alignment: .trailing)
                                .position(x: (left - 6) / 2, y: y(ticks[i]))
                                .accessibilityHidden(true)
                        }

                        ForEach([1, 10, 20, totalDays], id: \.self) { d in
                            Text("\(d)")
                                .font(AppFont.face(.regular, size: 12))
                                .foregroundColor(cSub)
                                .fixedSize()
                                .position(x: x(Double(d)), y: 142)
                        }
                    }
                }
                .frame(height: 151)

                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(chartFootLeft)
                        .foregroundColor(cSub)
                    Spacer(minLength: 0)
                    Text(chartFootRight(goal: goal, cumulative: cumulative))
                        .fontWeight(.medium)
                        .foregroundColor(cText)
                }
                .font(AppFont.face(.regular, size: 11))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 7)
            }
            .padding(.top, 12)
            .padding(.horizontal, 14)
            .padding(.bottom, 13)
            .background(cCard)
            .cornerRadius(QuietStyle.cardRadius)
        }
    }

    /// y축 눈금 — 거리는 숫자, 시간은 분(2시간 넘으면 시간), 칼로리는 1,000 넘으면 k
    private func chartAxisLabel(_ v: Double, top: Double) -> String {
        func trim(_ x: Double) -> String { x.rounded() == x ? String(format: "%.0f", x) : String(format: "%.1f", x) }
        switch chartMetric {
        case .distance: return trim(v)
        case .duration: return top >= 120 ? trim(v / 60) + "h" : trim(v) + "m"
        case .calories: return top >= 1000 ? trim(v / 1000) + "k" : trim(v)
        }
    }

    private var chartFootLeft: String {
        if chartCumulative && chartGoalValue != nil { return "– – " + t(.quietMonthGoalLegend) }
        return String(format: t(.quietDaysFmt), selectedMonthOnlyString, daysInSelectedMonth)
    }

    private func chartFootRight(goal: Double?, cumulative: [Double]) -> String {
        guard let goal, !cumulative.isEmpty else {
            return String(format: t(.quietActivitiesFmt), monthSessionCount)
        }
        let delta = chartPaceDelta(goal: goal, cumulative: cumulative)
        if isCurrentMonth {
            return String(format: t(delta >= 0 ? .chartAheadFmt : .chartBehindFmt), chartDeltaString(delta))
        }
        return String(format: t(delta >= 0 ? .quietAboveGoalFmt : .quietBelowGoalFmt), chartDeltaString(delta))
    }

    /// 막대 ↔ 누적선 전환 (Lucide 아이콘 세그먼트)
    private var chartStyleToggle: some View {
        HStack(spacing: 2) {
            ForEach([false, true], id: \.self) { cumulative in
                let on = chartCumulative == cumulative
                Button {
                    guard !on else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.2)) { chartCumulative = cumulative }
                } label: {
                    LucideIcon(cumulative ? "chart-no-axes-combined" : "chart-no-axes-column")
                        .foregroundColor(on ? cAccent : cSub)
                        .frame(width: 28, height: 27)
                        .background(RoundedRectangle(cornerRadius: 6).fill(on ? ThemeTokens(background: themeBackground, accent: themeAccent).accentSurfaceOnCard : Color.clear))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(t(cumulative ? .chartCumulative : .chartBar)))
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 9).fill(cCard))
    }

    private func formatGoalNumber(_ v: Double) -> String {
        v.rounded() == v ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }

    /// 목표 페이스 대비 차이 (차트 단위) — 진행 중인 달은 오늘까지 기준
    private func chartPaceDelta(goal: Double, cumulative: [Double]) -> Double {
        let days = Double(daysInSelectedMonth)
        let elapsed = isCurrentMonth ? Double(cumulative.count) : days
        return (cumulative.last ?? 0) - goal * elapsed / days
    }

    private func chartDeltaString(_ delta: Double) -> String {
        let v = abs(delta)
        switch chartMetric {
        case .distance: return String(format: "%.1f %@", v, distanceUnit.symbol)
        case .calories: return "\(Int(v.rounded())) kcal"
        case .duration:
            let m = Int(v.rounded())
            return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
        }
    }

    // MARK: - 월간 요약 카드 (2×3 StatChip Grid)

    private var monthlySummaryCards: some View {
        let isDark = themeBackground.isDark
        typealias Chip = (value: String, unit: String, label: String)
        // 핵심 지표 — 윗줄 3개 카드
        let keyChips: [Chip] = [
            (String(format: "%.1f", monthDisplayDistance), distanceUnit.symbol, t(.dashboardTotalDistance)),
            (monthDurationStr, "", t(.dashboardTotalDuration)),
            (monthTotalCalories.formatted(.number.precision(.fractionLength(0)).locale(appLanguage.locale)), "", t(.dashboardTotalCalories)),
        ]
        // 보조 지표 — 아랫줄 4개 (카드 없이). 심박 기록이 없으면 "-"
        let subChips: [Chip] = [
            (monthAvgPaceStr, "/\(distanceUnit.symbol)", t(.dashboardAvgPace)),
            ("\(monthSessionCount)", t(.quietRunsUnit), t(.thisMonthActivities)),
            (String(format: "%.1f", monthAvgDistancePerRun), distanceUnit.symbol, t(.dashboardAvgDistance)),
            (monthAvgHeartRateStr, monthAvgHeartRateStr == "-" ? "" : "bpm", t(.dashboardAvgHeartRate)),
        ]
        func chip(_ c: Chip, compact: Bool) -> some View {
            StatChip(icon: "", value: c.value, unit: c.unit, label: c.label,
                     accentColor: cAccent, accentSoft: cAccent.opacity(0.12),
                     isDark: isDark, cardBg: themeBackground.cardBg, compact: compact)
        }
        return VStack(spacing: 0) {
            dashboardSectionHeader(t(.dashboardMonthlySummaryTitle)) {
                Text(selectedMonthEditionString)
                    .font(AppFont.mono(size: 11))
                    .tracking(0.8)
                    .foregroundColor(cSub)
            }
            .padding(.bottom, 12)
            HStack(spacing: 8) {
                ForEach(Array(keyChips.enumerated()), id: \.offset) { _, c in chip(c, compact: false) }
            }
            .padding(.bottom, 10)
            HStack(alignment: .top, spacing: 7) {
                ForEach(Array(subChips.enumerated()), id: \.offset) { _, c in chip(c, compact: true) }
            }
            .padding(.vertical, 9)
            .padding(.horizontal, 2)
        }
    }

    /// 대시보드 섹션 제목 (일별 기록 · 월간 요약 공통)
    private func dashboardSectionHeader<Trailing: View>(
        _ title: String,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .font(AppFont.face(.semiBold, size: 15))
                .tracking(-0.3)
                .foregroundColor(cText)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing()
        }
    }

    // MARK: - HealthKit 동기화

    /// - Parameter showBanner: 새 연결·소스 변경처럼 기록이 크게 바뀔 수 있을 때 대시보드에 진행 배너를 띄운다
    private func syncWithHealthKit(showBanner: Bool = false) {
        guard !isSyncing else { return }
        if HealthKitService.shared.hasRequestedAuthorization() {
            isSyncing = true
            isInitialSyncing = showBanner || lastSync == nil
            HealthKitService.shared.fetchMonthlyRunningStats { success in
                isSyncing = false
                isInitialSyncing = false
                if success { postSyncUpdate(showToast: true) }
            }
        } else {
            HealthKitService.shared.requestAuthorization { success in
                isAuthorized = success
                if success {
                    // 권한을 막 받은 첫 동기화 — 대시보드에 안내 배너
                    isSyncing = true
                    isInitialSyncing = true
                    HealthKitService.shared.fetchMonthlyRunningStats { fetchSuccess in
                        isSyncing = false
                        isInitialSyncing = false
                        if fetchSuccess { postSyncUpdate(showToast: true) }
                    }
                }
            }
        }
    }

    private func postSyncUpdate(showToast: Bool = false) {
        rescheduleNotifications()
        loadData()
        WidgetCenter.shared.reloadAllTimelines()
        checkForGoalCelebration()
        guard showToast else { fetchAllSessions(); return }
        // 새로 들어온 러닝 수를 세어 완료 메시지에 넣는다
        // id는 가져올 때마다 새로 만들어지므로 시작 시각 + 거리로 같은 러닝인지 본다
        let key = { (r: RunSession) in "\(Int(r.date.timeIntervalSince1970))-\(Int((r.distanceKm * 100).rounded()))" }
        let before = Set(allSessions.map(key))
        HealthKitService.shared.fetchAllRunningSessions { sessions in
            allSessions = sessions
            let added = sessions.filter { !before.contains(key($0)) }.count
            let message = added > 0 ? String(format: t(.syncDoneNewFmt), added) : t(.syncDoneNoNew)
            showToastBanner(message)
            syncResult = SyncResult(message: message)
            rescheduleNotifications()
        }
    }

    /// 백그라운드에서 돌아왔을 때 — 달리고 와서 앱을 다시 열면 새 기록이 바로 보여야 한다.
    /// 보고 있던 달이 '이번 달'이었는데 그 사이 달이 바뀌었으면 새 달로 옮긴다.
    private func refreshAfterReturningToApp() {
        guard UserDefaults.standard.bool(forKey: "onboardingCompleted"), !showOnboarding else { return }
        let cal = Calendar.current
        let now = Date()
        let stamp = cal.component(.year, from: now) * 100 + cal.component(.month, from: now)
        if stamp != currentMonthStamp {
            if selectedYear * 100 + selectedMonth == currentMonthStamp {
                selectedYear = stamp / 100
                selectedMonth = stamp % 100
            }
            currentMonthStamp = stamp
        }
        loadData()
        autoRefreshIfAuthorized()
        fetchAllSessions()
    }

    private func fetchAllSessions() {
        guard !isLoadingSessions else { return }
        isLoadingSessions = true
        HealthKitService.shared.fetchAllRunningSessions { sessions in
            allSessions = sessions
            isLoadingSessions = false
            // 합계는 방금 받은 기록으로 계산된다 — 목표 달성 여부를 여기서 다시 본다
            checkForGoalCelebration()
            let settings = SharedDataManager.shared.getNotificationSettings()
            NotificationManager.shared.scheduleDailyReminder(
                hasRunToday: hasRunToday(),
                settings: settings
            )
        }
    }

    private func showToastBanner(_ msg: String) {
        toastMessage = msg
        withAnimation { showToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation { showToast = false }
        }
    }

    private func autoRefreshIfAuthorized() {
        guard HealthKitService.shared.hasRequestedAuthorization() else {
            isAuthorized = false
            return
        }
        isAuthorized = true
        guard !isSyncing else { return }
        isSyncing = true
        // 저장된 동기화 기록이 없을 때(첫 동기화)만 안내 배너
        isInitialSyncing = (lastSync == nil)
        HealthKitService.shared.fetchMonthlyRunningStats { success in
            isSyncing = false
            isInitialSyncing = false
            if success { postSyncUpdate() }
        }
    }

    /// 아래로 당겨 새로고침 — 동기화가 끝날 때까지 시스템 인디케이터 유지
    private func refreshFromPull() async {
        guard HealthKitService.shared.hasRequestedAuthorization(), !isSyncing else { return }
        isSyncing = true
        let success = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            HealthKitService.shared.fetchMonthlyRunningStats { cont.resume(returning: $0) }
        }
        isSyncing = false
        if success { postSyncUpdate(showToast: true) }
    }

    // MARK: - 동기화 안내 배너

    private var syncBanner: some View {
        HStack(spacing: 10) {
            ProgressView().tint(cAccent)
            Text(t(.syncingRunsBanner))
                .font(AppFont.face(.semiBold, size: 13))
                .foregroundColor(cText)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: QuietStyle.cardRadius).fill(cCard))
        .accessibilityElement(children: .combine)
    }

    /// 선택한 달의 특정 일자 러닝 (시간순)
    private func sessionsOn(day: Int) -> [RunSession] {
        let cal = Calendar.current
        return selectedMonthSessions
            .filter { cal.component(.day, from: $0.date) == day }
            .sorted { $0.date < $1.date }
    }

    // MARK: - 알림 재스케줄

    private func rescheduleNotifications() {
        let settings = SharedDataManager.shared.getNotificationSettings()
        NotificationManager.shared.scheduleDailyReminder(
            hasRunToday: hasRunToday(),
            settings: settings
        )
    }

    private func hasRunToday() -> Bool {
        let todayStart = Calendar.current.startOfDay(for: Date())
        return allSessions.contains { Calendar.current.startOfDay(for: $0.date) == todayStart }
    }

    // MARK: - Streak helper (used by CelebrationView)

    private func computeStreak() -> Int { streakFromSessions(allSessions) }

    private func checkForGoalCelebration() {
        guard isCurrentMonth, goalTarget > 0 else { return }
        let key = "celebratedMonth_\(selectedYear)-\(selectedMonth)"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let currentValue: Double
        switch goalType {
        case .distance: currentValue = monthTotalDistanceKm * distanceUnit.conversionFromKm
        case .calories: currentValue = monthTotalCalories
        case .duration: currentValue = monthTotalDurationMin / 60
        }
        guard currentValue >= goalTarget else { return }
        UserDefaults.standard.set(true, forKey: key)
        DispatchQueue.main.async {
            showCelebration = true
        }
    }

    private func loadData() {
        let stats        = SharedDataManager.shared.getMonthlyStats()
        monthlyStats     = stats
        goalType         = SharedDataManager.shared.getGoalType()
        goalTarget       = SharedDataManager.shared.getGoalTarget()
        // 월별 목표 이력 시작점 고정 (업데이트 직후 1회) — 온보딩 전에는 목표가 아직 없으므로 건너뜀
        if UserDefaults.standard.bool(forKey: "onboardingCompleted") {
            SharedDataManager.shared.ensureGoalRecordedForCurrentMonth()
        }
        runFrequency     = SharedDataManager.shared.getRunFrequency()
        themeAccent      = SharedDataManager.shared.getThemeAccent()
        themeBackground  = followSystemTheme ? ThemeBackground.system : SharedDataManager.shared.getThemeBackground()
        distanceUnit     = SharedDataManager.shared.getDistanceUnit()
        appLanguage      = SharedDataManager.shared.getLanguage()
        notificationSettings = SharedDataManager.shared.getNotificationSettings()
        goalHistory      = UserDefaults.standard.bool(forKey: "onboardingCompleted")
            ? SharedDataManager.shared.getGoalHistory() : []

        lastSync        = stats?.lastSyncTime
        isAuthorized    = HealthKitService.shared.hasRequestedAuthorization()
        applyNavBarStyle()
        checkForGoalCelebration()
        themeStore.syncFromStore()
    }

    // iOS large title ≈ 34pt → 15% reduction = ~29pt
    private func applyNavBarStyle() {
        let bgColor = UIColor(themeBackground.appBg)
        let titleColor = UIColor(themeBackground.mainText)
        let largeFont = UIFont(name: "Pretendard-Bold", size: 29)
            ?? UIFont.boldSystemFont(ofSize: 29)
        let inlineFont = UIFont(name: "Pretendard-SemiBold", size: 15)
            ?? UIFont.systemFont(ofSize: 15, weight: .semibold)

        let standardAppearance = UINavigationBarAppearance()
        standardAppearance.configureWithOpaqueBackground()
        standardAppearance.backgroundColor = bgColor
        standardAppearance.shadowColor = .clear
        standardAppearance.largeTitleTextAttributes = [.font: largeFont, .foregroundColor: titleColor]
        standardAppearance.titleTextAttributes      = [.font: inlineFont, .foregroundColor: titleColor]

        let scrollEdgeAppearance = UINavigationBarAppearance()
        scrollEdgeAppearance.configureWithTransparentBackground()
        scrollEdgeAppearance.largeTitleTextAttributes = [.font: largeFont, .foregroundColor: titleColor]
        scrollEdgeAppearance.titleTextAttributes      = [.font: inlineFont, .foregroundColor: titleColor]

        UINavigationBar.appearance().standardAppearance   = standardAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = scrollEdgeAppearance
        UINavigationBar.appearance().compactAppearance    = standardAppearance
    }
}

// MARK: - 도움말 뷰

struct HelpView: View {
    @Environment(\.dismiss) var dismiss
    let language: AppLanguage
    let cAccent: Color
    let cBg: Color
    let cCard: Color
    let cText: Color
    let cSub: Color

    @State private var startExpanded = false
    @State private var featuresExpanded = false
    @State private var widgetExpanded = false
    @State private var tipsExpanded = false

    private func t(_ key: LK) -> String { L(key, language) }

    var body: some View {
        NavigationStack {
            ZStack {
                cBg.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        AccordionSection(
                            icon: "play.circle.fill",
                            iconColor: Color(hex: "#4ade80"),
                            iconBgColor: Color(hex: "#16a34a").opacity(0.13),
                            title: t(.helpSectionStart),
                            isExpanded: $startExpanded,
                            cCard: cCard,
                            cText: cText
                        ) {
                            VStack(spacing: 0) {
                                helpStepRow(num: "1", title: t(.helpStep1Title), desc: t(.helpStep1Desc))
                                helpDivider
                                helpStepRow(num: "2", title: t(.helpStep2Title), desc: t(.helpStep2Desc))
                                helpDivider
                                helpStepRow(num: "3", title: t(.helpStep3Title), desc: t(.helpStep3Desc))
                            }
                        }
                        AccordionSection(
                            icon: "star.fill",
                            iconColor: Color(hex: "#60a5fa"),
                            iconBgColor: Color(hex: "#2563eb").opacity(0.13),
                            title: t(.helpSectionFeatures),
                            isExpanded: $featuresExpanded,
                            cCard: cCard,
                            cText: cText
                        ) {
                            VStack(spacing: 0) {
                                helpFeatureRow(icon: "flag.checkered", iconColor: Color(hex: "#F5C800"), iconBg: Color(hex: "#F5C800").opacity(0.13), title: t(.helpFeatGoalTitle), desc: t(.helpFeatGoalDesc))
                                helpDivider
                                helpFeatureRow(icon: "arrow.2.circlepath", iconColor: Color(hex: "#4ade80"), iconBg: Color(hex: "#4ade80").opacity(0.13), title: t(.helpFeatFreqTitle), desc: t(.helpFeatFreqDesc))
                                helpDivider
                                helpFeatureRow(icon: "ruler", iconColor: Color(hex: "#60a5fa"), iconBg: Color(hex: "#60a5fa").opacity(0.13), title: t(.helpFeatUnitTitle), desc: t(.helpFeatUnitDesc))
                            }
                        }
                        AccordionSection(
                            icon: "bell.and.waves.left.and.right.fill",
                            iconColor: Color(hex: "#a78bfa"),
                            iconBgColor: Color(hex: "#7c3aed").opacity(0.13),
                            title: t(.helpSectionWidget),
                            isExpanded: $widgetExpanded,
                            cCard: cCard,
                            cText: cText
                        ) {
                            VStack(spacing: 0) {
                                helpFeatureRow(icon: "square.grid.2x2.fill", iconColor: Color(hex: "#a78bfa"), iconBg: Color(hex: "#a78bfa").opacity(0.13), title: t(.helpWidgetTitle), desc: t(.helpWidgetDesc))
                                helpDivider
                                helpFeatureRow(icon: "bell.fill", iconColor: Color(hex: "#fb923c"), iconBg: Color(hex: "#fb923c").opacity(0.13), title: t(.helpNotifTitle), desc: t(.helpNotifDesc))
                            }
                        }
                        AccordionSection(
                            icon: "lightbulb.fill",
                            iconColor: Color(hex: "#fbbf24"),
                            iconBgColor: Color(hex: "#ca8a04").opacity(0.13),
                            title: t(.helpSectionTips),
                            isExpanded: $tipsExpanded,
                            cCard: cCard,
                            cText: cText
                        ) {
                            VStack(alignment: .leading, spacing: 0) {
                                helpTipRow(text: t(.helpTip1))
                                helpTipRow(text: t(.helpTip2))
                                helpTipRow(text: t(.helpTip3))
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle(t(.helpTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(t(.cancelButton)) { dismiss() }
                        .foregroundColor(cAccent)
                        .bold()
                }
            }
        }
        .preferredColorScheme(nil)
    }

    private var helpDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 1)
            .padding(.horizontal, 14)
    }

    private func helpRow<Badge: View>(title: String, desc: String, @ViewBuilder badge: () -> Badge) -> some View {
        HStack(alignment: .top, spacing: 10) {
            badge().padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppFont.face(.bold, size: 13))
                    .foregroundColor(cText)
                Text(desc)
                    .font(AppFont.face(.regular, size: 12))
                    .foregroundColor(cSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func helpStepRow(num: String, title: String, desc: String) -> some View {
        helpRow(title: title, desc: desc) {
            ZStack {
                Circle()
                    .fill(Color(hex: "#F5C800"))
                    .frame(width: 20, height: 20)
                Text(num)
                    .font(.system(size: 10, weight: .black))
                    .foregroundColor(Color(hex: "#111111"))
            }
        }
    }

    private func helpFeatureRow(icon: String, iconColor: Color, iconBg: Color, title: String, desc: String) -> some View {
        helpRow(title: title, desc: desc) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(iconBg)
                    .frame(width: 24, height: 24)
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(iconColor)
            }
        }
    }

    private func helpTipRow(text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Color(hex: "#F5C800"))
                .frame(width: 5, height: 5)
                .padding(.top, 5)
            Text(text)
                .font(AppFont.face(.regular, size: 12))
                .foregroundColor(cSub)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

// MARK: - Help Accordion Section

private struct AccordionSection<Content: View>: View {
    let icon: String
    let iconColor: Color
    let iconBgColor: Color
    let title: String
    @Binding var isExpanded: Bool
    let cCard: Color
    let cText: Color
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.22)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7)
                            .fill(iconBgColor)
                            .frame(width: 28, height: 28)
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(iconColor)
                    }
                    Text(title)
                        .font(AppFont.face(.bold, size: 15))
                        .foregroundColor(cText)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.gray.opacity(0.6))
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .padding(12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(Color.white.opacity(0.06))
                        .frame(height: 1)
                        .padding(.horizontal, 14)
                    content()
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(cCard)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - 목표 설정 시트

struct GoalSettingView: View {
    @Environment(\.dismiss) var dismiss
    var onSave: (GoalType, Double, RunFrequency) -> Void

    @State private var selectedGoalType: GoalType
    @State private var goalInput: String
    @State private var selectedFrequency: RunFrequency
    @State private var showInputError = false

    let distanceUnit: DistanceUnit
    let language: AppLanguage
    /// 지난 달 목표를 고칠 때의 제목 ("November 2026"). 있으면 러닝 빈도는 숨긴다.
    let pastMonthTitle: String?

    init(goalType: GoalType, goalInput: String, frequency: RunFrequency,
         distanceUnit: DistanceUnit, language: AppLanguage, pastMonthTitle: String? = nil,
         onSave: @escaping (GoalType, Double, RunFrequency) -> Void) {
        self.pastMonthTitle     = pastMonthTitle
        self._selectedGoalType  = State(initialValue: goalType)
        self._goalInput         = State(initialValue: goalInput)
        self._selectedFrequency = State(initialValue: frequency)
        self.distanceUnit       = distanceUnit
        self.language           = language
        self.onSave = onSave
    }

    private func t(_ key: LK) -> String { L(key, language) }
    private var inputUnit: String { selectedGoalType.displayUnit(distanceUnit: distanceUnit, lang: language) }

    private var inputPlaceholder: String {
        switch selectedGoalType {
        case .distance: return distanceUnit == .km ? t(.placeholderDistKm) : t(.placeholderDistMile)
        case .calories: return t(.placeholderCal)
        case .duration: return t(.placeholderDur)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $selectedGoalType) {
                        ForEach(GoalType.allCases, id: \.self) { type in
                            Text(type.localizedDisplayName(lang: language)).tag(type)
                        }
                    } label: {
                        Text(t(.goalTypeSection))
                    }
                    .onChange(of: selectedGoalType) { showInputError = false }

                    HStack {
                        Text(t(.goalTargetSection))
                        Spacer()
                        TextField(inputPlaceholder, text: $goalInput)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 120)
                            .onChange(of: goalInput) { showInputError = false }
                        Text(inputUnit)
                            .foregroundColor(.secondary)
                    }

                    if showInputError {
                        Text(t(.inputErrorMsg))
                            .font(.system(size: 12))
                            .foregroundColor(.red)
                    }

                    if pastMonthTitle == nil {
                        Picker(selection: $selectedFrequency) {
                            ForEach(RunFrequency.allCases, id: \.self) { freq in
                                Text(freq.localizedLabel(lang: language)).tag(freq)
                            }
                        } label: {
                            Text(t(.runFreqSection))
                        }
                    }
                } footer: {
                    if pastMonthTitle != nil { Text(t(.pastGoalNote)) }
                }
            }
            .navigationTitle(pastMonthTitle ?? t(.goalNavTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(t(.cancelButton)) { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(t(.saveButton)) {
                        guard let val = Double(goalInput.replacingOccurrences(of: ",", with: ".")),
                              val.isFinite, val > 0, val <= 100_000 else {
                            showInputError = true
                            return
                        }
                        onSave(selectedGoalType, val, selectedFrequency)
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }
}

// MARK: - 설정 탭

/// 사용자가 시작한 동기화의 결과 (새 러닝 수가 들어간 완료 문구)
struct SyncResult: Equatable {
    let id = UUID()
    let message: String
}

struct SettingsTabView: View {
    @ObservedObject var storeManager: StoreManager

    @Binding var accent: ThemeAccent
    @Binding var background: ThemeBackground
    @Binding var distanceUnit: DistanceUnit
    @Binding var notificationSettings: NotificationSettings
    @Binding var language: AppLanguage
    @Binding var goalType: GoalType
    @Binding var goalTarget: Double
    @Binding var showHelpSheet: Bool
    @Binding var showOnboarding: Bool

    var onSettingsChanged: () -> Void
    var onReset: () -> Void
    var onSyncHealthKit: () -> Void
    /// 새 연결·소스 변경 후 전체 다시 가져오기 (대시보드 진행 배너 포함)
    var onResyncAll: () -> Void
    var syncResult: SyncResult?
    var onSetGoal: () -> Void
    var isSyncing: Bool
    var lastSync: Date? = nil
    var tabBarHeight: CGFloat = 0

    @AppStorage(ThemeBackground.followSystemKey) private var followSystem = false
    @State private var isReconnecting = false
    @State private var showHKGuideAlert = false
    @State private var showResetConfirm = false
    @State private var notifAuthStatus: String = ""
    @State private var settingsToastMsg: String = ""
    @State private var settingsShowToast: Bool = false
    @State private var widgetBgPreview: UIImage? = SharedDataManager.shared.loadWidgetBackgroundImage()
    @State private var selectedWidgetDesign: WidgetDesign = SharedDataManager.shared.getWidgetDesign()
    @State private var isRestoring: Bool = false
    @State private var workoutSourcePref: WorkoutSourcePreference = SharedDataManager.shared.getWorkoutSourcePreference()
    @State private var showSourceFilterSheet: Bool = false
    @State private var showLocalHelpSheet: Bool = false

    private func t(_ key: LK) -> String { L(key, language) }

    private var accentColor: Color { background.isDark ? accent.colorDark : accent.color }

    private var availableAccents: [ThemeAccent] {
        ThemeAccent.allCases
    }

    private var sourceFilterSummary: String {
        let pref = workoutSourcePref
        guard pref.isConfigured && !pref.allowedBundleIDs.isEmpty else {
            return L(.dataSourceAll, language)
        }
        let count = pref.allowedBundleIDs.count
        return count == 1
            ? "\(count) \(L(.dataSourceSelectedSingular, language))"
            : "\(count) \(L(.dataSourceSelectedPlural, language))"
    }

    /// 설정 변경 시 즉시 저장
    private func saveAll() {
        SharedDataManager.shared.saveTheme(accent: accent, background: background)
        SharedDataManager.shared.saveDistanceUnit(distanceUnit)
        SharedDataManager.shared.saveNotificationSettings(notificationSettings)
        SharedDataManager.shared.saveLanguage(language)
        SharedDataManager.shared.saveWidgetDesign(selectedWidgetDesign)
        onSettingsChanged()
    }

    // 알림 시:분을 native DatePicker(Date)와 연결하는 브리지 바인딩
    private var reminderTimeBinding: Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = notificationSettings.reminderHour
                c.minute = notificationSettings.reminderMinute
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { newDate in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                notificationSettings.reminderHour = c.hour ?? 19
                notificationSettings.reminderMinute = c.minute ?? 0
                saveAll()
            }
        )
    }

    // MARK: - Quiet Performance row kit (목업 .settings-group / .settings-row)
    private var tokens: ThemeTokens { ThemeTokens(background: background, accent: accent) }

    @ViewBuilder
    private func rowIcon(_ name: String) -> some View {
        if UIImage(named: "lucide-\(name)") != nil {
            LucideIcon(name, size: 17)
        } else {
            Image(systemName: name)
                .font(.system(size: 15, weight: .light))
                .frame(width: 17, height: 17)
        }
    }

    private func qRow<V: View>(_ icon: String, _ title: String, titleColor: Color? = nil,
                               @ViewBuilder trailing: () -> V) -> some View {
        HStack(spacing: 10) {
            rowIcon(icon).foregroundColor(background.subText)
            Text(title)
                .font(AppFont.face(.regular, size: 13))
                .foregroundColor(titleColor ?? background.mainText)
                .lineLimit(1)
            Spacer(minLength: 10)
            trailing()
        }
        .frame(minHeight: 20.3)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    private func rowValue(_ text: String, chevron: Bool = true) -> some View {
        HStack(spacing: 5) {
            if !text.isEmpty {
                Text(text)
                    .font(AppFont.face(.regular, size: 12))
                    .lineLimit(1)
            }
            if chevron { LucideIcon("chevron-right", size: 13) }
        }
        .foregroundColor(background.subText)
    }

    private func qGroup<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 15)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: QuietStyle.cardRadius, style: .continuous)
                .fill(background.cardBg))
    }

    private func qSectionHead(_ title: String) -> some View {
        Text(title)
            .font(AppFont.face(.semiBold, size: 15))
            .tracking(-0.3)
            .foregroundColor(background.mainText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 22)
            .padding(.bottom, 12)
    }

    private var rowDivider: some View {
        Rectangle().fill(background.lineColor).frame(height: 1)
    }

    // MARK: - Appearance (Light / Dark / System)
    private var appearanceMode: String {
        followSystem ? "system" : (background.isDark ? "dark" : "light")
    }

    private func appearanceLabel(_ mode: String) -> String {
        switch mode {
        case "light": return t(.themeLight)
        case "dark":  return t(.themeDark)
        default:      return t(.quietSystem)
        }
    }

    private func setAppearance(_ mode: String) {
        followSystem = mode == "system"
        switch mode {
        case "light": background = .white
        case "dark":  background = .black
        default:      background = ThemeBackground.system
        }
        saveAll()
    }

    private var goalValueText: String {
        switch goalType {
        case .distance: return "\(goalNumberText(goalTarget)) \(distanceUnit.symbol)"
        default: return "\(goalType.localizedDisplayName(lang: language)) \(formatGoalLabel())"
        }
    }

    private func unitName(_ unit: DistanceUnit) -> String {
        unit == .km ? t(.quietKilometers) : t(.quietMiles)
    }

    private var lastSyncText: String {
        guard let lastSync else { return "—" }
        if Date().timeIntervalSince(lastSync) < 60 { return t(.quietJustNow) }
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: language == .chinese ? "zh-Hans" : language.rawValue)
        f.unitsStyle = .full
        return f.localizedString(for: lastSync, relativeTo: Date())
    }

    private func buyPro() {
        Task {
            switch await storeManager.purchasePro() {
            case .success:
                WidgetCenter.shared.reloadAllTimelines()
                showSettingsToast(t(.proPurchased))
            case .pending:     showSettingsToast(t(.proPending))
            case .unavailable: showSettingsToast(t(.proLoadFailed))
            case .failed:      showSettingsToast(t(.proPurchaseFailed))
            case .cancelled:   break
            }
        }
    }

    private func restorePro() {
        isRestoring = true
        Task {
            await storeManager.restorePurchases()
            isRestoring = false
            if storeManager.isPro {
                WidgetCenter.shared.reloadAllTimelines()
                showSettingsToast(t(.proRestored))
            } else {
                showSettingsToast(t(.proRestoreFailed))
            }
        }
    }

    // MARK: - Settings Body
    var body: some View {
        NavigationStack {
            ZStack {
                background.appBg.ignoresSafeArea()
                ScrollViewReader { scrollProxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        QuietPageHeader(title: "Settings", guide: .settings)
                            .padding(.bottom, 20)

                        // APPEARANCE + KEY COLOR
                        qGroup {
                            qRow("sun-moon", t(.quietAppearance)) { EmptyView() }
                            HStack(spacing: 6) {
                                ForEach(["light", "dark", "system"], id: \.self) { mode in
                                    let on = appearanceMode == mode
                                    Button { setAppearance(mode) } label: {
                                        HStack(spacing: 5) {
                                            LucideIcon(mode == "light" ? "sun" : mode == "dark" ? "moon" : "monitor", size: 14)
                                            Text(appearanceLabel(mode))
                                                .font(AppFont.face(on ? .semiBold : .regular, size: 12))
                                                .lineLimit(1)
                                        }
                                        .foregroundStyle(on ? accentColor : background.subText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8).padding(.horizontal, 3)
                                        .background(on ? tokens.accentSurfaceOnCard : .clear,
                                                    in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                            .padding(.top, 3.1).padding(.bottom, 13.9)
                            qRow("palette", t(.quietKeyColor)) { rowValue(accent.label, chevron: false) }
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                                ForEach([ThemeAccent.green, .blue, .orange, .red, .purple, .yellow], id: \.self) { ac in
                                    let on = accent == ac
                                    Button {
                                        accent = ac
                                        saveAll()
                                    } label: {
                                        VStack(spacing: 7) {
                                            Circle()
                                                .fill(background.isDark ? ac.colorDark : ac.color)
                                                .frame(width: 22, height: 22)
                                                .overlay {
                                                    if on {
                                                        LucideIcon("check", size: 14)
                                                            .foregroundStyle(ThemeTokens(background: background, accent: ac).accentForeground)
                                                    }
                                                }
                                            Text(ac.label)
                                                .font(AppFont.face(.regular, size: 11))
                                                .foregroundStyle(on ? background.mainText : background.subText)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10).padding(.horizontal, 2)
                                        .background(on ? ThemeTokens(background: background, accent: ac).accentSurfaceOnCard : .clear,
                                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(ac.label)
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                            }
                            .padding(.bottom, 17.8)
                        }
                        .guideAnchor(.setAppearance)

                        // PREFERENCES
                        qSectionHead(t(.quietPreferences))
                        qGroup {
                            Button(action: onSetGoal) {
                                qRow("flag", t(.quietMonthlyGoal)) { rowValue(goalValueText) }
                            }
                            .buttonStyle(.plain)
                            .guideAnchor(.setGoal)
                            rowDivider
                            NavigationLink {
                                PastGoalsView(distanceUnit: distanceUnit, language: language,
                                              accentColor: accentColor, onChanged: onSettingsChanged)
                            } label: {
                                qRow("clock.arrow.circlepath", t(.pastGoalsTitle)) { rowValue("") }
                            }
                            .buttonStyle(.plain)
                            rowDivider
                            VStack(spacing: 0) {
                            Menu {
                                Picker("", selection: $distanceUnit) {
                                    ForEach(DistanceUnit.allCases, id: \.self) { unit in
                                        Text(unitName(unit)).tag(unit)
                                    }
                                }
                            } label: {
                                qRow("ruler", t(.quietDistanceUnit)) { rowValue(unitName(distanceUnit)) }
                            }
                            .buttonStyle(.plain)
                            .onChange(of: distanceUnit) { oldUnit, newUnit in
                                // 초기화처럼 저장소에서 다시 읽어 온 변화는 사용자가 고른 게 아니다 — 변환·저장하지 않는다
                                guard SharedDataManager.shared.getDistanceUnit() != newUnit else { return }
                                if goalType == .distance {
                                    // oldUnit 기준으로 변환 방향을 결정 — 이중 변환 방지
                                    let converted = oldUnit == .km
                                        ? goalTarget * DistanceUnit.mile.conversionFromKm
                                        : goalTarget / DistanceUnit.mile.conversionFromKm
                                    goalTarget = converted
                                    SharedDataManager.shared.saveGoal(type: goalType, target: converted, unit: newUnit)
                                }
                                saveAll()
                            }
                            rowDivider
                            Menu {
                                Picker("", selection: $language) {
                                    ForEach(AppLanguage.allCases, id: \.self) { lang in
                                        Text(lang.displayName).tag(lang)
                                    }
                                }
                            } label: {
                                qRow("languages", t(.languageSection)) { rowValue(language.displayName) }
                            }
                            .buttonStyle(.plain)
                            .onChange(of: language) { saveAll() }
                            }
                            .guideAnchor(.setUnitLanguage)
                            rowDivider
                            qRow("bell", t(.quietDailyReminder)) {
                                QuietToggle(isOn: $notificationSettings.isEnabled, accent: accentColor,
                                            off: background.lineColor, knob: background.cardBg,
                                            label: t(.quietDailyReminder))
                            }
                            .guideAnchor(.setReminder)
                            .onChange(of: notificationSettings.isEnabled) {
                                if notificationSettings.isEnabled {
                                    NotificationManager.shared.requestAuthorization { granted in
                                        if !granted {
                                            notificationSettings.isEnabled = false
                                            notifAuthStatus = t(.notifPermError)
                                        } else {
                                            notifAuthStatus = ""
                                        }
                                    }
                                }
                                saveAll()
                            }
                            if notificationSettings.isEnabled {
                                rowDivider
                                qRow("clock-3", t(.reminderTimeLabel)) {
                                    // 목업처럼 값 글자만 보이고, 누르면 시스템 시간 선택기가 열린다
                                    ZStack(alignment: .trailing) {
                                        DatePicker("", selection: reminderTimeBinding, displayedComponents: .hourAndMinute)
                                            .labelsHidden()
                                            .datePickerStyle(.compact)
                                            .tint(accentColor)
                                        // 시스템 선택기 위를 값 글자로 덮는다 (터치는 아래 선택기로 통과)
                                        rowValue(reminderTimeBinding.wrappedValue.formatted(date: .omitted, time: .shortened), chevron: false)
                                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                                            .background(background.cardBg)
                                            .allowsHitTesting(false)
                                    }
                                    .fixedSize()
                                    .clipped()
                                    .frame(height: 21)
                                }
                            }
                            if !notifAuthStatus.isEmpty {
                                rowDivider
                                Text(notifAuthStatus)
                                    .font(AppFont.face(.regular, size: 12))
                                    .foregroundColor(.red)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 12)
                            }
                        }

                        // CONNECTIONS
                        qSectionHead(t(.quietConnections))
                        qGroup {
                            Button(action: {
                                if HealthKitService.shared.hasRequestedAuthorization() {
                                    showHKGuideAlert = true
                                } else {
                                    isReconnecting = true
                                    HealthKitService.shared.requestAuthorization { granted in
                                        isReconnecting = false
                                        // 허용하자마자 기록을 가져온다
                                        if granted { onResyncAll() }
                                    }
                                }
                            }) {
                                qRow("heart", "Apple Health") {
                                    if isReconnecting {
                                        ProgressView().controlSize(.small)
                                    } else if HealthKitService.shared.hasRequestedAuthorization() {
                                        HStack(spacing: 5) {
                                            LucideIcon("check", size: 13)
                                            Text(t(.quietConnected)).font(AppFont.face(.regular, size: 12))
                                        }
                                        .foregroundColor(accentColor)
                                    } else {
                                        rowValue(t(.quietConnect))
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(isReconnecting)
                            .guideAnchor(.setHealth)
                            rowDivider
                            Button(action: onSyncHealthKit) {
                                qRow("refresh-cw", t(.lastSyncLabel)) {
                                    if isSyncing {
                                        HStack(spacing: 6) {
                                            ProgressView().controlSize(.small)
                                            Text(t(.syncingShort)).font(AppFont.face(.regular, size: 12))
                                                .foregroundColor(background.subText)
                                        }
                                    } else {
                                        rowValue(lastSyncText, chevron: false)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(isSyncing)
                            .accessibilityHint(t(.syncWithHealthKit))
                            .guideAnchor(.setSync)
                            rowDivider
                            Button(action: { showSourceFilterSheet = true }) {
                                qRow("list", L(.dataSourceButton, language)) { rowValue(sourceFilterSummary) }
                            }
                            .buttonStyle(.plain)
                            .guideAnchor(.setSources)
                        }
                        .guideAnchor(.setConnections)

                        // PRO
                        if !storeManager.isPro {
                            VStack(alignment: .leading, spacing: 0) {
                                HStack {
                                    Text(t(.quietProTitle))
                                        .font(AppFont.face(.semiBold, size: 16))
                                        .tracking(-0.3)
                                        .foregroundColor(background.mainText)
                                    Spacer()
                                    Text("PRO")
                                        .font(AppFont.mono(size: 11))
                                        .tracking(0.7)
                                        .foregroundColor(background.appBg)
                                        .padding(.horizontal, 5).padding(.vertical, 3)
                                        .background(RoundedRectangle(cornerRadius: 5).fill(background.mainText))
                                }
                                .padding(.bottom, 6)
                                Text(t(.quietProBody))
                                    .font(AppFont.face(.regular, size: 12))
                                    .foregroundColor(background.subText)
                                    .frame(maxWidth: 230, alignment: .leading)
                                HStack(spacing: 12) {
                                    Button(action: buyPro) {
                                        HStack(spacing: 7) {
                                            if storeManager.purchaseInProgress {
                                                ProgressView().tint(background.appBg).controlSize(.small)
                                            }
                                            Text(t(.proUpgradeButton)).font(AppFont.face(.medium, size: 13))
                                            if let price = storeManager.proProduct?.displayPrice {
                                                Text(price).font(AppFont.face(.regular, size: 13)).opacity(0.75)
                                            }
                                        }
                                        .foregroundColor(background.appBg)
                                        .padding(.horizontal, 13).padding(.vertical, 11)
                                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(background.mainText))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(storeManager.purchaseInProgress)
                                    Button(action: restorePro) {
                                        HStack(spacing: 5) {
                                            if isRestoring { ProgressView().controlSize(.mini) }
                                            Text(t(.proRestoreButton)).font(AppFont.face(.regular, size: 12))
                                        }
                                        .foregroundColor(background.subText)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(isRestoring)
                                }
                                .padding(.top, 14)
                            }
                            .padding(.horizontal, 18).padding(.vertical, 17)
                            .background(RoundedRectangle(cornerRadius: QuietStyle.cardRadius, style: .continuous)
                                .fill(tokens.accentSurfaceOnPaper))
                            .padding(.top, 21)
                        }

                        // WIDGET
                        qSectionHead(t(.settingSectionWidget))
                        qGroup {
                            NavigationLink {
                                WidgetDesignPickerView(
                                    selectedDesign: $selectedWidgetDesign,
                                    accent: accent,
                                    bg: background,
                                    distanceUnit: distanceUnit,
                                    language: language,
                                    isPro: storeManager.isPro,
                                    onChanged: saveAll
                                )
                            } label: {
                                qRow("square.grid.2x2", t(.widgetDesignSection)) {
                                    rowValue(selectedWidgetDesign.localizedLabel(lang: language))
                                }
                            }
                            .buttonStyle(.plain)
                            .guideAnchor(.setWidget)
                            rowDivider
                            if storeManager.isPro {
                                NavigationLink {
                                    PhotoGalleryView(accentColor: accentColor, bg: background, language: language)
                                } label: {
                                    qRow("photo.on.rectangle", t(.widgetBgSelectPhoto)) {
                                        HStack(spacing: 5) {
                                            if let thumb = widgetBgPreview {
                                                Image(uiImage: thumb)
                                                    .resizable().scaledToFill()
                                                    .frame(width: 36, height: 17).clipped()
                                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                            }
                                            rowValue("")
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            } else {
                                qRow("photo.on.rectangle", t(.widgetBgSelectPhoto)) {
                                    HStack(spacing: 5) {
                                        LucideIcon("lock-keyhole", size: 13)
                                        Text("Pro").font(AppFont.face(.regular, size: 12))
                                    }
                                    .foregroundColor(background.subText)
                                }
                                .opacity(0.65)
                            }
                        }

                        // ABOUT
                        qSectionHead(t(.settingSectionAbout))
                        qGroup {
                            qRow("info.circle", t(.versionLabel)) {
                                rowValue(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-", chevron: false)
                            }
                            if storeManager.isPro {
                                rowDivider
                                qRow("crown", t(.proUnlocked), titleColor: accentColor) { EmptyView() }
                            }
                            rowDivider
                            Button(action: { showOnboarding = true }) {
                                qRow("play.circle", t(.replayTutorial)) { rowValue("") }
                            }
                            .buttonStyle(.plain)
                            rowDivider
                            Button(action: {
                                WidgetCenter.shared.reloadAllTimelines()
                                showSettingsToast(t(.widgetRefreshed))
                            }) {
                                qRow("arrow.clockwise.circle", t(.forceRefreshWidget)) { EmptyView() }
                            }
                            .buttonStyle(.plain)
                            rowDivider
                            Button(action: { showResetConfirm = true }) {
                                qRow("trash", t(.resetDataButton), titleColor: Color(hex: "#C0392B")) { EmptyView() }
                            }
                            .buttonStyle(.plain)
                        }

                        Text(t(.quietFooter))
                            .font(AppFont.mono(size: 11))
                            .tracking(0.5)
                            .foregroundColor(background.subText)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 20)
                            .padding(.bottom, 20)

                        Color.clear.frame(height: tabBarHeight)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                }
                .guideScroll(scrollProxy, screen: .settings)
                }
            }
            .guideHost(screen: .settings, language: language)
            .onChange(of: syncResult) { _, result in
                if let result { showSettingsToast(result.message) }
            }
            .onAppear {
                widgetBgPreview = SharedDataManager.shared.loadWidgetBackgroundImage()
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showLocalHelpSheet = true }) {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(accent.color)
                    }
                }
            }
            .preferredColorScheme(background.colorScheme)
            .alert(t(.hkGuideAlertTitle), isPresented: $showHKGuideAlert) {
                Button(t(.hkGuideOpenButton)) {
                    if let url = URL(string: "x-apple-health://") {
                        UIApplication.shared.open(url)
                    }
                }
                Button(t(.cancelButton), role: .cancel) {}
            } message: {
                Text(t(.hkGuideAlertMessage))
            }
            .confirmationDialog(
                t(.resetConfirmMsg),
                isPresented: $showResetConfirm,
                titleVisibility: .visible
            ) {
                Button(t(.resetConfirmButton), role: .destructive) {
                    SharedDataManager.shared.resetAll()
                    // 이 화면이 들고 있던 값도 비운다 — 남아 있으면 다음 저장 때 되살아난다
                    selectedWidgetDesign = SharedDataManager.shared.getWidgetDesign()
                    workoutSourcePref = SharedDataManager.shared.getWorkoutSourcePreference()
                    widgetBgPreview = nil
                    onReset()
                }
                Button(t(.cancelButton), role: .cancel) {}
            }
            .overlay(alignment: .bottom) {
                if settingsShowToast {
                    Text(settingsToastMsg)
                        .font(AppFont.face(.medium, size: 14))
                        .foregroundColor(.white)
                        .padding(.horizontal, 24).padding(.vertical, 12)
                        .background(Color.black.opacity(0.78))
                        .cornerRadius(24)
                        .padding(.bottom, tabBarHeight + 8)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: settingsShowToast)
            .sheet(isPresented: $showSourceFilterSheet) {
                DataSourceFilterView(
                    pref: workoutSourcePref,
                    language: language,
                    accentColor: accentColor
                ) { updatedPref in
                    workoutSourcePref = updatedPref
                    SharedDataManager.shared.saveWorkoutSourcePreference(updatedPref)
                    onSettingsChanged()
                    onResyncAll()
                }
            }
            .sheet(isPresented: $showLocalHelpSheet) {
                HelpView(language: language,
                         cAccent: accentColor,
                         cBg: background.appBg,
                         cCard: background.cardBg,
                         cText: background.mainText,
                         cSub: background.subText)
            }
        }
    }

    private func formatGoalLabel() -> String {
        switch goalType {
        case .distance: return "\(goalNumberText(goalTarget))\(distanceUnit.symbol)"
        case .calories: return "\(goalNumberText(goalTarget))kcal"
        case .duration: return "\(goalNumberText(goalTarget))\(t(.durationUnit))"
        }
    }

    private func showSettingsToast(_ msg: String) {
        settingsToastMsg = msg
        withAnimation { settingsShowToast = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation { settingsShowToast = false }
        }
    }
}

// MARK: - 위젯 디자인 선택 뷰 (실제 위젯 뷰로 미리보기)

struct WidgetDesignPickerView: View {
    @Binding var selectedDesign: WidgetDesign
    let accent: ThemeAccent
    let bg: ThemeBackground
    let distanceUnit: DistanceUnit
    let language: AppLanguage
    let isPro: Bool
    var onChanged: () -> Void

    @State private var smallDesign: SmallWidgetDesign = SharedDataManager.shared.getSmallWidgetDesign()
    @State private var appearance: WidgetAppearance = SharedDataManager.shared.getWidgetAppearance()
    /// 홈 화면에 올라가 있는 위젯 크기 (nil = 아직 확인 전)
    @State private var installedFamilies: Set<WidgetFamily>?

    private var data: QuietWidgetData {
        let mgr = SharedDataManager.shared
        return QuietWidgetData(stats: mgr.getMonthlyStats(), date: Date(), distanceUnit: distanceUnit,
                               language: language, runFrequency: mgr.getRunFrequency())
    }
    private var palette: QuietWidgetPalette {
        QuietWidgetPalette(background: appearance.background(bg), accent: accent)
    }

    var body: some View {
        let d = data, p = palette
        Form {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    QuietWidgetPreview(size: .medium, palette: p, scale: 0.84) {
                        QuietMediumWidget(design: selectedDesign.effective(isPro: isPro), d: d, p: p)
                    }
                    QuietWidgetPreview(size: .small, palette: p, scale: 0.84) {
                        QuietSmallWidget(design: smallDesign.effective(isPro: isPro), d: d, p: p)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .listRowBackground(bg.appBg)
            }

            Section {
                Picker(L(.widgetAppearanceTitle, language), selection: $appearance) {
                    ForEach(WidgetAppearance.allCases, id: \.self) { value in
                        Text(value.localizedLabel(lang: language)).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: appearance) {
                    SharedDataManager.shared.saveWidgetAppearance(appearance)
                    onChanged()
                }
            } header: {
                Text(L(.widgetAppearanceTitle, language))
            } footer: {
                Text(L(.widgetAppearanceFooter, language))
            }

            Section {
                ForEach(WidgetDesign.allCases, id: \.self) { design in
                    row(label: design.localizedLabel(lang: language),
                        selected: selectedDesign == design,
                        locked: design.requiresPro && !isPro) {
                        selectedDesign = design
                        SharedDataManager.shared.saveWidgetDesign(design)
                        onChanged()
                    } preview: {
                        QuietWidgetPreview(size: .medium, palette: p, scale: 0.3) {
                            QuietMediumWidget(design: design, d: d, p: p)
                        }
                    }
                }
            } header: {
                Text(L(.widgetSizeMedium, language))
            } footer: {
                notAddedFooter(.systemMedium)
            }

            Section {
                ForEach(SmallWidgetDesign.allCases, id: \.self) { design in
                    row(label: design.localizedLabel(lang: language),
                        selected: smallDesign == design,
                        locked: design.requiresPro && !isPro) {
                        smallDesign = design
                        SharedDataManager.shared.saveSmallWidgetDesign(design)
                        onChanged()
                    } preview: {
                        QuietWidgetPreview(size: .small, palette: p, scale: 0.3) {
                            QuietSmallWidget(design: design, d: d, p: p)
                        }
                        .frame(width: 364 * 0.3, alignment: .leading)
                    }
                }
            } header: {
                Text(L(.widgetSizeSmall, language))
            } footer: {
                notAddedFooter(.systemSmall)
            }

            Section {
                row(label: L(.widgetDesignMonth, language), selected: isPro, locked: !isPro) {
                } preview: {
                    QuietWidgetPreview(size: .large, palette: p, scale: 0.3) {
                        QuietLargeWidget(d: d, p: p)
                    }
                    .frame(width: 364 * 0.3, alignment: .leading)
                }
            } header: {
                Text(L(.widgetSizeLarge, language))
            } footer: {
                notAddedFooter(.systemLarge)
            }
        }
        .navigationTitle(L(.widgetDesignSection, language))
        .navigationBarTitleDisplayMode(.inline)
        .task { refreshInstalledFamilies() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            refreshInstalledFamilies()
        }
    }

    /// 그 크기의 위젯이 홈 화면에 없으면 추가 방법을 안내한다.
    @ViewBuilder private func notAddedFooter(_ family: WidgetFamily) -> some View {
        if let installed = installedFamilies, !installed.contains(family) {
            Label(L(.widgetNotAdded, language), systemImage: "plus.square.dashed")
                .font(.footnote)
        }
    }

    private func refreshInstalledFamilies() {
        WidgetCenter.shared.getCurrentConfigurations { result in
            guard case .success(let infos) = result else { return }
            let families = Set(infos.filter { $0.kind == "MotivationRunWidget" }.map(\.family))
            DispatchQueue.main.async { installedFamilies = families }
        }
    }

    private func row<P: View>(label: String, selected: Bool, locked: Bool,
                              action: @escaping () -> Void, @ViewBuilder preview: () -> P) -> some View {
        Button {
            guard !locked else { return }
            action()
        } label: {
            HStack(spacing: 14) {
                preview()
                    .opacity(locked ? 0.5 : 1)
                Text(label)
                    .foregroundColor(locked ? .secondary : .primary)
                Spacer()
                if locked {
                    Text(L(.widgetProOnly, language).uppercased())
                        .font(AppFont.mono(size: 9, medium: true))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: "#20262B")))
                } else if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(ThemeTokens(background: bg, accent: accent).accentColor)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - 위젯 배경 이미지 크롭 뷰

struct WidgetImageCropView: View {
    @Environment(\.dismiss) var dismiss
    let image: UIImage
    let accentColor: Color
    let language: AppLanguage
    var onSave: (UIImage) -> Void

    // Medium 위젯 비율
    private let cropAspect: CGFloat = 360.0 / 169.0

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var currentCropW: CGFloat = 400  // 실제 화면 크롭 폭 (renderCrop 동기화용)

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                GeometryReader { geo in
                    let cropW = geo.size.width - 32
                    let cropH = cropW / cropAspect
                    let fill  = fillSize(cropW: cropW, cropH: cropH)
                    let imgW  = fill.width * scale
                    let imgH  = fill.height * scale

                    VStack(spacing: 16) {
                        Text(L(.widgetCropHint, language))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.6))

                        ZStack {
                            Image(uiImage: image)
                                .resizable()
                                .frame(width: imgW, height: imgH)
                                .offset(offset)

                            CropOverlay(cropW: cropW, cropH: cropH)
                        }
                        .frame(width: cropW, height: cropH)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture()
                                .onChanged { v in
                                    offset = CGSize(
                                        width: lastOffset.width + v.translation.width,
                                        height: lastOffset.height + v.translation.height
                                    )
                                }
                                .onEnded { _ in
                                    clampOffset(cropW: cropW, cropH: cropH)
                                }
                        )
                        .simultaneousGesture(
                            MagnifyGesture()
                                .onChanged { v in
                                    scale = min(max(lastScale * v.magnification, 1.0), 5.0)
                                }
                                .onEnded { _ in
                                    lastScale = scale
                                    clampOffset(cropW: cropW, cropH: cropH)
                                }
                        )
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .onAppear { currentCropW = cropW }
                    .onChange(of: geo.size) { currentCropW = geo.size.width - 32 }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L(.cancelButton, language)) { dismiss() }
                        .foregroundColor(.white.opacity(0.8))
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L(.widgetCropDone, language)) {
                        onSave(renderCrop())
                        dismiss()
                    }
                    .bold()
                    .foregroundColor(accentColor)
                }
            }
        }
    }

    // MARK: - 이미지가 크롭 영역을 꽉 채우는 크기 (aspect fill, scale=1 기준)

    private func fillSize(cropW: CGFloat, cropH: CGFloat) -> CGSize {
        let imgAspect = image.size.width / image.size.height
        let cAspect   = cropW / cropH
        if imgAspect > cAspect {
            // 이미지가 더 넓음 → 높이 맞춤
            return CGSize(width: cropH * imgAspect, height: cropH)
        } else {
            // 이미지가 더 좁거나 같음 → 너비 맞춤
            return CGSize(width: cropW, height: cropW / imgAspect)
        }
    }

    // MARK: - 바운드 클램핑 (이미지가 크롭 영역 바깥으로 나가지 않게)

    private func clampOffset(cropW: CGFloat, cropH: CGFloat) {
        let fill = fillSize(cropW: cropW, cropH: cropH)
        let imgW = fill.width * scale
        let imgH = fill.height * scale
        let maxX = max((imgW - cropW) / 2, 0)
        let maxY = max((imgH - cropH) / 2, 0)
        withAnimation(.easeOut(duration: 0.2)) {
            offset.width  = min(max(offset.width, -maxX), maxX)
            offset.height = min(max(offset.height, -maxY), maxY)
        }
        lastOffset = offset
    }

    // MARK: - 크롭 렌더링

    private func renderCrop() -> UIImage {
        let cropW = currentCropW
        let cropH = cropW / cropAspect

        let fill = fillSize(cropW: cropW, cropH: cropH)
        let imgW = fill.width * scale
        let imgH = fill.height * scale

        // 이미지 중심은 크롭 중심에서 offset만큼 이동
        // → 이미지 draw origin = (cropW/2 - imgW/2 + offset.width,
        //                         cropH/2 - imgH/2 + offset.height)
        let drawX = (cropW - imgW) / 2 + offset.width
        let drawY = (cropH - imgH) / 2 + offset.height

        // UIGraphicsImageRenderer로 크롭 — orientation 자동 반영
        let outputSize = CGSize(width: cropW, height: cropH)
        let renderer = UIGraphicsImageRenderer(size: outputSize)
        return renderer.image { _ in
            image.draw(in: CGRect(x: drawX, y: drawY, width: imgW, height: imgH))
        }
    }
}

// MARK: - 크롭 오버레이 (반투명 마스크 + 테두리)

private struct CropOverlay: View {
    let cropW: CGFloat
    let cropH: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .strokeBorder(Color.white.opacity(0.7), lineWidth: 2)
            .frame(width: cropW, height: cropH)
            .allowsHitTesting(false)
    }
}

// MARK: - DataSourceFilterView

struct DataSourceFilterView: View {
    @Environment(\.dismiss) private var dismiss
    let initialPref: WorkoutSourcePreference
    let language: AppLanguage
    let accentColor: Color
    var onSave: (WorkoutSourcePreference) -> Void

    @State private var availableSources: [(name: String, bundleID: String)] = []
    @State private var selectedBundleIDs: Set<String>
    @State private var isLoading = true

    init(pref: WorkoutSourcePreference, language: AppLanguage,
         accentColor: Color, onSave: @escaping (WorkoutSourcePreference) -> Void) {
        self.initialPref = pref
        self.language = language
        self.accentColor = accentColor
        self.onSave = onSave
        self._selectedBundleIDs = State(initialValue: Set(pref.allowedBundleIDs))
    }

    private var allSelected: Bool { selectedBundleIDs.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        selectedBundleIDs = []
                    } label: {
                        HStack {
                            Text(L(.dataSourceAll, language))
                                .foregroundColor(.primary)
                            Spacer()
                            if allSelected {
                                Image(systemName: "checkmark")
                                    .foregroundColor(accentColor)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                if isLoading {
                    Section {
                        HStack {
                            ProgressView()
                            Text(L(.dataSourceLoading, language))
                                .foregroundColor(.secondary)
                                .padding(.leading, 8)
                        }
                    }
                } else {
                    Section {
                        ForEach(availableSources, id: \.bundleID) { source in
                            Button {
                                if selectedBundleIDs.contains(source.bundleID) {
                                    selectedBundleIDs.remove(source.bundleID)
                                } else {
                                    selectedBundleIDs.insert(source.bundleID)
                                }
                            } label: {
                                HStack {
                                    Text(source.name)
                                        .foregroundColor(.primary)
                                    Spacer()
                                    if selectedBundleIDs.contains(source.bundleID) {
                                        Image(systemName: "checkmark")
                                            .foregroundColor(accentColor)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    } header: {
                        Text(L(.dataSourceSectionHeader, language))
                    } footer: {
                        Text(L(.dataSourceFooter, language))
                            .font(.system(size: 12))
                    }
                }
            }
            .navigationTitle(L(.dataSourceTitle, language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(L(.cancelButton, language)) { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L(.saveButton, language)) {
                        let pref = WorkoutSourcePreference(
                            allowedBundleIDs: Array(selectedBundleIDs),
                            isConfigured: true
                        )
                        onSave(pref)
                        dismiss()
                    }
                    .bold()
                }
            }
            .onAppear {
                HealthKitService.shared.fetchAvailableRunningSources { sources in
                    availableSources = sources
                    isLoading = false
                }
            }
        }
    }
}

// MARK: - 지난 목표 (설정 > 지난 목표)

/// 지난 달들의 목표를 보고, 한 달씩 고친다. 이번 달 목표는 바뀌지 않는다.
struct PastGoalsView: View {
    let distanceUnit: DistanceUnit
    let language: AppLanguage
    let accentColor: Color
    var onChanged: () -> Void
    /// 보여 줄 지난 달 수
    var monthCount = 12

    /// 저장 후 목록을 다시 그리기 위한 값
    @State private var revision = 0
    @State private var editingMonth: Date?

    private func t(_ key: LK) -> String { L(key, language) }

    private var months: [Date] {
        let cal = Calendar.current
        let start = cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()
        return (1...monthCount).compactMap { cal.date(byAdding: .month, value: -$0, to: start) }
    }

    private func goal(for month: Date) -> (type: GoalType, target: Double) {
        SharedDataManager.shared.goal(forYear: Calendar.current.component(.year, from: month),
                                      month: Calendar.current.component(.month, from: month),
                                      displayUnit: distanceUnit)
    }

    private func monthTitle(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = language.locale
        f.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return f.string(from: date)
    }

    private func number(_ v: Double) -> String {
        v.rounded() == v ? String(format: "%.0f", v) : String(format: "%.1f", v)
    }

    private func valueText(_ g: (type: GoalType, target: Double)) -> String {
        "\(number(g.target)) \(g.type.displayUnit(distanceUnit: distanceUnit, lang: language))"
    }

    var body: some View {
        Form {
            Section {
                ForEach(months, id: \.self) { month in
                    let g = goal(for: month)
                    Button { editingMonth = month } label: {
                        HStack {
                            Text(monthTitle(month)).foregroundColor(.primary)
                            Spacer()
                            Text(valueText(g)).foregroundColor(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(Color(.tertiaryLabel))
                        }
                    }
                }
            } footer: {
                Text(t(.pastGoalsFooter))
            }
        }
        .id(revision)
        .navigationTitle(t(.pastGoalsTitle))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: Binding(get: { editingMonth.map { IdentifiedMonth(date: $0) } },
                             set: { editingMonth = $0?.date })) { item in
            let g = goal(for: item.date)
            GoalSettingView(goalType: g.type, goalInput: number(g.target), frequency: .daily,
                            distanceUnit: distanceUnit, language: language,
                            pastMonthTitle: monthTitle(item.date)) { type, target, _ in
                SharedDataManager.shared.setPastGoal(forMonth: item.date, type: type,
                                                     target: target, unit: distanceUnit)
                revision += 1
                onChanged()
            }
        }
    }

    private struct IdentifiedMonth: Identifiable { let date: Date; var id: Date { date } }
}

// MARK: - CalendarView

struct CalendarView: View {
    let themeAccent: ThemeAccent
    let themeBackground: ThemeBackground
    let distanceUnit: DistanceUnit
    let appLanguage: AppLanguage
    let allSessions: [RunSession]
    let goalType: GoalType
    let goalTarget: Double
    var goalHistory: [GoalHistoryEntry] = []
    var tabBarHeight: CGFloat = 0

    @State private var selectedDate: Date = Date()
    @State private var displayMonth: Date = Date()

    private func t(_ key: LK) -> String { L(key, appLanguage) }
    private var cAccent: Color  { themeBackground.isDark ? themeAccent.colorDark : themeAccent.color }
    private var cBg:     Color  { themeBackground.appBg }
    private var cCard:   Color  { themeBackground.cardBg }
    private var cText:   Color  { themeBackground.mainText }
    private var cSub:    Color  { themeBackground.subText }

    var body: some View {
        NavigationStack {
            ZStack {
                cBg.ignoresSafeArea()

                ScrollViewReader { scrollProxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        QuietPageHeader(title: "Calendar", guide: .calendar)
                            .padding(.bottom, 14.1)
                        VStack(spacing: 0) {
                            monthPicker
                                .padding(.horizontal, 3)
                                .guideAnchor(.calMonth)
                                .padding(.bottom, 10.3)
                            VStack(spacing: 0) {
                                weekdayHeader
                                    .padding(.top, 4)
                                    .padding(.bottom, 12.3)
                                calendarGrid
                                calendarLegend
                                    .padding(.horizontal, 3)
                                    .padding(.top, 14.7)
                            }
                            .guideAnchor(.calGrid)
                        }
                        .padding(.top, 16)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 13)
                        .background(cCard, in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius))

                        monthSummary
                            .guideAnchor(.calSummary)
                            .padding(.top, 18)

                        selectedDateSessions
                            .guideAnchor(.calDay)
                            .padding(.top, 23.3)

                        Color.clear.frame(height: tabBarHeight + 8)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                }
                .background(cBg)
                .guideScroll(scrollProxy, screen: .calendar)
                }
            }
            .guideHost(screen: .calendar, language: appLanguage)
            .navigationTitle("Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .preferredColorScheme(themeBackground.colorScheme)
            .onAppear { focusLastWorkoutOfMonth() }
            .onChange(of: displayMonth) { focusLastWorkoutOfMonth() }
            .onChange(of: allSessions.count) { focusLastWorkoutOfMonth() }
        }
    }

    private var monthPicker: some View {
        HStack {
            Text(monthYearString(displayMonth))
                .font(AppFont.face(.medium, size: 15))
                .foregroundStyle(cText)
            Spacer()
            HStack(spacing: 14) {
                Button(action: previousMonth) { LucideIcon("chevron-left", size: 16).frame(height: 30).contentShape(Rectangle()) }
                    .accessibilityLabel(t(.sharePrevious))
                Button(action: nextMonth) { LucideIcon("chevron-right", size: 16).frame(height: 30).contentShape(Rectangle()) }
                    .accessibilityLabel(t(.shareNext))
                    .disabled(!canGoToNextMonth())
                    .opacity(canGoToNextMonth() ? 1 : 0.35)
            }
            .foregroundStyle(cSub)
        }
        .buttonStyle(.plain)
    }

    private var weekdayHeader: some View {
        let labels = weekdayLabels()
        return HStack(spacing: 4) {
            ForEach(Array(labels.enumerated()), id: \.offset) { _, label in
                Text(label)
                    .font(AppFont.face(.regular, size: 11))
                    .foregroundColor(cSub)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var calendarGrid: some View {
        let days = getDaysInMonth()
        let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        return LazyVGrid(columns: cols, spacing: 4) {
            ForEach(days, id: \.id) { day in
                if let date = day.date {
                    let km = distanceKm(for: date)
                    let isSelected = isSameDay(date, selectedDate)
                    Button { selectedDate = date } label: {
                        Text("\(day.number)")
                            .font(AppFont.face(isSelected ? .semiBold : .regular, size: 12))
                            .foregroundStyle(intensityText(km: km))
                            .frame(maxWidth: .infinity, minHeight: 39)
                            .background(intensityFill(km: km), in: RoundedRectangle(cornerRadius: 12))
                            .overlay {
                                if isSelected {
                                    RoundedRectangle(cornerRadius: 12).strokeBorder(cText, lineWidth: 2)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                } else {
                    Color.clear.frame(height: 39)
                }
            }
        }
    }

    private var monthSessions: [RunSession] {
        allSessions.filter { Calendar.current.isDate($0.date, equalTo: displayMonth, toGranularity: .month) }
    }

    /// 뛴 거리에 따라 진해지는 3단계 (< 3 · < 6 · 6+, 표시 단위 기준)
    private func intensityLevel(km: Double) -> Int {
        guard km > 0 else { return 0 }
        let display = km * distanceUnit.conversionFromKm
        return display < 3 ? 1 : (display < 6 ? 2 : 3)
    }

    private func intensityFill(km: Double) -> Color {
        switch intensityLevel(km: km) {
        case 1: return cAccent.opacity(0.25)
        case 2: return cAccent.opacity(0.55)
        case 3: return cAccent
        default: return .clear
        }
    }

    private func intensityText(km: Double) -> Color {
        switch intensityLevel(km: km) {
        case 1: return themeBackground.isDark ? .white.opacity(0.9) : cText
        case 2, 3: return ThemeTokens(background: themeBackground, accent: themeAccent).accentForeground
        default: return cText
        }
    }

    private var calendarLegend: some View {
        let activeDays = Set(monthSessions.map { Calendar.current.component(.day, from: $0.date) }).count
        let unit = distanceUnit.symbol
        let levels: [(Color, String)] = [(cAccent.opacity(0.25), "< 3\(unit)"),
                                         (cAccent.opacity(0.55), "< 6\(unit)"),
                                         (cAccent, "6+\(unit)")]
        return HStack(spacing: 10) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3).fill(item.0).frame(width: 10, height: 10)
                    Text(item.1)
                }
            }
            Spacer()
            Text(String(format: t(.quietActiveDaysFmt), activeDays))
        }
        .font(AppFont.caption())
        .foregroundStyle(cSub)
    }

    private var monthSummary: some View {
        let sessions = monthSessions
        let totals = ShareTotals(sessions)
        let goal = SharedDataManager.resolvedGoal(for: displayMonth, history: goalHistory,
            currentType: goalType, currentTarget: goalTarget, unit: distanceUnit)
        let progress = ShareGoalProgress.make(type: goal.type, target: goal.target, totals: totals, unit: distanceUnit)
        return HStack(alignment: .top) {
            calendarStat(String(format: "%.1f", totals.distanceKm * distanceUnit.conversionFromKm), unit: distanceUnit.symbol,
                         label: t(.dashboardTotalDistance))
            Spacer(minLength: 8)
            calendarStat("\(sessions.count)", unit: t(.quietRunsUnit), label: t(.thisMonthActivities))
            Spacer(minLength: 8)
            calendarStat("\(progress.percent)", unit: "%", label: t(.quietGoalLabel))
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(ThemeTokens(background: themeBackground, accent: themeAccent).accentSurface,
                    in: RoundedRectangle(cornerRadius: 16))
    }

    private func calendarStat(_ value: String, unit: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(AppFont.caption()).foregroundStyle(cSub).lineLimit(1).minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(AppFont.scaled(.semiBold, size: 18, relativeTo: .title2)).tracking(-0.6).foregroundStyle(cText)
                    .lineLimit(1).minimumScaleFactor(0.7)
                if !unit.isEmpty { Text(unit).font(AppFont.caption()).foregroundStyle(cSub) }
            }
        }
    }

    /// Run number within its month (oldest = 1), as in the Log
    private func monthRunNumber(_ session: RunSession) -> Int {
        let cal = Calendar.current
        let month = allSessions.filter { cal.isDate($0.date, equalTo: session.date, toGranularity: .month) }
            .sorted { $0.date < $1.date }
        return (month.firstIndex { $0.id == session.id } ?? 0) + 1
    }

    private var selectedDateSessions: some View {
        let sessions = sessionsForSelectedDate
        let f = DateFormatter()
        f.locale = appLanguage.locale
        f.setLocalizedDateFormatFromTemplate("EEEMMMMd")
        let dateLabel = f.string(from: selectedDate)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(dateLabel)
                    .font(AppFont.face(.semiBold, size: 15))
                    .tracking(-0.3)
                    .foregroundColor(cText)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !sessions.isEmpty {
                    Text(sessions.count == 1 ? t(.dayRunsTitleOne) : String(format: t(.dayRunsTitleFmt), sessions.count))
                        .font(AppFont.caption())
                        .foregroundColor(cSub)
                }
            }

            if sessions.isEmpty {
                Text(t(.quietNoRunsDay))
                    .font(AppFont.callout())
                    .foregroundColor(cSub)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .padding(.horizontal, 16)
                    .background(cCard, in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(sessions.enumerated()), id: \.element.id) { index, session in
                        NavigationLink {
                            RunSessionDetailView(
                                session: session,
                                runNumber: monthRunNumber(session),
                                distanceUnit: distanceUnit,
                                appLanguage: appLanguage,
                                themeAccent: themeAccent,
                                themeBackground: themeBackground,
                                backLabel: "Calendar"
                            )
                        } label: {
                            RunSessionCard(
                                session: session,
                                runNumber: monthRunNumber(session),
                                distanceUnit: distanceUnit,
                                language: appLanguage,
                                themeBackground: themeBackground,
                                cAccent: cAccent, cCard: cCard, cText: cText, cSub: cSub,
                                grouped: true
                            )
                        }
                        .buttonStyle(.plain)
                        if index < sessions.count - 1 {
                            Rectangle().fill(themeBackground.lineColor).frame(height: 1)
                        }
                    }
                }
                .padding(.horizontal, 15)
                .background(cCard, in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius))
            }
        }
    }

    // MARK: - Helpers

    private func getDaysInMonth() -> [DayData] {
        let cal = Calendar.current
        guard let range = cal.range(of: .day, in: .month, for: displayMonth),
              let firstOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: displayMonth)) else {
            return []
        }
        let numDays = range.count
        let firstWeekday = cal.component(.weekday, from: firstOfMonth) - 1

        var days: [DayData] = []
        for _ in 0..<firstWeekday {
            days.append(DayData(number: 0, date: nil, isCurrentMonth: false))
        }
        for day in 1...numDays {
            if let date = cal.date(byAdding: .day, value: day - 1, to: firstOfMonth) {
                days.append(DayData(number: day, date: date, isCurrentMonth: true))
            }
        }
        let remaining = (7 - (days.count % 7)) % 7
        for _ in 0..<remaining {
            days.append(DayData(number: 0, date: nil, isCurrentMonth: false))
        }
        return days
    }

    private func distanceKm(for date: Date) -> Double {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return allSessions
            .filter { cal.dateComponents([.year, .month, .day], from: $0.date) == comps }
            .reduce(0) { $0 + $1.distanceKm }
    }

    private func isSameDay(_ a: Date, _ b: Date) -> Bool {
        let cal = Calendar.current
        return cal.dateComponents([.year, .month, .day], from: a) ==
               cal.dateComponents([.year, .month, .day], from: b)
    }

    private func isToday(_ date: Date) -> Bool {
        isSameDay(date, Date())
    }

    private func focusLastWorkoutOfMonth() {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month], from: displayMonth)
        let inMonth = allSessions.filter { cal.dateComponents([.year, .month], from: $0.date) == comps }
        selectedDate = inMonth.max(by: { $0.date < $1.date })?.date ?? displayMonth
    }

    private var sessionsForSelectedDate: [RunSession] {
        allSessions.filter { isSameDay($0.date, selectedDate) }.sorted { $0.date > $1.date }
    }

    private func currentStreak() -> Int { streakFromSessions(allSessions) }

    private func monthYearString(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = appLanguage.locale
        f.dateFormat = t(.monthYearDateFormat)
        return f.string(from: date)
    }

    private func weekdayLabels() -> [String] {
        var cal = Calendar.current
        cal.locale = appLanguage.locale
        return cal.veryShortStandaloneWeekdaySymbols
    }

    private func previousMonth() {
        let cal = Calendar.current
        if let d = cal.date(byAdding: .month, value: -1, to: displayMonth) { displayMonth = d }
    }

    private func nextMonth() {
        let cal = Calendar.current
        if let d = cal.date(byAdding: .month, value: 1, to: displayMonth) { displayMonth = d }
    }

    private func canGoToNextMonth() -> Bool {
        let cal = Calendar.current
        let now = Date()
        let d = cal.dateComponents([.year, .month], from: displayMonth)
        let n = cal.dateComponents([.year, .month], from: now)
        return (d.year! < n.year!) || (d.year! == n.year! && d.month! < n.month!)
    }
}

struct DayData: Identifiable {
    let id = UUID()
    let number: Int
    let date: Date?
    let isCurrentMonth: Bool
}
