//
//  ShareView.swift
//  MotivationRun
//
//  공유 화면 (디자인 캔버스 "Run Share Layouts" › 공유 화면 목업).
//
//  - 위: Run / Week / Month / Quarter / Year 탭
//  - ‹ › 로 지난 기간(개별 Run은 이전·다음 러닝)으로 이동
//  - 레이아웃 2열 그리드. 레이아웃을 누르면 사진첩에서 배경 사진을 고르고,
//    ShareComposerView에서 사진을 조정한 뒤 ✓ → 레이아웃을 올려 공유·저장.
//  - 잠긴(Pro) 레이아웃은 미리보기 시트에서 잠금 해제.
//
//  저장은 onSave (기본 SharePhotoSaver — 1080×1920 JPEG를 사진 앱에).
//  탭바 연결은 6단계, 번역·Pro 잠금은 7단계.
//

import SwiftUI
import UIKit
import PhotosUI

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
    var tabBarHeight: CGFloat = 0
    var appLanguage: AppLanguage = .english
    /// 월별 목표 기록 — 지난달은 그 달의 목표로 판정
    var goalHistory: [GoalHistoryEntry] = []
    /// Pro 구매자: B–F 레이아웃 저장 가능
    var isPro: Bool = false
    /// 잠긴 레이아웃에서 "Pro로 잠금 해제"를 누르면 구매
    var onUnlockPro: () async -> PurchaseOutcome = { await StoreManager.shared.purchasePro() }
    /// 러닝 상세의 공유 버튼으로 들어온 요청 — 바뀔 때마다 Run 탭에서 그 러닝을 연다.
    var runRequest: ShareRunRequest? = nil
    /// 사진 위에 레이아웃을 올린 1080×1920 JPEG를 저장한다. 기본: 사진 앱 (SharePhotoSaver)
    var onSave: (Data) async -> ShareSaveResult = { await SharePhotoSaver.save(jpeg: $0) }

    @State private var kind: SharePeriodKind = .month
    @State private var offsets: [SharePeriodKind: Int] = [:]
    /// 미리보기 시트에 띄운 레이아웃
    @State private var selected: ShareLayoutID? = nil
    /// 고른 러닝 (nil = 가장 최근). 목록 위치가 아니라 러닝 자체를 기억한다 —
    /// 새 러닝이 동기화돼 목록이 밀려도 보고 있던 카드가 바뀌지 않게.
    @State private var pickedRun: RunSession? = nil
    @State private var ink: ShareInk = .black
    @State private var isSaving = false
    @State private var toast: ShareToastMessage? = nil
    /// 목록에서 못 찾은 러닝(다른 화면에서 받은 기록)은 그대로 보여준다
    @State private var requestedRun: RunSession? = nil
    /// 사진을 고르는 중인 레이아웃 → 사진을 고르면 편집 화면(composer)으로
    @State private var composeLayout: ShareLayoutID? = nil
    @State private var showPhotoPicker = false
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var composer: ShareComposeItem? = nil
    /// 미리보기 시트가 닫힌 뒤 사진 고르기를 시작할 레이아웃 (잠금 해제 직후)
    @State private var pendingCompose: ShareLayoutID? = nil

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
    private func isLocked(_ layout: ShareLayoutID) -> Bool { !isPro && ShareLayoutCatalog.isPro(layout, in: kind) }

    // MARK: Data

    private var builder: ShareSummaryBuilder {
        ShareSummaryBuilder(sessions: sessions,
                            goalType: goalType,
                            goalTarget: { [goalHistory, goalType, goalTarget, distanceUnit] month in
                                SharedDataManager.goalTarget(for: month, history: goalHistory,
                                                             currentType: goalType, currentTarget: goalTarget,
                                                             unit: distanceUnit)
                            },
                            distanceUnit: distanceUnit,
                            monthlyGoal: { month in
                                SharedDataManager.resolvedGoal(for: month, history: goalHistory,
                                    currentType: goalType, currentTarget: goalTarget, unit: distanceUnit)
                            })
    }
    private var context: ShareLayoutContext {
        let type: GoalType
        switch layoutData {
        case .run(let run): type = run.monthGoal.type
        case .period(let period): type = period.monthGoals.first?.progress.type ?? goalType
        case nil: type = goalType
        }
        return ShareLayoutContext(unit: distanceUnit, goalType: type)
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
        // 같은 시각·거리의 기록이 둘이면 id로 먼저 찾아야 이전 버튼이 제자리를 돌지 않는다
        if let i = runsNewestFirst.firstIndex(where: { $0.id == picked.id }) { return i }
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

    private var layoutList: [ShareLayoutID] { ShareLayoutCatalog.layouts(for: kind) }

    // MARK: Body

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                tokens.appBg.ignoresSafeArea()

                GeometryReader { geometry in
                    ScrollViewReader { scrollProxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            QuietPageHeader(title: "Share", guide: .share)
                                .padding(.horizontal, 20)
                                .padding(.bottom, 10.4)
                            kindTabs
                                .guideAnchor(.shareKinds)
                                .padding(.horizontal, 20)
                            periodNavigator
                                .guideAnchor(.sharePeriod)
                                .padding(.horizontal, 20)
                                .padding(.top, 6)

                            if let data = layoutData {
                                gridHeader
                                    .padding(.horizontal, 20)
                                    .padding(.top, 4)
                                    .padding(.bottom, 14)
                                layoutGrid(data, width: geometry.size.width - 40)
                                    .padding(.horizontal, 20)
                            } else {
                                emptyState
                                Spacer(minLength: 12)
                            }
                        }
                        .padding(.top, 4)
                        .padding(.bottom, tabBarHeight + 8)
                    }
                    .guideScroll(scrollProxy, screen: .share)
                    }
                }

                if let toast {
                    toastView(toast)
                        .padding(.bottom, tabBarHeight + 80)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .guideHost(screen: .share, language: appLanguage)
            .navigationTitle(t(.shareTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
        }
        .preferredColorScheme(themeBackground.colorScheme)
        // initial: 공유 탭을 처음 여는 순간에 요청이 이미 와 있을 수 있다
        .onChange(of: runRequest?.id, initial: true) { applyRunRequest() }
        .onChange(of: kind) { selected = nil }
        .sheet(item: $selected, onDismiss: {
            if let layout = pendingCompose {
                pendingCompose = nil
                startCompose(layout)
            }
        }) { layout in
            previewSheet(layout)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(tokens.appBg)
                .preferredColorScheme(themeBackground.colorScheme)
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { loadPickedPhoto() }
        .fullScreenCover(item: $composer) { item in
            if let data = layoutData {
                ShareComposerView(item: item,
                                  title: ShareLayoutCatalog.name(item.layout, in: kind),
                                  data: data,
                                  context: context,
                                  language: appLanguage,
                                  ink: $ink,
                                  onSave: onSave)
            }
        }
    }

    // MARK: Compose (layout → photo → adjust → overlay)

    private func startCompose(_ layout: ShareLayoutID) {
        toast = nil
        composeLayout = layout
        pickerItem = nil
        showPhotoPicker = true
    }

    private func loadPickedPhoto() {
        guard let item = pickerItem, let layout = composeLayout else { return }
        Task { @MainActor in
            defer { pickerItem = nil }
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = SharePhotoLoader.image(from: data) {
                composer = ShareComposeItem(layout: layout, image: image)
            } else {
                showToast(t(.sharePhotoLoadFailed), icon: "exclamationmark.triangle")
            }
        }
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
        HStack(spacing: 4) {
            ForEach(Array(SharePeriodKind.allCases.enumerated()), id: \.element) { i, k in
                if i > 0 { Spacer(minLength: 0) }
                let on = k == kind
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { kind = k }
                    toast = nil
                } label: {
                    Text(kindTitle(k))
                        .font(AppFont.face(on ? .bold : .regular, size: 12))
                        .foregroundColor(on ? tokens.mainText : tokens.subText)
                        .fixedSize()
                        .frame(minHeight: 34)
                        .padding(.bottom, 2)
                        .overlay(alignment: .bottom) {
                            if on { Rectangle().fill(accent).frame(height: 2) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.bottom, 1)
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
        HStack(spacing: 0) {
            navButton(systemName: "chevron.left", enabled: canGoBack, label: t(.sharePrevious)) { step(-1) }
            Spacer()
            Text(navTitle)
                .font(AppFont.face(.medium, size: 14))
                .foregroundColor(tokens.mainText)
                .lineLimit(1)
                .accessibilityLabel(navTitle + ", " + navSubtitle)
            Spacer()
            navButton(systemName: "chevron.right", enabled: canGoForward, label: t(.shareNext)) { step(1) }
        }
    }

    private func navButton(systemName: String, enabled: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            LucideIcon(systemName == "chevron.left" ? "chevron-left" : "chevron-right", size: 17)
                .foregroundColor(tokens.mainText)
                .opacity(enabled ? 1 : 0.35)
                .frame(width: 24, height: 36, alignment: systemName == "chevron.left" ? .leading : .trailing)
                .contentShape(Rectangle())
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

    // MARK: Grid (2 columns, scroll down)

    private var gridHeader: some View {
        HStack {
            Spacer(minLength: 8)
            inkPicker
                .guideAnchor(.shareInk)
        }
    }

    private func layoutGrid(_ data: ShareLayoutData, width: CGFloat) -> some View {
        let tileWidth = max((width - 12) / 2, 0)
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12, alignment: .top),
                                   GridItem(.flexible(), spacing: 12, alignment: .top)],
                         spacing: 20) {
            ForEach(layoutList) { layout in
                Button {
                    toast = nil
                    if isLocked(layout) { selected = layout } else { startCompose(layout) }
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        layoutCard(layout, data: data, width: tileWidth, corner: 16, cell: 6)
                            .guideAnchor(.shareGrid, if: layout == layoutList.first)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(ShareLayoutCatalog.name(layout, in: kind))
                                .font(AppFont.face(.medium, size: 13))
                                .tracking(-0.2)
                                .foregroundColor(tokens.mainText)
                                .lineLimit(1)
                            Text(ShareLayoutCatalog.facts(layout, in: kind).uppercased())
                                .font(AppFont.mono(size: 9.5))
                                .tracking(0.5)
                                .foregroundColor(tokens.subText)
                                .lineLimit(2)
                        }
                        .padding(.horizontal, 2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(format: t(.sharePreviewA11yFmt), ShareLayoutCatalog.name(layout, in: kind))
                                    + (isLocked(layout) ? " · Pro" : ""))
            }
        }
    }

    /// 체크무늬 위 카드 (투명 PNG 미리보기)
    private func layoutCard(_ layout: ShareLayoutID, data: ShareLayoutData, width: CGFloat,
                            corner: CGFloat, cell: CGFloat) -> some View {
        let height = width * 16 / 9
        return ZStack {
            ShareCheckerboard(ink: ink, cell: cell)
            ShareLayoutView(layout: layout, data: data, context: context)
                .environment(\.shareInk, ink)
                .frame(width: ShareCanvas.size.width, height: ShareCanvas.size.height)
                .scaleEffect(width / ShareCanvas.size.width)
                .frame(width: width, height: height)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if isLocked(layout) {
                Text("PRO")
                    .font(AppFont.mono(size: 9, medium: true))
                    .tracking(0.6)
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(red: 0x20 / 255, green: 0x26 / 255, blue: 0x2B / 255)))
                    .padding(8)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Preview sheet (big card + ink + save)

    private func previewSheet(_ layout: ShareLayoutID) -> some View {
        let locked = isLocked(layout)
        return ZStack(alignment: .bottom) {
            VStack(spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ShareLayoutCatalog.name(layout, in: kind))
                            .font(AppFont.face(.semiBold, size: 17))
                            .tracking(-0.4)
                            .foregroundColor(tokens.mainText)
                        Text(ShareLayoutCatalog.facts(layout, in: kind).uppercased())
                            .font(AppFont.mono(size: 10))
                            .tracking(0.6)
                            .foregroundColor(tokens.subText)
                    }
                    Spacer(minLength: 8)
                    Button {
                        selected = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(tokens.mainText)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(tokens.surface))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t(.shareClosePreview))
                }
                if let data = layoutData {
                    layoutCard(layout, data: data, width: 262, corner: 18, cell: 9)
                        .accessibilityElement()
                        .accessibilityLabel(ShareLayoutCatalog.name(layout, in: kind))
                    HStack(spacing: 8) {
                        inkPicker
                        Spacer(minLength: 0)
                        Button {
                            if locked {
                                unlock()
                            } else {
                                pendingCompose = layout
                                selected = nil
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if isSaving {
                                    ProgressView().tint(tokens.appBg).frame(width: 16, height: 16)
                                } else if locked {
                                    LucideIcon("lock-keyhole", size: 16)
                                } else {
                                    Image(systemName: "photo.on.rectangle").font(.system(size: 15, weight: .semibold))
                                }
                                Text(locked ? t(.shareUnlockPro) : t(.shareChoosePhoto))
                                    .font(AppFont.face(.medium, size: 14))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .foregroundColor(tokens.appBg)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 13)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tokens.mainText))
                        }
                        .buttonStyle(.plain)
                        .disabled(isSaving)
                    }
                    if locked {
                        Text(t(.quietShareProCaption))
                            .font(AppFont.face(.regular, size: 11))
                            .foregroundColor(tokens.subText)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)

            if let toast {
                toastView(toast)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var inkPicker: some View {
        HStack(spacing: 8) {
            ForEach([ShareInk.black, .white], id: \.self) { option in
                let on = option == ink
                Button {
                    ink = option
                    toast = nil
                } label: {
                    Text(option == .white ? t(.shareInkWhite) : t(.shareInkBlack))
                        .font(AppFont.face(.regular, size: 12))
                        .foregroundColor(tokens.mainText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(on ? tokens.mainText : tokens.line, lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    // MARK: Save + toast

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
                Text(text).font(AppFont.face(.semiBold, size: 13))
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
                .font(AppFont.face(.semiBold, size: 16))
                .foregroundColor(tokens.mainText)
            Text(t(.shareNoRunsBody))
                .font(AppFont.face(.regular, size: 13))
                .foregroundColor(tokens.subText)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .padding(.top, 80)
    }
}
