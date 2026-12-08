import SwiftUI
import UIKit

// MARK: - 화면 안내(코치마크)
//
// 각 탭 헤더의 ↗ 버튼을 누르면 화면을 어둡게 깔고, 요소를 하나씩 밝혀 설명한다.
// - 대상 요소: `.guideAnchor(.x)` 로 표시 (위치는 anchor preference 로 모은다)
// - 탭 루트: `.guideHost(screen:language:)` 로 오버레이를 붙인다
// - 스크롤: `.guideScroll(proxy, screen:)` 로 다음 대상이 화면에 들어오게 한다

enum GuideScreen: String, CaseIterable {
    case dashboard, log, calendar, share, settings
}

enum GuideTarget: String, Hashable {
    case help
    case dashMonth, dashGoal, dashChart, dashSummary
    case logMonth, logOverview, logList
    case calMonth, calGrid, calSummary, calDay
    case shareKinds, sharePeriod, shareInk, shareGrid
    case setAppearance, setGoal, setUnitLanguage, setReminder
    case setHealth, setConnections, setSources, setSync, setWidget
}

struct GuideStep {
    /// nil 이면 밝힐 요소 없이 가운데 카드 (+ 당기기 손짓)
    let target: GuideTarget?
    var radius: CGFloat = QuietStyle.cardRadius
    var pullHint = false

    /// 스크롤로 화면에 들일 요소 (대상이 없으면 맨 위)
    var scrollTarget: GuideTarget { target ?? .help }

    static func steps(_ screen: GuideScreen) -> [GuideStep] {
        switch screen {
        case .dashboard:
            return [GuideStep(target: .dashMonth, radius: 12), GuideStep(target: .dashGoal),
                    GuideStep(target: .dashChart), GuideStep(target: .dashSummary, radius: 20),
                    GuideStep(target: nil, pullHint: true), GuideStep(target: .help, radius: 22)]
        case .log:
            return [GuideStep(target: .logMonth, radius: 12), GuideStep(target: .logOverview, radius: 20),
                    GuideStep(target: .logList), GuideStep(target: .help, radius: 22)]
        case .calendar:
            return [GuideStep(target: .calMonth, radius: 12), GuideStep(target: .calGrid),
                    GuideStep(target: .calSummary, radius: 20), GuideStep(target: .calDay, radius: 20),
                    GuideStep(target: .help, radius: 22)]
        case .share:
            return [GuideStep(target: .shareKinds, radius: 12), GuideStep(target: .sharePeriod, radius: 12),
                    GuideStep(target: .shareInk, radius: 14), GuideStep(target: .shareGrid),
                    GuideStep(target: .help, radius: 22)]
        case .settings:
            return [GuideStep(target: .setAppearance), GuideStep(target: .setGoal, radius: 14),
                    GuideStep(target: .setUnitLanguage, radius: 14), GuideStep(target: .setReminder, radius: 14),
                    GuideStep(target: .setHealth, radius: 14), GuideStep(target: .setConnections),
                    GuideStep(target: .setSources, radius: 14), GuideStep(target: .setSync, radius: 14),
                    GuideStep(target: .setWidget, radius: 14), GuideStep(target: .help, radius: 22)]
        }
    }
}

// MARK: - Store

@MainActor
final class GuideStore: ObservableObject {
    @Published private(set) var screen: GuideScreen?
    @Published private(set) var index = 0

    private let haptic = UIImpactFeedbackGenerator(style: .light)

    var steps: [GuideStep] { screen.map(GuideStep.steps) ?? [] }
    var step: GuideStep? { steps.indices.contains(index) ? steps[index] : nil }
    /// 단계가 바뀔 때마다 달라지는 값 (스크롤 트리거)
    var stepKey: String { "\(screen?.rawValue ?? "-")-\(index)" }

    func start(_ s: GuideScreen) {
        index = 0
        withAnimation(.easeInOut(duration: 0.25)) { screen = s }
        haptic.impactOccurred()
    }

    func next() {
        guard screen != nil else { return }
        if index + 1 < steps.count {
            withAnimation(.spring(duration: 0.35)) { index += 1 }
            haptic.impactOccurred()
        } else {
            finish()
        }
    }

    func back() {
        guard index > 0 else { return }
        withAnimation(.spring(duration: 0.35)) { index -= 1 }
        haptic.impactOccurred()
    }

    func finish() {
        withAnimation(.easeOut(duration: 0.2)) { screen = nil }
        index = 0
    }

    // 처음 한 번 자동으로 보여주는 대시보드 안내
    private static let autoShownKey = "guideDashboardAutoShown_v1"
    func startDashboardOnce() {
        guard !UserDefaults.standard.bool(forKey: Self.autoShownKey) else { return }
        UserDefaults.standard.set(true, forKey: Self.autoShownKey)
        start(.dashboard)
    }
}

// MARK: - 헤더 버튼에서 안내 시작

private struct StartGuideKey: EnvironmentKey {
    static let defaultValue: ((GuideScreen) -> Void)? = nil
}

extension EnvironmentValues {
    /// 헤더 ↗ 버튼이 호출한다. 없으면 버튼은 장식으로만 보인다.
    var startGuide: ((GuideScreen) -> Void)? {
        get { self[StartGuideKey.self] }
        set { self[StartGuideKey.self] = newValue }
    }
}

// MARK: - Anchors

struct GuideAnchorKey: PreferenceKey {
    static let defaultValue: [GuideTarget: Anchor<CGRect>] = [:]
    static func reduce(value: inout [GuideTarget: Anchor<CGRect>], nextValue: () -> [GuideTarget: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// 안내에서 밝힐 요소. 스크롤 대상 id 로도 쓴다.
    func guideAnchor(_ target: GuideTarget) -> some View {
        id(target).anchorPreference(key: GuideAnchorKey.self, value: .bounds) { [target: $0] }
    }

    @ViewBuilder
    func guideAnchor(_ target: GuideTarget, if condition: Bool) -> some View {
        if condition { guideAnchor(target) } else { self }
    }

    func guideHost(screen: GuideScreen, language: AppLanguage) -> some View {
        modifier(GuideHost(screen: screen, language: language))
    }

    func guideScroll(_ proxy: ScrollViewProxy, screen: GuideScreen) -> some View {
        modifier(GuideScroll(proxy: proxy, screen: screen))
    }
}

private struct GuideScroll: ViewModifier {
    let proxy: ScrollViewProxy
    let screen: GuideScreen
    @EnvironmentObject private var guide: GuideStore

    func body(content: Content) -> some View {
        content.onChange(of: guide.stepKey) {
            guard guide.screen == screen, let step = guide.step else { return }
            let target = step.scrollTarget
            withAnimation(.easeInOut(duration: 0.35)) {
                proxy.scrollTo(target, anchor: target == .help ? .top : .center)
            }
        }
    }
}

private struct GuideHost: ViewModifier {
    let screen: GuideScreen
    let language: AppLanguage
    @EnvironmentObject private var guide: GuideStore
    @EnvironmentObject private var themeStore: ThemeStore

    func body(content: Content) -> some View {
        let active = guide.screen == screen
        content
            .overlayPreferenceValue(GuideAnchorKey.self) { anchors in
                if active, let step = guide.step {
                    GeometryReader { geo in
                        let copy = GuideCopy.step(screen, guide.index, language)
                        GuideOverlay(
                            rect: step.target.flatMap { anchors[$0] }.map { geo[$0] },
                            radius: step.radius,
                            pullHint: step.pullHint,
                            title: copy.title,
                            message: copy.body,
                            index: guide.index,
                            count: guide.steps.count,
                            size: geo.size,
                            safe: geo.safeAreaInsets,
                            tokens: themeStore.tokens,
                            ui: GuideCopy.ui(language),
                            onNext: guide.next,
                            onBack: guide.back,
                            onClose: guide.finish
                        )
                    }
                    .ignoresSafeArea()
                    .transition(.opacity)
                }
            }
            .toolbar(active ? .hidden : .visible, for: .tabBar)
    }
}

// MARK: - Overlay

private struct GuideOverlay: View {
    let rect: CGRect?
    let radius: CGFloat
    let pullHint: Bool
    let title: String
    let message: String
    let index: Int
    let count: Int
    let size: CGSize
    let safe: EdgeInsets
    let tokens: ThemeTokens
    let ui: GuideCopy.UI
    let onNext: () -> Void
    let onBack: () -> Void
    let onClose: () -> Void

    @State private var cardHeight: CGFloat = 190

    private var topLimit: CGFloat { max(safe.top, 20) + 6 }
    private var bottomLimit: CGFloat { size.height - max(safe.bottom, 12) - 6 }

    /// 밝힐 영역: 요소보다 조금 크게, 보이는 영역 안으로 자른다
    private var hole: CGRect? {
        guard let rect, rect.width > 1, rect.height > 1 else { return nil }
        let r = rect.insetBy(dx: -6, dy: -6)
        let top = max(r.minY, topLimit)
        let bottom = min(r.maxY, bottomLimit)
        guard bottom - top > 10 else { return nil }
        return CGRect(x: max(r.minX, 8), y: top, width: min(r.maxX, size.width - 8) - max(r.minX, 8), height: bottom - top)
    }

    private var cardWidth: CGFloat { min(size.width - 40, 380) }

    private var cardTop: CGFloat {
        guard let hole else {
            return pullHint ? size.height * 0.5 : (size.height - cardHeight) / 2
        }
        let below = hole.maxY + 14
        if below + cardHeight <= bottomLimit { return below }
        let above = hole.minY - 14 - cardHeight
        if above >= topLimit { return above }
        return bottomLimit - cardHeight
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            SpotlightShape(hole: hole, radius: radius + 4)
                .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
                .contentShape(Rectangle())
                .onTapGesture(perform: onNext)
                .accessibilityHidden(true)

            if let hole {
                RoundedRectangle(cornerRadius: radius + 6, style: .continuous)
                    .stroke(tokens.accentColor.opacity(0.85), lineWidth: 2)
                    .frame(width: hole.width + 4, height: hole.height + 4)
                    .position(x: hole.midX, y: hole.midY)
                    .allowsHitTesting(false)
            }

            if pullHint && hole == nil {
                PullHint(color: tokens.accentColor)
                    .position(x: size.width / 2, y: cardTop - 100)
                    .allowsHitTesting(false)
            }

            card
                .frame(width: cardWidth)
                .background(GeometryReader { g in
                    Color.clear.preference(key: GuideCardHeightKey.self, value: g.size.height)
                })
                .onPreferenceChange(GuideCardHeightKey.self) { cardHeight = $0 }
                .offset(x: (size.width - cardWidth) / 2, y: cardTop)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(.spring(duration: 0.35), value: index)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule()
                        .fill(i <= index ? tokens.accentColor : tokens.line)
                        .frame(width: i == index ? 14 : 6, height: 4)
                }
                Spacer(minLength: 8)
                Text("\(index + 1) / \(count)")
                    .font(AppFont.mono(size: 11))
                    .foregroundStyle(tokens.subText)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tokens.subText)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ui.close)
                .padding(.trailing, -8)
            }
            .frame(height: 24)

            Text(title)
                .font(AppFont.face(.semiBold, size: 17))
                .tracking(-0.3)
                .foregroundStyle(tokens.mainText)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(AppFont.face(.regular, size: 14))
                .lineSpacing(3)
                .foregroundStyle(tokens.subText)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button(index == 0 ? ui.skip : ui.back) {
                    index == 0 ? onClose() : onBack()
                }
                .font(AppFont.face(.regular, size: 14))
                .foregroundStyle(tokens.subText)
                .frame(minHeight: 44)
                .buttonStyle(.plain)
                Spacer()
                Button(action: onNext) {
                    Text(index + 1 == count ? ui.done : ui.next)
                        .font(AppFont.face(.semiBold, size: 14))
                        .foregroundStyle(tokens.accentForeground)
                        .padding(.horizontal, 20)
                        .frame(height: 40)
                        .background(tokens.accentColor, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(tokens.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
        .accessibilityElement(children: .contain)
    }
}

private struct GuideCardHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 190
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct SpotlightShape: Shape {
    let hole: CGRect?
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path(rect)
        if let hole {
            p.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
        }
        return p
    }
}

/// 아래로 당기는 손짓
private struct PullHint: View {
    let color: Color

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [.white.opacity(0), .white.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                .frame(width: 2, height: 120)
            PhaseAnimator([0.0, 1.0, 1.0]) { phase in
                Circle()
                    .fill(.white.opacity(0.92))
                    .frame(width: 44, height: 44)
                    .overlay(Image(systemName: "arrow.down").font(.system(size: 18, weight: .semibold)).foregroundStyle(color))
                    .offset(y: phase * 70)
                    .opacity(phase == 0 ? 0.4 : 1)
            } animation: { phase in
                phase == 1 ? .easeInOut(duration: 0.9) : .easeOut(duration: 0.3)
            }
        }
        .frame(width: 60, height: 130, alignment: .top)
    }
}
