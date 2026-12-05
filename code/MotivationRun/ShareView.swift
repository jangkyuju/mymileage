//
//  ShareView.swift
//  MotivationRun
//
//  공유 화면 (디자인 캔버스 "Run Share Layouts" › 공유 화면 목업).
//
//  - 위: Run / Week / Month / Quarter / Year 탭
//  - ‹ › 로 지난 기간(개별 Run은 이전·다음 러닝)으로 이동
//  - 가운데: 체크무늬(투명) 위 미리보기, 좌우로 넘겨 레이아웃 선택 + 점 표시
//  - 아래: 글자색 White / Black + Save image, 저장 후 토스트
//
//  저장은 onSave (기본 SharePhotoSaver — 투명 PNG 그대로 사진 앱에).
//  탭바 연결은 6단계, 번역·Pro 잠금은 7단계.
//

import SwiftUI
import UIKit

/// 러닝 상세 → 공유 화면 요청. 같은 러닝을 다시 눌러도 id가 바뀌어 다시 열린다.
struct ShareRunRequest: Equatable {
    let id = UUID()
    let run: RunSession

    static func == (a: ShareRunRequest, b: ShareRunRequest) -> Bool { a.id == b.id }
}

/// 러닝 상세 화면의 공유 버튼이 부르는 동작 (ContentView가 주입, 없으면 버튼 숨김)
private struct OpenShareForRunKey: EnvironmentKey {
    static let defaultValue: ((RunSession) -> Void)? = nil
}

extension EnvironmentValues {
    var openShareForRun: ((RunSession) -> Void)? {
        get { self[OpenShareForRunKey.self] }
        set { self[OpenShareForRunKey.self] = newValue }
    }
}

/// 부모(ContentView)가 다시 그려져도 입력이 같으면 공유 화면은 다시 계산하지 않는다.
/// (저장·구매 클로저는 비교할 수 없어 빼고 비교 — ContentView는 기본값만 쓴다)
extension ShareView: Equatable {
    static func == (a: ShareView, b: ShareView) -> Bool {
        a.goalType == b.goalType && a.goalTarget == b.goalTarget && a.distanceUnit == b.distanceUnit
            && a.themeAccent == b.themeAccent && a.themeBackground == b.themeBackground
            && a.tabBarHeight == b.tabBarHeight && a.appLanguage == b.appLanguage
            && a.goalHistory == b.goalHistory && a.isPro == b.isPro && a.runRequest == b.runRequest
            && a.sessions.count == b.sessions.count
            && zip(a.sessions, b.sessions).allSatisfy {
                $0.id == $1.id && $0.date == $1.date
                    && $0.distanceKm == $1.distanceKm && $0.durationMinutes == $1.durationMinutes
                    && $0.calories == $1.calories
            }
    }
}

/// 화면 아래 토스트 한 개
struct ShareToastMessage: Equatable {
    let id = UUID()
    let text: String
    let icon: String
}

/// 저장 결과 (토스트 문구 결정)
enum ShareSaveResult: Equatable {
    case saved
    case denied   // 사진 접근 권한 없음
    case failed
}

struct ShareView: View {
    let sessions: [RunSession]
    let goalType: GoalType
    let goalTarget: Double
    let distanceUnit: DistanceUnit
    let themeAccent: ThemeAccent
    let themeBackground: ThemeBackground
    var tabBarHeight: CGFloat = 88
    var appLanguage: AppLanguage = .english
    /// 월별 목표 기록 — 지난달은 그 달의 목표로 판정
    var goalHistory: [GoalHistoryEntry] = []
    /// Pro 구매자: B–F 레이아웃 저장 가능
    var isPro: Bool = false
    /// 잠긴 레이아웃에서 "Pro로 잠금 해제"를 누르면 구매
    var onUnlockPro: () async -> PurchaseOutcome = { await StoreManager.shared.purchasePro() }
    /// 러닝 상세의 공유 버튼으로 들어온 요청 — 바뀔 때마다 Run 탭에서 그 러닝을 연다.
    var runRequest: ShareRunRequest? = nil
    /// 렌더링된 1080×1920 투명 PNG를 저장한다. 기본: 사진 앱 (SharePhotoSaver)
    var onSave: (Data) async -> ShareSaveResult = { await SharePhotoSaver.save(png: $0) }

    @State private var kind: SharePeriodKind = .week
    @State private var offsets: [SharePeriodKind: Int] = [:]
    @State private var variants: [SharePeriodKind: ShareLayoutVariant] = [:]
    /// 고른 러닝 (nil = 가장 최근). 목록 위치가 아니라 러닝 자체를 기억한다 —
    /// 새 러닝이 동기화돼 목록이 밀려도 보고 있던 카드가 바뀌지 않게.
    @State private var pickedRun: RunSession? = nil
    @State private var ink: ShareInk = .white
    @State private var isSaving = false
    @State private var toast: ShareToastMessage? = nil
    /// 목록에서 못 찾은 러닝(다른 화면에서 받은 기록)은 그대로 보여준다
    @State private var requestedRun: RunSession? = nil

    // MARK: Theme

    private var tokens: ThemeTokens { ThemeTokens(background: themeBackground, accent: themeAccent) }
    private var accent: Color { tokens.accentColor }

    // MARK: Language / Pro

    private func t(_ key: LK) -> String { L(key, appLanguage) }
    /// 화면 날짜는 앱 언어로 (카드 안 글자는 디자인대로 영어 고정)
    private func uiDate(_ date: Date, _ template: String) -> String {
        let localeID = appLanguage == .chinese ? "zh-Hans" : appLanguage.rawValue
        let tz = TimeZone.current
        return ShareDateFormats.formatter(key: "ui|\(template)|\(localeID)|\(tz.identifier)") {
            let f = DateFormatter()
            f.locale = Locale(identifier: localeID)
            f.timeZone = tz
            f.setLocalizedDateFormatFromTemplate(template)
            return f
        }.string(from: date)
    }
    private func isLocked(_ v: ShareLayoutVariant) -> Bool { !isPro && ShareLayoutCatalog.isPro(v) }
    private var currentVariant: ShareLayoutVariant { variants[kind] ?? .a }

    // MARK: Data

    private var builder: ShareSummaryBuilder {
        ShareSummaryBuilder(sessions: sessions,
                            goalType: goalType,
                            goalTarget: { [goalHistory, goalType, goalTarget, distanceUnit] month in
                                SharedDataManager.goalTarget(for: month, history: goalHistory,
                                                             currentType: goalType, currentTarget: goalTarget,
                                                             unit: distanceUnit)
                            },
                            distanceUnit: distanceUnit)
    }
    private var context: ShareLayoutContext {
        ShareLayoutContext(unit: distanceUnit, goalType: goalType)
    }
    /// 최신순
    private var runsNewestFirst: [RunSession] { sessions.sorted { $0.date > $1.date } }
    /// 최신순 목록에서 고른 러닝의 위치 (최신 = 0, 과거로 갈수록 증가)
    private var runIndex: Int {
        ShareView.pickedRunIndex(pickedRun, in: runsNewestFirst)
    }
    /// 고른 러닝을 목록에서 다시 찾는다. 목록에서 사라졌으면 그보다 이전 러닝 중 가장 최근 것.
    static func pickedRunIndex(_ picked: RunSession?, in runsNewestFirst: [RunSession]) -> Int {
        guard let picked else { return 0 }
        if let i = runsNewestFirst.firstIndex(where: { $0.isSameRun(as: picked) }) { return i }
        return runsNewestFirst.firstIndex(where: { $0.date < picked.date })
            ?? max(runsNewestFirst.count - 1, 0)
    }
    private var selectedRun: RunSession? {
        if let requestedRun { return requestedRun }
        let runs = runsNewestFirst
        return runs.indices.contains(runIndex) ? runs[runIndex] : runs.first
    }
    private var offset: Int { offsets[kind] ?? 0 }

    private var layoutData: ShareLayoutData? {
        if kind == .run {
            guard let run = selectedRun else { return nil }
            return .run(builder.runSummary(for: run))
        }
        return .period(builder.periodSummary(kind, offset: offset))
    }

    private var variantList: [ShareLayoutVariant] { ShareLayoutCatalog.variants(for: kind) }
    private var variantBinding: Binding<ShareLayoutVariant> {
        Binding(get: { variants[kind] ?? .a },
                set: { variants[kind] = $0 })
    }

    // MARK: Body

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                tokens.appBg.ignoresSafeArea()

                VStack(spacing: 0) {
                    kindTabs
                        .padding(.horizontal, 20)
                    periodNavigator
                        .padding(.horizontal, 20)
                        .padding(.top, 14)

                    if let data = layoutData {
                        preview(data)
                            .padding(.top, 12)
                        pageDots
                            .padding(.top, 12)
                        Spacer(minLength: 12)
                        actionBar(data)
                            .padding(.horizontal, 20)
                    } else {
                        emptyState
                        Spacer(minLength: 12)
                    }
                }
                .padding(.bottom, tabBarHeight + 8)

                if let toast {
                    toastView(toast)
                        .padding(.bottom, tabBarHeight + 80)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle(t(.shareTitle))
            .navigationBarTitleDisplayMode(.large)
        }
        .preferredColorScheme(themeBackground.colorScheme)
        .onChange(of: runRequest?.id) { applyRunRequest() }
    }

    /// 러닝 상세 → 공유: Run 탭으로 바꾸고 그 러닝을 고른다.
    /// Log 탭은 기록을 따로 불러와 id가 다르므로 Health 운동 id나 시작 시각·거리로 맞춘다.
    private func applyRunRequest() {
        guard let run = runRequest?.run else { return }
        kind = .run
        toast = nil
        if let known = runsNewestFirst.first(where: { $0.isSameRun(as: run) }) {
            pickedRun = known
            requestedRun = nil
        } else {
            requestedRun = run
        }
    }

    // MARK: Tabs (Run / Week / Month / Quarter / Year)

    private var kindTabs: some View {
        HStack(spacing: 0) {
            ForEach(SharePeriodKind.allCases) { k in
                let on = k == kind
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { kind = k }
                    toast = nil
                } label: {
                    Text(kindTitle(k))
                        .font(.pretendard(on ? .bold : .semiBold, size: 14))
                        .foregroundColor(on ? tokens.mainText : tokens.subText)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 10)
                        .padding(.bottom, 12)
                        .overlay(alignment: .bottom) {
                            if on {
                                Capsule().fill(accent)
                                    .frame(height: 3)
                                    .padding(.horizontal, 8)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(tokens.line).frame(height: 1)
        }
    }

    private func kindTitle(_ k: SharePeriodKind) -> String {
        switch k {
        case .run:     return t(.shareKindRun)
        case .week:    return t(.shareKindWeek)
        case .month:   return t(.shareKindMonth)
        case .quarter: return t(.shareKindQuarter)
        case .year:    return t(.shareKindYear)
        }
    }

    // MARK: Period navigator (‹ title ›)

    private var periodNavigator: some View {
        HStack {
            navButton(systemName: "chevron.left", enabled: canGoBack, label: t(.sharePrevious)) { step(-1) }
            Spacer()
            VStack(spacing: 2) {
                Text(navTitle)
                    .font(.pretendard(.bold, size: 17))
                    .foregroundColor(tokens.mainText)
                Text(navSubtitle)
                    .font(.pretendard(.regular, size: 12))
                    .foregroundColor(tokens.subText)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer()
            navButton(systemName: "chevron.right", enabled: canGoForward, label: t(.shareNext)) { step(1) }
        }
    }

    private func navButton(systemName: String, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(enabled ? tokens.mainText : tokens.subText.opacity(0.4))
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tokens.surface))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    /// -1 = 이전(과거), +1 = 다음(최근)
    private func step(_ delta: Int) {
        toast = nil
        if kind == .run {
            if let r = requestedRun {
                // 목록에 없던 러닝: 날짜 기준으로 바로 앞(과거)·뒤(최근) 러닝으로 이동
                let runs = runsNewestFirst
                let target = delta < 0
                    ? runs.firstIndex(where: { $0.date < r.date })
                    : runs.lastIndex(where: { $0.date > r.date })
                if let target { pickedRun = runs[target] }
                requestedRun = nil
                return
            }
            // 러닝은 최신순 목록이라 과거로 갈수록 index 증가
            let runs = runsNewestFirst
            guard !runs.isEmpty else { return }
            pickedRun = runs[min(max(runIndex - delta, 0), runs.count - 1)]
        } else {
            offsets[kind] = min(offset + delta, 0)
        }
    }

    private var canGoForward: Bool {
        guard kind == .run else { return offset < 0 }
        if let r = requestedRun { return sessions.contains { $0.date > r.date } }
        return runIndex > 0
    }

    private var canGoBack: Bool {
        if kind == .run {
            if let r = requestedRun { return sessions.contains { $0.date < r.date } }
            return runIndex < runsNewestFirst.count - 1
        }
        guard let oldest = sessions.map(\.date).min() else { return false }
        return builder.interval(of: kind, offset: offset - 1).end > oldest
    }

    private var navTitle: String {
        if kind == .run {
            guard let run = selectedRun else { return t(.shareNoRunsShort) }
            return uiDate(run.date, "EEEMMMd")
        }
        let range = builder.interval(of: kind, offset: offset)
        let last = range.end.addingTimeInterval(-1)
        switch kind {
        case .week:
            return uiDate(range.start, "Md") + " – " + uiDate(last, "Md")
        case .month:
            return uiDate(range.start, "yMMMM")
        case .quarter:
            let q = (Calendar.current.component(.month, from: range.start) - 1) / 3 + 1
            return "Q\(q) " + context.format(range.start, "yyyy")
        case .year, .run:
            return context.format(range.start, "yyyy")
        }
    }

    private var navSubtitle: String {
        if kind == .run {
            guard let run = selectedRun else { return "" }
            return context.distance(run.distanceKm, decimals: 2) + " " + distanceUnit.symbol
                + " · " + ShareFormat.clock(minutes: run.durationMinutes)
        }
        let ago = -offset
        switch kind {
        case .week:
            return offset == 0 ? t(.shareThisWeek) : (offset == -1 ? t(.shareLastWeek) : String(format: t(.shareWeeksAgoFmt), ago))
        case .month:
            return offset == 0 ? t(.shareThisMonth) : (offset == -1 ? t(.shareLastMonth) : String(format: t(.shareMonthsAgoFmt), ago))
        case .quarter:
            if offset == 0 { return t(.shareThisQuarter) }
            if offset == -1 { return t(.shareLastQuarter) }
            let range = builder.interval(of: kind, offset: offset)
            return uiDate(range.start, "MMM") + " — " + uiDate(range.end.addingTimeInterval(-1), "MMM")
        case .year, .run:
            return offset == 0 ? t(.shareThisYear) : (offset == -1 ? t(.shareLastYear) : String(format: t(.shareYearsAgoFmt), ago))
        }
    }

    // MARK: Preview (paged layouts on checkerboard)

    private static let previewWidth: CGFloat = 210
    private static var previewScale: CGFloat { previewWidth / ShareCanvas.size.width }
    private static var previewHeight: CGFloat { ShareCanvas.size.height * previewScale }

    private func preview(_ data: ShareLayoutData) -> some View {
        TabView(selection: variantBinding) {
            ForEach(variantList) { v in
                previewCard(v, data: data)
                    .tag(v)
                    .accessibilityLabel(kindTitle(kind) + " · " + String(format: t(.shareLayoutA11yFmt), ShareLayoutCatalog.title(kind, v)))
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: Self.previewHeight + 28) // 그림자 여유
        .id(kind) // 탭이 바뀌면 페이지 목록을 새로 만든다
    }

    private func previewCard(_ v: ShareLayoutVariant, data: ShareLayoutData) -> some View {
        ZStack {
            ShareCheckerboard(ink: ink)
            ShareLayoutView(variant: v, data: data, context: context)
                .environment(\.shareInk, ink)
        }
        .frame(width: ShareCanvas.size.width, height: ShareCanvas.size.height)
        .scaleEffect(Self.previewScale)
        .frame(width: Self.previewWidth, height: Self.previewHeight)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if isLocked(v) {
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold))
                    Text("PRO").font(.pretendard(.bold, size: 10))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.6)))
                .padding(8)
            }
        }
        .shadow(color: .black.opacity(0.22), radius: 14, y: 10)
        .allowsHitTesting(false)
    }

    private var pageDots: some View {
        VStack(spacing: 6) {
            dots
            Text(isLocked(currentVariant) ? t(.shareProLayoutNote) : " ")
                .font(.pretendard(.medium, size: 12))
                .foregroundColor(tokens.subText)
        }
    }

    private var dots: some View {
        let selected = variants[kind] ?? .a
        return HStack(spacing: 0) {
            ForEach(variantList) { v in
                let on = v == selected
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { variants[kind] = v }
                } label: {
                    Capsule()
                        .fill(on ? accent : tokens.subText.opacity(0.35))
                        .frame(width: on ? 16 : 6, height: 6)
                        .animation(.easeInOut(duration: 0.15), value: on)
                        .frame(width: 26, height: 36) // 손가락으로 누르기 쉬운 크기
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityAdjustableAction { direction in
            let list = variantList
            guard let i = list.firstIndex(of: selected) else { return }
            switch direction {
            case .increment: if i + 1 < list.count { variants[kind] = list[i + 1] }
            case .decrement: if i > 0 { variants[kind] = list[i - 1] }
            @unknown default: break
            }
        }
        .accessibilityLabel(String(format: t(.shareLayoutA11yFmt), ShareLayoutCatalog.title(kind, selected)))
        .accessibilityValue(String(format: t(.sharePositionFmt), (variantList.firstIndex(of: selected) ?? 0) + 1, variantList.count))
    }

    // MARK: Action bar (Text color + Save image)

    private func actionBar(_ data: ShareLayoutData) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(t(.shareTextColor))
                    .font(.pretendard(.semiBold, size: 12))
                    .foregroundColor(tokens.subText)
                inkPicker
            }
            let locked = isLocked(currentVariant)
            Button {
                if locked { unlock() } else { save(data) }
            } label: {
                HStack(spacing: 8) {
                    if isSaving {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: locked ? "lock.fill" : "arrow.down.to.line")
                            .font(.system(size: 16, weight: .bold))
                    }
                    Text(locked ? t(.shareUnlockPro) : t(.shareSaveImage))
                        .font(.pretendard(.bold, size: 15))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundColor(.white)
                .frame(width: 158, height: 46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(accent))
            }
            .buttonStyle(.plain)
            .disabled(isSaving)
        }
    }

    private var inkPicker: some View {
        HStack(spacing: 0) {
            ForEach(ShareInk.allCases) { option in
                let on = option == ink
                Button {
                    ink = option
                    toast = nil
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(option == .white ? Color.white : Color(red: 11 / 255, green: 12 / 255, blue: 16 / 255))
                            .frame(width: 12, height: 12)
                            .overlay(Circle().stroke(Color.black.opacity(0.25), lineWidth: 1))
                        Text(option == .white ? t(.shareInkWhite) : t(.shareInkBlack))
                            .font(.pretendard(.semiBold, size: 14))
                    }
                    .foregroundColor(on ? accent : tokens.subText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(on ? tokens.surface : Color.clear)
                            .shadow(color: .black.opacity(on ? 0.14 : 0), radius: 2, y: 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tokens.surfaceSoft))
    }

    // MARK: Save + toast

    private func save(_ data: ShareLayoutData) {
        guard !isSaving else { return }
        let variant = variants[kind] ?? .a
        let currentInk = ink
        let ctx = context
        isSaving = true
        toast = nil
        Task { @MainActor in
            let result: ShareSaveResult
            if let png = ShareExporter.pngData(ShareLayoutView(variant: variant, data: data, context: ctx), ink: currentInk) {
                result = await onSave(png)
            } else {
                result = .failed
            }
            isSaving = false
            switch result {
            case .saved:
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                showToast(t(.shareSaved), icon: "checkmark")
            case .denied: showToast(t(.shareDenied), icon: "exclamationmark.triangle")
            case .failed: showToast(t(.shareFailed), icon: "exclamationmark.triangle")
            }
        }
    }

    /// Pro 구매 — 결과를 설정 화면과 같은 문구로 알린다 (취소는 조용히)
    private func unlock() {
        guard !isSaving else { return }
        isSaving = true
        toast = nil
        Task { @MainActor in
            let outcome = await onUnlockPro()
            isSaving = false
            switch outcome {
            case .success:     showToast(L(.proPurchased, appLanguage), icon: "checkmark")
            case .pending:     showToast(L(.proPending, appLanguage), icon: "clock")
            case .unavailable: showToast(L(.proLoadFailed, appLanguage), icon: "exclamationmark.triangle")
            case .failed:      showToast(L(.proPurchaseFailed, appLanguage), icon: "exclamationmark.triangle")
            case .cancelled:   break
            }
        }
    }

    /// 토스트마다 id를 줘서, 먼저 뜬 토스트의 타이머가 나중 토스트를 지우지 않게 한다.
    private func showToast(_ text: String, icon: String) {
        let message = ShareToastMessage(text: text, icon: icon)
        withAnimation(.easeOut(duration: 0.2)) { toast = message }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if toast?.id == message.id { withAnimation(.easeIn(duration: 0.2)) { toast = nil } }
        }
    }

    private func toastView(_ message: ShareToastMessage) -> some View {
        let text = message.text
        let icon = message.icon
        return Button {
            withAnimation { toast = nil }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 14, weight: .bold))
                Text(text).font(.pretendard(.semiBold, size: 13))
            }
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color(red: 0x11 / 255, green: 0x18 / 255, blue: 0x27 / 255)))
            .shadow(color: .black.opacity(0.25), radius: 9, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "figure.run")
                .font(.system(size: 34, weight: .medium))
                .foregroundColor(tokens.subText)
            Text(t(.shareNoRunsTitle))
                .font(.pretendard(.semiBold, size: 16))
                .foregroundColor(tokens.mainText)
            Text(t(.shareNoRunsBody))
                .font(.pretendard(.regular, size: 13))
                .foregroundColor(tokens.subText)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .padding(.top, 80)
    }
}
