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
    /// 러닝 상세의 공유 버튼으로 들어온 요청 — 바뀔 때마다 Run 탭에서 그 러닝을 연다.
    var runRequest: ShareRunRequest? = nil
    /// 렌더링된 1080×1920 투명 PNG를 저장한다. 기본: 사진 앱 (SharePhotoSaver)
    var onSave: (Data) async -> ShareSaveResult = { await SharePhotoSaver.save(png: $0) }

    @State private var kind: SharePeriodKind = .week
    @State private var offsets: [SharePeriodKind: Int] = [:]
    @State private var variants: [SharePeriodKind: ShareLayoutVariant] = [:]
    /// 최신 러닝부터 0, 1, 2…
    @State private var runIndex: Int = 0
    @State private var ink: ShareInk = .white
    @State private var isSaving = false
    @State private var toast: ShareSaveResult? = nil
    /// 목록에서 못 찾은 러닝(다른 화면에서 받은 기록)은 그대로 보여준다
    @State private var requestedRun: RunSession? = nil

    // MARK: Theme

    private var tokens: ThemeTokens { ThemeTokens(background: themeBackground, accent: themeAccent) }
    private var accent: Color { tokens.accentColor }

    // MARK: Data

    private var builder: ShareSummaryBuilder {
        ShareSummaryBuilder(sessions: sessions,
                            goalType: goalType,
                            goalTarget: { _ in goalTarget },
                            distanceUnit: distanceUnit)
    }
    private var context: ShareLayoutContext {
        ShareLayoutContext(unit: distanceUnit, goalType: goalType)
    }
    /// 최신순
    private var runsNewestFirst: [RunSession] { sessions.sorted { $0.date > $1.date } }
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
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.large)
        }
        .preferredColorScheme(themeBackground.colorScheme)
        .onChange(of: runRequest?.id) { applyRunRequest() }
    }

    /// 러닝 상세 → 공유: Run 탭으로 바꾸고 그 러닝을 고른다.
    /// Log 탭은 기록을 따로 불러와 id가 다르므로 Health 운동 id로 맞춘다.
    private func applyRunRequest() {
        guard let run = runRequest?.run else { return }
        kind = .run
        toast = nil
        if let i = runsNewestFirst.firstIndex(where: {
            $0.id == run.id || ($0.hkWorkoutID != nil && $0.hkWorkoutID == run.hkWorkoutID)
        }) {
            runIndex = i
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
                    Text(Self.kindTitle(k))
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

    static func kindTitle(_ k: SharePeriodKind) -> String {
        switch k {
        case .run:     return "Run"
        case .week:    return "Week"
        case .month:   return "Month"
        case .quarter: return "Quarter"
        case .year:    return "Year"
        }
    }

    // MARK: Period navigator (‹ title ›)

    private var periodNavigator: some View {
        HStack {
            navButton(systemName: "chevron.left", enabled: canGoBack, label: "Previous") { step(-1) }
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
            navButton(systemName: "chevron.right", enabled: canGoForward, label: "Next") { step(1) }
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
            requestedRun = nil
            // 러닝은 최신순 목록이라 과거로 갈수록 index 증가
            runIndex = min(max(runIndex - delta, 0), max(runsNewestFirst.count - 1, 0))
        } else {
            offsets[kind] = min(offset + delta, 0)
        }
    }

    private var canGoForward: Bool {
        kind == .run ? (runIndex > 0 && requestedRun == nil) : offset < 0
    }

    private var canGoBack: Bool {
        if kind == .run { return requestedRun == nil && runIndex < runsNewestFirst.count - 1 }
        guard let oldest = sessions.map(\.date).min() else { return false }
        return builder.interval(of: kind, offset: offset - 1).end > oldest
    }

    private var navTitle: String {
        if kind == .run {
            guard let run = selectedRun else { return "No runs yet" }
            return context.format(run.date, "EEE, MMM d")
        }
        let range = builder.interval(of: kind, offset: offset)
        let last = range.end.addingTimeInterval(-1)
        switch kind {
        case .week:
            return context.format(range.start, "M/d") + " – " + context.format(last, "M/d")
        case .month:
            return context.format(range.start, "MMMM yyyy")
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
        let unitWord: String
        switch kind {
        case .week: unitWord = "week"
        case .month: unitWord = "month"
        case .quarter: unitWord = "quarter"
        default: unitWord = "year"
        }
        switch offset {
        case 0:  return "This \(unitWord)"
        case -1: return "Last \(unitWord)"
        default:
            if kind == .quarter {
                let range = builder.interval(of: kind, offset: offset)
                return context.format(range.start, "MMM") + " — " + context.format(range.end.addingTimeInterval(-1), "MMM")
            }
            return "\(-offset) \(unitWord)s ago"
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
                    .accessibilityLabel("\(Self.kindTitle(kind)) layout \(ShareLayoutCatalog.title(kind, v))")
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
        .shadow(color: .black.opacity(0.22), radius: 14, y: 10)
        .allowsHitTesting(false)
    }

    private var pageDots: some View {
        let selected = variants[kind] ?? .a
        return HStack(spacing: 5) {
            ForEach(variantList) { v in
                let on = v == selected
                Capsule()
                    .fill(on ? accent : tokens.subText.opacity(0.35))
                    .frame(width: on ? 16 : 6, height: 6)
                    .animation(.easeInOut(duration: 0.15), value: on)
                    .onTapGesture { variants[kind] = v }
            }
        }
        .frame(height: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Layout \(ShareLayoutCatalog.title(kind, selected))")
        .accessibilityValue("\((variantList.firstIndex(of: selected) ?? 0) + 1) of \(variantList.count)")
    }

    // MARK: Action bar (Text color + Save image)

    private func actionBar(_ data: ShareLayoutData) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Text color")
                    .font(.pretendard(.semiBold, size: 12))
                    .foregroundColor(tokens.subText)
                inkPicker
            }
            Button {
                save(data)
            } label: {
                HStack(spacing: 8) {
                    if isSaving {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 16, weight: .bold))
                    }
                    Text("Save image")
                        .font(.pretendard(.bold, size: 15))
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
                        Text(option == .white ? "White" : "Black")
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
            withAnimation(.easeOut(duration: 0.2)) { toast = result }
            if result == .saved { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if toast == result { withAnimation(.easeIn(duration: 0.2)) { toast = nil } }
        }
    }

    private func toastView(_ result: ShareSaveResult) -> some View {
        let text: String
        let icon: String
        switch result {
        case .saved:  text = "Saved to Photos"; icon = "checkmark"
        case .denied: text = "Allow Photos access in Settings"; icon = "exclamationmark.triangle"
        case .failed: text = "Couldn't save the image"; icon = "exclamationmark.triangle"
        }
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
            Text("No runs to share yet")
                .font(.pretendard(.semiBold, size: 16))
                .foregroundColor(tokens.mainText)
            Text("Your runs from Apple Health will show up here.")
                .font(.pretendard(.regular, size: 13))
                .foregroundColor(tokens.subText)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 32)
        .padding(.top, 80)
    }
}
