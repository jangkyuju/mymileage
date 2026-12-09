//
//  OnboardingView.swift
//  MotivationRun
//
//  온보딩: Welcome → Survey ×4 → Suggestion → Done → Health(마지막, 스킵 불가)
//  완료 시 선택한 목표와 빈도를 SharedDataManager에 저장.
//

import SwiftUI

// MARK: - Private survey types

private enum MonthlyBucket: CaseIterable, Equatable {
    case rarely, under30, under60, under100, over100
    var baseKm: Double {
        switch self {
        case .rarely:   return 5
        case .under30:  return 25
        case .under60:  return 50
        case .under100: return 85
        case .over100:  return 120
        }
    }
    func label(_ t: (LK) -> String) -> String {
        switch self {
        case .rarely:   return t(.onbQ1Rarely)
        case .under30:  return t(.onbQ1Under30)
        case .under60:  return t(.onbQ1Under60)
        case .under100: return t(.onbQ1Under100)
        case .over100:  return t(.onbQ1Over100)
        }
    }
    var icon: String { "figure.run" }
}

private enum SessionBucket: CaseIterable, Equatable {
    case under3, under5, under10, under20, over20
    var km: Double {
        switch self {
        case .under3:  return 2
        case .under5:  return 4
        case .under10: return 7.5
        case .under20: return 15
        case .over20:  return 25
        }
    }
    func label(_ t: (LK) -> String) -> String {
        switch self {
        case .under3:  return t(.onbQ2Under3)
        case .under5:  return t(.onbQ2Under5)
        case .under10: return t(.onbQ2Under10)
        case .under20: return t(.onbQ2Under20)
        case .over20:  return t(.onbQ2Over20)
        }
    }
    var icon: String { "ruler" }
}

private enum FrequencyChoice: CaseIterable, Equatable {
    case daily, threeToFour, oneToTwo, occasionally
    var runFrequency: RunFrequency {
        switch self {
        case .daily:        return .daily
        case .threeToFour:  return .everyOther
        case .oneToTwo, .occasionally: return .every3Days
        }
    }
    func label(_ t: (LK) -> String) -> String {
        switch self {
        case .daily:        return t(.onbQ3Daily)
        case .threeToFour:  return t(.onbQ3ThreeToFour)
        case .oneToTwo:     return t(.onbQ3OneToTwo)
        case .occasionally: return t(.onbQ3Rarely)
        }
    }
    var icon: String {
        switch self {
        case .daily:        return "calendar.badge.checkmark"
        case .threeToFour:  return "calendar"
        case .oneToTwo:     return "calendar.badge.minus"
        case .occasionally: return "clock"
        }
    }
}

// MARK: - OnboardingView
//
// Quiet Performance 스타일: DM Sans, 왼쪽 정렬 제목, 연한 배경 위 흰 카드,
// 선택은 채우지 않고 옅은 accent 틴트 + 체크로만 표시.

struct OnboardingView: View {
    @Binding var language: AppLanguage
    let tokens: ThemeTokens
    let onFinish: () -> Void

    @State private var currentPage = 0

    // Survey state
    @State private var monthlyBucket: MonthlyBucket = .under30
    @State private var sessionBucket: SessionBucket = .under5
    @State private var frequencyChoice: FrequencyChoice = .oneToTwo
    @State private var goalTypeChoice: GoalType = .distance
    @State private var suggestedGoal: Double = 35.0

    private let pageCount = 10
    private let firstLockedPage = 7   // Health 권한 연동 페이지부터 skip 불가

    private func t(_ key: LK) -> String { L(key, language) }

    var body: some View {
        ZStack {
            tokens.appBg.ignoresSafeArea()

            VStack(spacing: 0) {
                // Top — wordmark, step counter, skip (Health onward is not skippable)
                HStack(spacing: 12) {
                    Text("MyMileage")
                        .font(AppFont.face(.bold, size: 20))
                        .tracking(-0.9)
                        .foregroundStyle(tokens.mainText)
                    Spacer()
                    Text(String(format: "%02d / %02d", currentPage + 1, pageCount))
                        .font(AppFont.mono(size: 11))
                        .foregroundStyle(tokens.subText)
                        .accessibilityHidden(true)
                    if currentPage < firstLockedPage {
                        Button {
                            withAnimation { currentPage = firstLockedPage }
                        } label: {
                            Text(t(.onbSkip))
                                .font(AppFont.face(.regular, size: 14))
                                .foregroundStyle(tokens.subText)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(height: 44)
                .padding(.horizontal, 24)
                .padding(.top, 8)

                // Page order: Welcome(0) Language(1) Q1(2) Q2(3) Q3(4) GoalType(5) Suggestion(6) Health(7) DataSource(8) Done(9)
                // Health(7) 부터는 skip 불가 (firstLockedPage)
                TabView(selection: $currentPage) {
                    page(icon: "flag", title: t(.onbWelcomeTitle), body: t(.onbWelcomeBody))
                        .tag(0)

                    languagePage
                        .tag(1)

                    // Q1 — monthly average km
                    surveyPage(
                        icon: "chart-no-axes-column",
                        question: t(.onbQ1Title),
                        options: MonthlyBucket.allCases.map { $0.label(t) },
                        selectedIndex: MonthlyBucket.allCases.firstIndex(of: monthlyBucket) ?? 1,
                        onSelect: { monthlyBucket = MonthlyBucket.allCases[$0] }
                    )
                    .tag(2)

                    // Q2 — typical session distance
                    surveyPage(
                        icon: "ruler",
                        question: t(.onbQ2Title),
                        options: SessionBucket.allCases.map { $0.label(t) },
                        selectedIndex: SessionBucket.allCases.firstIndex(of: sessionBucket) ?? 1,
                        onSelect: { sessionBucket = SessionBucket.allCases[$0] }
                    )
                    .tag(3)

                    // Q3 — frequency
                    surveyPage(
                        icon: "calendar-days",
                        question: t(.onbQ3Title),
                        options: FrequencyChoice.allCases.map { $0.label(t) },
                        selectedIndex: FrequencyChoice.allCases.firstIndex(of: frequencyChoice) ?? 2,
                        onSelect: { frequencyChoice = FrequencyChoice.allCases[$0] }
                    )
                    .tag(4)

                    goalTypeSurveyPage
                        .tag(5)

                    goalSuggestionPage
                        .tag(6)

                    // Health 권한 연동 — non-skippable
                    healthPage
                        .tag(7)

                    // Data source 설명 — non-skippable
                    dataSourcePage
                        .tag(8)

                    page(icon: "check", title: t(.onbDoneTitle), body: t(.onbDoneBody))
                        .tag(9)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut, value: currentPage)
                // 버튼·건너뛰기·옆으로 밀기 어느 쪽으로 넘어가도 같은 시점에 계산하고 저장한다
                .onChange(of: currentPage) { old, new in
                    if old <= 5 && new >= 6 { suggestedGoal = computeSuggestedGoal() }
                    if old <= 6 && new >= firstLockedPage { saveGoalData() }
                }

                // Bottom — progress + primary button
                HStack(spacing: 4) {
                    ForEach(0..<pageCount, id: \.self) { idx in
                        Capsule()
                            .fill(idx <= currentPage ? tokens.accentColor : tokens.line)
                            .frame(width: idx == currentPage ? 14 : 6, height: 4)
                    }
                    Spacer()
                }
                .animation(.easeInOut(duration: 0.2), value: currentPage)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                .accessibilityHidden(true)

                Button(action: advance) {
                    Text(currentPage == pageCount - 1 ? t(.onbStart) : t(.onbNext))
                        .font(AppFont.face(.semiBold, size: 16))
                        .foregroundStyle(tokens.accentForeground)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(tokens.accentColor, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(tokens.background.isDark ? .dark : .light)
    }

    // MARK: - Page scaffold

    /// 공통 페이지 틀: 아이콘 → 제목 → 설명 → (내용). 모두 왼쪽 정렬.
    private func scaffold<Content: View>(icon: String, title: String, body: String? = nil,
                                         @ViewBuilder content: () -> Content) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                iconBadge(icon)
                Text(title)
                    .font(AppFont.face(.semiBold, size: 29))
                    .tracking(-1)
                    .foregroundStyle(tokens.mainText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 22)
                    .accessibilityAddTraits(.isHeader)
                if let body {
                    Text(body)
                        .font(AppFont.face(.regular, size: 15))
                        .lineSpacing(4)
                        .foregroundStyle(tokens.subText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)
                }
                content()
                    .padding(.top, 28)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func page(icon: String, title: String, body: String) -> some View {
        scaffold(icon: icon, title: title, body: body) { EmptyView() }
    }

    private var healthPage: some View {
        scaffold(icon: "heart", title: t(.onbHealthTitle), body: t(.onbHealthBody)) {
            VStack(alignment: .leading, spacing: 12) {
                guideNote(t(.onbHealthGuide))
                permissionMock
            }
        }
    }

    private var dataSourcePage: some View {
        scaffold(icon: "refresh-cw", title: t(.onbSourceTitle), body: t(.onbSourceBody)) {
            VStack(alignment: .leading, spacing: 12) {
                guideNote(t(.onbSourceGuide))
                sourceMock
            }
        }
    }

    /// 실제 시스템 화면에서 무엇을 누르면 되는지 알려주는 한 줄 안내
    private func guideNote(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            LucideIcon("info", size: 14)
                .foregroundStyle(tokens.accentColor)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
            Text(text)
                .font(AppFont.face(.medium, size: 13))
                .lineSpacing(3)
                .foregroundStyle(tokens.mainText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tokens.accentSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Choice list

    private func choiceList(_ rows: [(label: String, icon: String?, detail: String?)],
                            selectedIndex: Int, onSelect: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { idx in
                if idx > 0 {
                    // 선택된 행 옆의 구분선은 틴트와 겹쳐 지저분해 보이므로 숨긴다
                    let nearSelected = idx == selectedIndex || idx - 1 == selectedIndex
                    Rectangle().fill(nearSelected ? Color.clear : tokens.line).frame(height: 1).padding(.leading, 18)
                }
                choiceRow(rows[idx], isSelected: idx == selectedIndex) { onSelect(idx) }
            }
        }
        .background(tokens.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func choiceRow(_ row: (label: String, icon: String?, detail: String?),
                           isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let icon = row.icon {
                    LucideIcon(icon, size: 17)
                        .foregroundStyle(isSelected ? tokens.accentColor : tokens.subText)
                }
                Text(row.label)
                    .font(AppFont.face(isSelected ? .semiBold : .regular, size: 15))
                    .foregroundStyle(tokens.mainText)
                Spacer(minLength: 8)
                if let detail = row.detail {
                    Text(detail)
                        .font(AppFont.mono(size: 11))
                        .foregroundStyle(tokens.subText)
                }
                ZStack {
                    Circle().stroke(isSelected ? tokens.accentColor : tokens.line, lineWidth: 1.5)
                    if isSelected {
                        Circle().fill(tokens.accentColor)
                        LucideIcon("check", size: 12).foregroundStyle(tokens.accentForeground)
                    }
                }
                .frame(width: 20, height: 20)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background { Rectangle().fill(isSelected ? tokens.accentSurfaceOnCard : Color.clear) }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.easeInOut(duration: 0.15), value: isSelected)
    }

    // MARK: - Survey pages

    private func surveyPage(icon: String, question: String, options: [String],
                            selectedIndex: Int, onSelect: @escaping (Int) -> Void) -> some View {
        scaffold(icon: icon, title: question) {
            choiceList(options.map { (label: $0, icon: nil, detail: nil) },
                       selectedIndex: selectedIndex, onSelect: onSelect)
        }
    }

    private var languagePage: some View {
        let langs = AppLanguage.allCases
        return scaffold(icon: "languages", title: t(.onbLanguageTitle)) {
            choiceList(langs.map { (label: $0.displayName, icon: nil, detail: nil) },
                       selectedIndex: langs.firstIndex(of: language) ?? 0) { idx in
                language = langs[idx]
                SharedDataManager.shared.saveLanguage(langs[idx])
            }
        }
    }

    private var goalTypeSurveyPage: some View {
        let types: [GoalType] = [.distance, .calories, .duration]
        let rows: [(label: String, icon: String?, detail: String?)] = [
            (t(.goalTypeDistance), "ruler", "km / mi"),
            (t(.goalTypeCalories), "flame", "kcal"),
            (t(.goalTypeDuration), "clock-3", "hr")
        ]
        return scaffold(icon: "gauge", title: t(.onbGoalTypeQ)) {
            choiceList(rows, selectedIndex: types.firstIndex(of: goalTypeChoice) ?? 0) {
                goalTypeChoice = types[$0]
            }
        }
    }

    // MARK: - Goal suggestion page

    private var goalSuggestionPage: some View {
        scaffold(icon: "chart-no-axes-combined", title: t(.onbSuggestionTitle), body: t(.onbSuggestionBody)) {
            VStack(alignment: .leading, spacing: 0) {
                Text(t(.quietMonthlyGoal).uppercased())
                    .font(AppFont.mono(size: 11))
                    .tracking(1.5)
                    .foregroundStyle(tokens.subText)
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text(formattedGoalValue)
                        .font(AppFont.number(size: 88))
                        .foregroundStyle(tokens.mainText)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                    Text(goalUnit)
                        .font(AppFont.face(.regular, size: 20))
                        .foregroundStyle(tokens.subText)
                }
                .animation(.snappy(duration: 0.2), value: suggestedGoal)

                Slider(value: $suggestedGoal, in: sliderRange, step: sliderStep)
                    .tint(tokens.accentColor)
                    .padding(.top, 8)

                Text(t(.onbSuggestionAdjust))
                    .font(AppFont.face(.regular, size: 12))
                    .foregroundStyle(tokens.subText)
                    .padding(.top, 10)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tokens.surface, in: RoundedRectangle(cornerRadius: QuietStyle.cardRadius, style: .continuous))
        }
        .onAppear { suggestedGoal = computeSuggestedGoal() }
    }

    // MARK: - Goal helpers

    private var goalUnit: String {
        switch goalTypeChoice {
        case .distance: return "km"
        case .calories: return "kcal"
        case .duration: return "hr"
        }
    }

    private var sliderRange: ClosedRange<Double> {
        switch goalTypeChoice {
        case .distance: return 10...300
        case .calories: return 500...30000
        case .duration: return 1...50
        }
    }

    private var sliderStep: Double {
        switch goalTypeChoice {
        case .distance: return 5
        case .calories: return 500
        case .duration: return 0.5
        }
    }

    private var formattedGoalValue: String {
        switch goalTypeChoice {
        case .distance: return "\(Int(suggestedGoal))"
        case .calories: return "\(Int(suggestedGoal))"
        case .duration:
            if suggestedGoal.truncatingRemainder(dividingBy: 1) == 0 {
                return "\(Int(suggestedGoal))"
            }
            return String(format: "%.1f", suggestedGoal)
        }
    }

    // Factor always ≥ 1.1: suggested goal is always above stated monthly average.
    // Longer single sessions → higher factor (more ambitious stretch).
    private func computeSuggestedGoal() -> Double {
        let baseKm = monthlyBucket.baseKm
        let sessionKm = sessionBucket.km
        let factor: Double = sessionKm < 5  ? 1.1
                           : sessionKm < 10 ? 1.2
                           : sessionKm < 20 ? 1.35
                           : 1.5
        let raw = baseKm * factor
        let roundedKm = max(10, (raw / 5).rounded() * 5)
        switch goalTypeChoice {
        case .distance: return roundedKm
        case .calories: return max(500, (roundedKm * 65 / 500).rounded() * 500)
        case .duration: return max(1, (roundedKm / 8 / 0.5).rounded() * 0.5)
        }
    }

    // MARK: - Navigation

    private func advance() {
        if currentPage < pageCount - 1 {
            withAnimation { currentPage += 1 }
        } else {
            onFinish()
        }
    }

    private func saveGoalData() {
        // 설정의 '튜토리얼 다시 보기'로 들어온 경우 — 이미 쓰고 있는 목표·빈도를 덮어쓰지 않는다
        guard !UserDefaults.standard.bool(forKey: "onboardingCompleted") else { return }
        SharedDataManager.shared.saveGoal(type: goalTypeChoice, target: suggestedGoal)
        SharedDataManager.shared.saveRunFrequency(frequencyChoice.runFrequency)
    }

    // MARK: - Health page helpers

    private var permissionMock: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.red)
                    .frame(width: 22)
                Text(t(.onbHealthAllowAll))
                    .font(AppFont.face(.semiBold, size: 14))
                    .foregroundStyle(tokens.accentColor)
                Spacer()
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            mockDivider
            mockRow(icon: "figure.run", color: .orange)
            mockDivider
            mockRow(icon: "heart.fill", color: .red)
            mockDivider
            mockRow(icon: "flame.fill", color: .orange)
        }
        .background(tokens.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityHidden(true)
    }

    private var mockDivider: some View {
        Rectangle().fill(tokens.line).frame(height: 1).padding(.leading, 48)
    }

    // MARK: - Data source page helpers

    // "모든 소스"를 선택된 상태로 보여주고, 개별 소스도 고를 수 있음을 시각화
    private var sourceMock: some View {
        VStack(spacing: 0) {
            sourceRow(icon: "square.stack.3d.up.fill", color: tokens.accentColor,
                      name: t(.onbSourceAllLabel), selected: true)
            mockDivider
            sourceRow(icon: "location.fill", color: Color(hex: "#007CC3"),
                      name: "Garmin Connect", selected: false)
            mockDivider
            sourceRow(icon: "applewatch", color: tokens.mainText,
                      name: "Apple Watch", selected: false)
            mockDivider
            sourceRow(icon: "figure.run", color: Color(hex: "#FF6B00"),
                      name: "Nike Run Club", selected: false)
            mockDivider
            sourceRow(icon: "flame.fill", color: Color(hex: "#FC4C02"),
                      name: "Strava", selected: false)
        }
        .background(tokens.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityHidden(true)
    }

    private func sourceRow(icon: String, color: Color, name: String, selected: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundStyle(color)
                .frame(width: 22)
            Text(name)
                .font(AppFont.face(selected ? .semiBold : .regular, size: 14))
                .foregroundStyle(tokens.mainText)
            Spacer()
            ZStack {
                Circle().stroke(selected ? tokens.accentColor : tokens.line, lineWidth: 1.5)
                if selected {
                    Circle().fill(tokens.accentColor)
                    LucideIcon("check", size: 11).foregroundStyle(tokens.accentForeground)
                }
            }
            .frame(width: 18, height: 18)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    private func mockRow(icon: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundStyle(color)
                .frame(width: 22)
            Capsule()
                .fill(tokens.line)
                .frame(width: 72, height: 7)
            Spacer()
            Capsule()
                .fill(Color.green)
                .frame(width: 34, height: 20)
                .overlay(alignment: .trailing) {
                    Circle().fill(.white).frame(width: 16, height: 16).padding(2)
                }
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
    }

    private func iconBadge(_ icon: String) -> some View {
        LucideIcon(icon, size: 20)
            .foregroundStyle(tokens.accentColor)
            .frame(width: 44, height: 44)
            .background(tokens.accentSurface, in: Circle())
            .accessibilityHidden(true)
    }
}
