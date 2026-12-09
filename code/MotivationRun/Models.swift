//
//  Models.swift
//  MotivationRun
//
//  ⚠️ 메인 앱 타겟 + 위젯 타겟 양쪽 Target Membership 체크 필수

import Foundation
import SwiftUI
import UIKit

// MARK: - Color Hex Extension (shared: main app + widget targets)

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard h.count == 6 else { self.init(.clear); return }
        var rgb: UInt64 = 0
        guard Scanner(string: h).scanHexInt64(&rgb) else { self.init(.clear); return }
        self.init(
            red:   Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8)  & 0xFF) / 255,
            blue:  Double( rgb        & 0xFF) / 255
        )
    }
}

// MARK: - 날짜 유틸 (shared: main app + widget targets)

/// 주어진 기준일을 포함하여 이번 달 남은 일수 반환 (오늘 포함, 최소 1)
func remainingDaysInMonth(from date: Date, calendar: Calendar = .current) -> Int {
    let startOfDay = calendar.startOfDay(for: date)
    guard let startOfThisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: startOfDay)),
          let startOfNextMonth  = calendar.date(byAdding: .month, value: 1, to: startOfThisMonth) else {
        return 1
    }
    return max(calendar.dateComponents([.day], from: startOfDay, to: startOfNextMonth).day ?? 1, 1)
}

// MARK: - AppLanguage

enum AppLanguage: String, Codable, CaseIterable {
    case english = "en"
    case korean  = "ko"
    case german  = "de"
    case french  = "fr"
    case chinese = "zh"
    case spanish = "es"

    var displayName: String {
        switch self {
        case .english: return "English"
        case .korean:  return "한국어"
        case .german:  return "Deutsch"
        case .french:  return "Français"
        case .chinese: return "中文"
        case .spanish: return "Español"
        }
    }

    var locale: Locale { Locale(identifier: rawValue) }
}

// MARK: - GoalType

enum GoalType: String, Codable, CaseIterable {
    case distance  // "km" or "mi"
    case calories  // "kcal"
    case duration  // "hr"

    /// 내부 저장 단위 (표시 레이어에서 변환)
    var unit: String {
        switch self {
        case .distance: return "km"
        case .calories: return "kcal"
        case .duration: return "hr"
        }
    }

    func localizedDisplayName(lang: AppLanguage) -> String {
        switch self {
        case .distance: return L(.goalTypeDistance, lang)
        case .calories: return L(.goalTypeCalories, lang)
        case .duration: return L(.goalTypeDuration, lang)
        }
    }

    /// 표시 단위 (거리는 distanceUnit에 따라 km 또는 mi, 시간은 언어별)
    func displayUnit(distanceUnit: DistanceUnit, lang: AppLanguage = .english) -> String {
        switch self {
        case .distance: return distanceUnit.symbol
        case .calories: return "kcal"
        case .duration: return L(.durationUnit, lang)
        }
    }

    /// 기본 목표값: distance=100km / calories=10000kcal / duration=10시간(hour)
    var defaultTarget: Double {
        switch self {
        case .distance: return 100
        case .calories: return 10000
        case .duration: return 10
        }
    }
}

// MARK: - RunFrequency

enum RunFrequency: Int, Codable, CaseIterable {
    case daily      = 1
    case everyOther = 2
    case every3Days = 3

    func localizedLabel(lang: AppLanguage) -> String {
        switch self {
        case .daily:      return L(.freqDailyLabel, lang)
        case .everyOther: return L(.freqEveryOtherLabel, lang)
        case .every3Days: return L(.freqEvery3DaysLabel, lang)
        }
    }

    /// "매일 러닝 시" / "Daily run" 형태 (카드 우측 & 위젯에 사용)
    func localizedRunLabel(lang: AppLanguage) -> String {
        switch self {
        case .daily:      return L(.freqDailyRun, lang)
        case .everyOther: return L(.freqEveryOtherRun, lang)
        case .every3Days: return L(.freqEvery3DaysRun, lang)
        }
    }

    /// 남은 일수를 기준으로 예상 러닝 횟수 반환 (최소 1.0)
    func expectedSessions(remainingDays: Int) -> Double {
        max(Double(remainingDays) / Double(rawValue), 1.0)
    }
}

// MARK: - DistanceUnit

enum DistanceUnit: String, Codable, CaseIterable {
    case km, mile

    func localizedLabel(lang: AppLanguage) -> String {
        self == .km ? L(.unitKilometer, lang) : L(.unitMile, lang)
    }

    var symbol: String {
        switch self {
        case .km:   return "km"
        case .mile: return "mi"
        }
    }

    /// 킬로미터 → 선택 단위 변환 계수
    var conversionFromKm: Double {
        self == .mile ? 0.621371 : 1.0
    }
}

// MARK: - ThemeAccent

enum ThemeAccent: String, Codable, CaseIterable {
    case blue, green, orange, red, purple, yellow

    var label: String {
        switch self {
        case .blue:   return "Blue"
        case .green:  return "Green"
        case .orange: return "Orange"
        case .red:    return "Red"
        case .purple: return "Purple"
        case .yellow: return "Yellow"
        }
    }

    // Quiet Performance: selected blue, with equally restrained alternatives.
    var lightHex: String {
        switch self {
        case .blue: return "#3C53A3"
        case .green: return "#376A65"
        case .orange: return "#A55B2F"
        case .red: return "#A44748"
        case .purple: return "#7062A3"
        case .yellow: return "#856B16"
        }
    }
    var darkHex: String {
        switch self {
        case .blue: return "#A2B1E2"
        case .green: return "#8ABFB5"
        case .orange: return "#E6AA80"
        case .red: return "#E59A9B"
        case .purple: return "#BAACE4"
        case .yellow: return "#DFC86C"
        }
    }
    var color: Color { Color(hex: lightHex) }
    var colorDark: Color { Color(hex: darkHex) }
    var containerColor: Color { ThemeTokens(background: .white, accent: self).accentSurface }
    var foregroundColor: Color { .white }
}

// MARK: - ThemeBackground

/// 홈 화면 위젯의 밝기. 자동이면 앱 테마를 따르고, 배경 사진이 있으면 사진 밝기를 따른다.
/// 포인트 색상은 따로 고르지 않고 설정의 포인트 색상을 쓴다.
enum WidgetAppearance: String, Codable, CaseIterable {
    case auto, light, dark

    /// 사진이 없을 때 위젯 배경·글자에 쓸 테마
    func background(_ app: ThemeBackground) -> ThemeBackground {
        switch self {
        case .auto:  return app
        case .light: return .white
        case .dark:  return .black
        }
    }

    /// 사진이 있을 때 흰 글자(어두운 사진용)를 쓸지
    func photoIsDark(_ measured: Bool) -> Bool {
        self == .auto ? measured : self == .dark
    }

    func localizedLabel(lang: AppLanguage) -> String {
        switch self {
        case .auto:  return L(.widgetAppearanceAuto, lang)
        case .light: return L(.themeLight, lang)
        case .dark:  return L(.themeDark, lang)
        }
    }
}

enum ThemeBackground: String, Codable, CaseIterable {
    case black, white

    func localizedLabel(lang: AppLanguage) -> String {
        self == .black ? L(.themeDark, lang) : L(.themeLight, lang)
    }

    var isDark: Bool  { self == .black }

    /// 설정 › 화면 스타일 › System 을 고르면 true (UserDefaults.standard)
    static let followSystemKey = "themeFollowSystem"
    /// 기기 설정의 라이트/다크 (앱의 preferredColorScheme 영향을 받지 않는 화면 trait)
    static var system: ThemeBackground {
        UIScreen.main.traitCollection.userInterfaceStyle == .dark ? .black : .white
    }
    var colorScheme: ColorScheme { isDark ? .dark : .light }

    // HMG Design System Tokens
    // Light: #F4F5F7 bg, #FFFFFF card, Hyundai Navy #0A1F4A primary
    // Dark: #151719 bg, #212428 card, Blue #5790FE primary

    var appBg:    Color {
        isDark ? Color(hex: "#151719") : Color(hex: "#F3F4F5")
    }
    var cardBg:   Color {
        isDark ? Color(hex: "#212428") : Color(hex: "#FFFFFF")
    }
    var cardSoft: Color {
        isDark ? Color(hex: "#292D31") : Color(hex: "#EEF0F2")
    }
    var grayBg:   Color {
        isDark ? Color(hex: "#343B40") : Color(hex: "#DFE4E6")
    }
    var graySoft: Color {
        isDark ? Color(hex: "#292D31") : Color(hex: "#E9ECEF")
    }
    var subText:  Color {
        isDark ? Color(hex: "#AAB3B9") : Color(hex: "#626E77")
    }
    var mainText: Color {
        isDark ? Color(hex: "#F0F1EC") : Color(hex: "#182026")
    }
    var lineColor: Color {
        isDark ? Color(hex: "#343B40") : Color(hex: "#DFE4E6")
    }
    // Medium-grey text (between mainText and subText)
    var inkMid: Color {
        isDark ? Color(hex: "#BCC4C9") : Color(hex: "#4F5B64")
    }
    // Lightest grey text / disabled / placeholder
    var inkOff: Color {
        isDark ? Color(hex: "#77828A") : Color(hex: "#88929A")
    }
}

// MARK: - WidgetDesign

/// 중간(medium) 위젯 디자인. rawValue는 저장값과 호환된다:
/// minimal → Total, compact → Progress, complete → Plan (예전 balanced 저장값은 Progress로 읽음).
enum WidgetDesign: String, Codable, CaseIterable {
    case minimal, compact, complete, calendar, dailyBars, goalPace

    /// 예전 저장값 포함해서 읽기
    init?(storedValue raw: String) {
        if raw == "balanced" { self = .compact; return }
        self.init(rawValue: raw)
    }

    var requiresPro: Bool { self == .calendar || self == .dailyBars || self == .goalPace }

    /// Pro가 아니면 무료 디자인으로 대체
    func effective(isPro: Bool) -> WidgetDesign { requiresPro && !isPro ? .complete : self }

    func localizedLabel(lang: AppLanguage) -> String {
        switch self {
        case .minimal:   return L(.widgetDesignTotal, lang)
        case .compact:   return L(.widgetDesignProgress, lang)
        case .complete:  return L(.widgetDesignPlan, lang)
        case .calendar:  return L(.widgetDesignCalendar, lang)
        case .dailyBars: return L(.widgetDesignDailyBars, lang)
        case .goalPace:  return L(.widgetDesignGoalPace, lang)
        }
    }
}

/// 작은(small) 위젯 디자인
enum SmallWidgetDesign: String, Codable, CaseIterable {
    case total, ring, calendar, week

    var requiresPro: Bool { self == .calendar || self == .week }

    func effective(isPro: Bool) -> SmallWidgetDesign { requiresPro && !isPro ? .total : self }

    func localizedLabel(lang: AppLanguage) -> String {
        switch self {
        case .total:    return L(.widgetDesignTotal, lang)
        case .ring:     return L(.widgetDesignRing, lang)
        case .calendar: return L(.widgetDesignCalendar, lang)
        case .week:     return L(.widgetLast7Days, lang)
        }
    }
}

// MARK: - NotificationSettings

struct NotificationSettings: Codable {
    var isEnabled: Bool = true    // 매일 습관 알림 on/off (단일 마스터, 기본 ON)
    var reminderHour: Int = 19    // 알림 시각 - 시 (기본 19시)
    var reminderMinute: Int = 0   // 알림 시각 - 분 (기본 0분)
}

// MARK: - RunSession

struct RunSession: Codable, Identifiable {
    var id: UUID
    var hkWorkoutID: UUID?          // ← 추가 (구 데이터: nil로 디코딩)
    var date: Date
    var distanceKm: Double
    var calories: Double
    var durationMinutes: Double
    var avgHeartRateBpm: Double? = nil
    /// 기록 출처. nil = Apple 건강 (이 필드 이전에 저장된 데이터 포함)
    var source: RunSource? = nil

    /// 사용자가 앱에서 직접 입력한 기록 — 앱에만 저장되고, 고치거나 지울 수 있다
    var isManual: Bool { source == .manual }

    /// 메모·체감 난이도를 묶는 키 — 건강 기록은 워크아웃 UUID, 수기 기록은 자기 id
    var journalID: UUID? { hkWorkoutID ?? (isManual ? id : nil) }

    var paceMinPerKm: Double {
        guard distanceKm > 0 else { return 0 }
        return durationMinutes / distanceKm
    }

    var paceString: String {
        let totalSeconds = Int(paceMinPerKm * 60)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return "\(minutes)'\(String(format: "%02d", seconds))\""
    }
}

enum RunSource: String, Codable {
    case healthKit
    case manual
}

// MARK: - MonthlyStats

struct MonthlyStats: Codable {
    var year: Int
    var month: Int
    var totalDistanceKm: Double
    var totalCalories: Double
    var totalDurationMinutes: Double
    var goalType: GoalType
    var goalTarget: Double
    var lastSyncTime: Date
    var activitiesCount: Int
    var sessions: [RunSession]
    var totalSteps: Int?
    var avgHeartRateBpm: Double?

    /// goalType에 따른 현재 달성값 (거리는 km 기준 — 표시 레이어에서 단위 변환)
    var currentValue: Double {
        switch goalType {
        case .distance: return totalDistanceKm
        case .calories: return totalCalories
        case .duration: return totalDurationMinutes / 60
        }
    }

    /// distanceUnit을 적용한 표시용 달성값 (streak/알림 비교에 사용)
    func displayCurrentValue(distanceUnit: DistanceUnit) -> Double {
        switch goalType {
        case .distance: return totalDistanceKm * distanceUnit.conversionFromKm
        case .calories: return totalCalories
        case .duration: return totalDurationMinutes / 60
        }
    }
}

// MARK: - RunJournalEntry

struct RunJournalEntry: Codable {
    var difficulty: Double   // 0.0 – 1.0
    var diary: String
    var updatedAt: Date
}

// MARK: - WorkoutSourcePreference

struct WorkoutSourcePreference: Codable {
    var allowedBundleIDs: [String] = []
    var isConfigured: Bool = false

    func allows(bundleID: String) -> Bool {
        guard isConfigured && !allowedBundleIDs.isEmpty else { return true }
        return allowedBundleIDs.contains(bundleID)
    }
}

// MARK: - Goal history

/// 한 달의 목표 기록. month = "yyyy-MM", 거리 목표의 value는 km 기준.
struct GoalHistoryEntry: Codable, Equatable {
    let month: String
    let type: GoalType
    let value: Double
}

// MARK: - ThemeStore (1번: 단일 테마 소스, 저장 키·기본값 유지)
//
// 반드시 유지: 저장 키(themeAccent/themeBackground)와 기본값(.blue/.white)은
// SharedDataManager와 동일하다. 쓰기 경로는 기존 saveAll() 그대로이며,
// 본 스토어는 loadData() 동기화용 읽기 거울이다. 위젯은 App Group suite를
// 직접 읽으므로 이 변경의 영향을 받지 않는다.
// NOTE: 위젯 타겟에도 컴파일되므로 앱 전용 import를 추가하지 말 것.

final class ThemeStore: ObservableObject {
    @Published private(set) var accent: ThemeAccent
    @Published private(set) var background: ThemeBackground

    init(accent: ThemeAccent? = nil, background: ThemeBackground? = nil) {
        self.accent = accent ?? SharedDataManager.shared.getThemeAccent()
        self.background = background ?? SharedDataManager.shared.getThemeBackground()
    }

    /// 손상·미지의 raw 값에 대한 폴백 — SharedDataManager와 동일한 기본값
    static func fallbackAccent(raw: String?) -> ThemeAccent {
        guard let raw = raw, let accent = ThemeAccent(rawValue: raw) else { return .blue }
        return accent
    }

    static func fallbackBackground(raw: String?) -> ThemeBackground {
        guard let raw = raw, let background = ThemeBackground(rawValue: raw) else { return .white }
        return background
    }

    /// ContentView.loadData()와 동일한 읽기 경로로 동기화
    func syncFromStore() {
        accent = SharedDataManager.shared.getThemeAccent()
        background = SharedDataManager.shared.getThemeBackground()
    }

    /// @State 변경을 거울에 반영 (영속화는 기존 saveAll 경로가 담당)
    func update(accent: ThemeAccent, background: ThemeBackground) {
        self.accent = accent
        self.background = background
    }

    var tokens: ThemeTokens { ThemeTokens(background: background, accent: accent) }
}

// MARK: - ThemeTokens (3번: 정적 3-surface 토큰 — 기존 값과 동일, 시각 변경 없음)

struct ThemeTokens {
    let background: ThemeBackground
    let accent: ThemeAccent

    var accentColor: Color { background.isDark ? accent.colorDark : accent.color }
    var appBg: Color { background.appBg }
    var surface: Color { background.cardBg }
    var surfaceSoft: Color { background.cardSoft }
    var line: Color { background.lineColor }
    var mainText: Color { background.mainText }
    var subText: Color { background.subText }
    var accentForeground: Color { background.isDark ? Color(hex: "#11201F") : .white }
    /// An opaque 10% tint, so it stays consistent in sheets and navigation stacks.
    var accentSurface: Color {
        let base = background.isDark ? "151719" : "F3F4F5"
        let tint = (background.isDark ? accent.darkHex : accent.lightHex).dropFirst()
        let b = UInt32(base, radix: 16) ?? 0
        let a = UInt32(tint, radix: 16) ?? 0
        func channel(_ shift: UInt32) -> Double {
            (Double((b >> shift) & 255) * 0.9 + Double((a >> shift) & 255) * 0.1) / 255
        }
        return Color(red: channel(16), green: channel(8), blue: channel(0))
    }
    /// Soft tint used for small controls on the page background (back/share circles).
    var accentSurfaceOnPaper: Color { accentSurface }
    /// Mockup `--soft`: the same 10% accent tint over the card surface.
    var accentSurfaceOnCard: Color {
        let base = background.isDark ? "212428" : "FFFFFF"
        let tint = (background.isDark ? accent.darkHex : accent.lightHex).dropFirst()
        let b = UInt32(base, radix: 16) ?? 0
        let a = UInt32(tint, radix: 16) ?? 0
        func channel(_ shift: UInt32) -> Double {
            (Double((b >> shift) & 255) * 0.9 + Double((a >> shift) & 255) * 0.1) / 255
        }
        return Color(red: channel(16), green: channel(8), blue: channel(0))
    }
}

enum QuietStyle {
    static let cardRadius: CGFloat = 28
}

private struct ThemeStoreKey: EnvironmentKey {
    // 결정적 기본값. 실제 값은 ContentView가 environmentObject로 주입한다.
    static let defaultValue = ThemeStore(accent: .blue, background: .white)
}

extension EnvironmentValues {
    var themeStore: ThemeStore {
        get { self[ThemeStoreKey.self] }
        set { self[ThemeStoreKey.self] = newValue }
    }
    var themeTokens: ThemeTokens { self[ThemeStoreKey.self].tokens }
}


/// Legacy dashboard history stored targets in their original display unit.
struct MonthGoal: Codable, Equatable {
    var type: GoalType
    var target: Double
    var unit: DistanceUnit
    func target(in displayUnit: DistanceUnit) -> Double {
        type == .distance ? target / unit.conversionFromKm * displayUnit.conversionFromKm : target
    }
}
struct GoalHistory: Codable {
    var baseline: MonthGoal
    var months: [String: MonthGoal]
}
