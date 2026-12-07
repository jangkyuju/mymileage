//
//  ModernComponents.swift
//  MotivationRun — HMG Design System Components
//

import SwiftUI
import UIKit
import CoreText

/// Lucide line icon bundled as a template vector asset (matches the Quiet Performance mockup).
struct LucideIcon: View {
    let name: String
    var size: CGFloat = 17
    init(_ name: String, size: CGFloat = 17) { self.name = name; self.size = size }
    var body: some View {
        Image("lucide-\(name)")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct QuietPageHeader: View {
    var title: String? = nil
    var subtitle: String? = nil
    var titleSize: CGFloat = 29
    @EnvironmentObject private var themeStore: ThemeStore
    private var tokens: ThemeTokens { themeStore.tokens }

    var body: some View {
        VStack(alignment: .leading, spacing: 23) {
            HStack {
                Text("MyMileage")
                    .font(AppFont.scaled(.bold, size: 20, relativeTo: .headline))
                    .tracking(-0.9)
                    .foregroundStyle(tokens.mainText)
                Spacer()
                LucideIcon("move-up-right", size: 16)
                    .foregroundStyle(tokens.accentColor)
                    .frame(width: 30, height: 30)
                    .background(tokens.accentSurface, in: Circle())
                    .accessibilityHidden(true)
            }
            if let title {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(AppFont.scaled(.semiBold, size: titleSize, relativeTo: .largeTitle)).tracking(-1).foregroundStyle(tokens.mainText)
                    if let subtitle {
                        Text(subtitle).font(AppFont.callout()).foregroundStyle(tokens.subText)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

// MARK: - Pretendard Font Extension

extension Font {
    static func pretendard(_ weight: PretendardWeight, size: CGFloat) -> Font {
        .custom(weight.postScriptName, size: size)
    }
}

enum PretendardWeight {
    case light, regular, medium, semiBold, bold, extraBold

    var postScriptName: String {
        switch self {
        case .light:     return "Pretendard-Light"
        case .regular:   return "Pretendard-Regular"
        case .medium:    return "Pretendard-Medium"
        case .semiBold:  return "Pretendard-SemiBold"
        case .bold:      return "Pretendard-Bold"
        case .extraBold: return "Pretendard-ExtraBold"
        }
    }
}

// MARK: - Floating Tab Bar (HMG Design · Pill Card)

struct FloatingTabBar: View {
    @Binding var selectedTab: Int
    let isDark: Bool
    let appBg: Color
    let cardBg: Color
    let primaryColor: Color
    let primarySoft: Color
    let inkLow: Color

    private var safeBottom: CGFloat {
        UIApplication.shared
            .connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.windows.first(where: { $0.isKeyWindow })?
            .safeAreaInsets.bottom ?? 0
    }

    private func selectTab(_ i: Int) {
        guard i != selectedTab else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeInOut(duration: 0.15)) { selectedTab = i }
    }

    private let tabs: [(icon: String, label: String)] = [
        ("chart-no-axes-combined", "Dashboard"),
        ("list",                   "Log"),
        ("calendar-days",          "Calendar"),
        ("share-2",                "Share"),
        ("settings-2",             "Settings"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            // Gradient fades content into solid bg — transparent at top, solid at bottom
            LinearGradient(
                colors: [appBg.opacity(0), appBg],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 20)
            .allowsHitTesting(false)

            // Pill card on solid background (blocks all content below)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(0..<tabs.count, id: \.self) { i in
                        let on = selectedTab == i
                        VStack(spacing: 5) {
                            LucideIcon(tabs[i].icon, size: 19)
                            Text(tabs[i].label)
                                .font(AppFont.face(on ? .semiBold : .regular, size: 11))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .foregroundColor(on ? primaryColor : inkLow)
                        .frame(maxWidth: .infinity, minHeight: 43)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(on ? primarySoft : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .accessibilityLabel(Text(tabs[i].label))
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                        .onTapGesture { selectTab(i) }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 22)
                        .fill(cardBg)

                )
                .padding(.horizontal, 12)
                .padding(.bottom, 1)
            }
            .frame(maxWidth: .infinity)
            .background(appBg)
        }
    }
}

// MARK: - App Type Scale (3번: Dynamic Type 대응)
//
// .custom(name:size:relativeTo:)은 기본 콘텐츠 크기에서 기존 고정 사이즈와
// 동일하게 렌더링되며, 사용자가 큰 텍스트를 켰을 때만 스케일된다.
// 공유카드 Export·위젯에는 사용하지 말 것 (Export 레이아웃 고정 유지).

enum AppFont {
    // The approved web design uses the variable DM Sans optical-size and weight axes.
    // Resolve those axes explicitly so UIKit does not substitute a system font.
    static func uiFont(_ weight: PretendardWeight, size: CGFloat) -> UIFont {
        let weights: [PretendardWeight: CGFloat] = [.light: 300, .regular: 400, .medium: 500,
                                                   .semiBold: 600, .bold: 700, .extraBold: 800]
        let variation: [NSNumber: NSNumber] = [
            NSNumber(value: 0x77676874): NSNumber(value: Double(weights[weight] ?? 400)),
            NSNumber(value: 0x6F70737A): NSNumber(value: Double(min(40, max(9, size))))
        ]
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: "DMSans-9ptRegular", .size: size,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): variation
        ])
        return UIFont(descriptor: descriptor, size: size)
    }
    static func face(_ weight: PretendardWeight, size: CGFloat) -> Font {
        Font(uiFont(weight, size: size))
    }
    static func number(size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        .custom("BarlowCondensed-SemiBold", size: size, relativeTo: style)
    }
    static func mono(size: CGFloat = 11, medium: Bool = false) -> Font {
        .custom(medium ? "IBMPlexMono-Medium" : "IBMPlexMono-Regular", size: size, relativeTo: .caption)
    }
    static func scaled(_ weight: PretendardWeight, size: CGFloat, relativeTo style: Font.TextStyle) -> Font {
        let uiStyle: UIFont.TextStyle
        switch style {
        case .largeTitle: uiStyle = .largeTitle
        case .title: uiStyle = .title1
        case .headline: uiStyle = .headline
        case .caption: uiStyle = .caption1
        case .caption2: uiStyle = .caption2
        case .callout: uiStyle = .callout
        default: uiStyle = .body
        }
        return Font(UIFontMetrics(forTextStyle: uiStyle).scaledFont(for: uiFont(weight, size: size)))
    }
    static func largeTitle(_ weight: PretendardWeight = .semiBold) -> Font { scaled(weight, size: 29, relativeTo: .largeTitle) }
    static func title(_ weight: PretendardWeight = .semiBold) -> Font { scaled(weight, size: 24, relativeTo: .title) }
    static func headline(_ weight: PretendardWeight = .semiBold) -> Font { scaled(weight, size: 15, relativeTo: .headline) }
    static func body(_ weight: PretendardWeight = .regular) -> Font { scaled(weight, size: 13, relativeTo: .body) }
    static func callout(_ weight: PretendardWeight = .regular) -> Font { scaled(weight, size: 12, relativeTo: .callout) }
    static func caption(_ weight: PretendardWeight = .regular) -> Font { scaled(weight, size: 11, relativeTo: .caption) }
    static func caption2(_ weight: PretendardWeight = .regular, size: CGFloat = 11) -> Font { scaled(weight, size: size, relativeTo: .caption2) }
}

// MARK: - App Card (HMG · 16px radius · subtle shadow)

struct AppCard<Content: View>: View {
    let pad: CGFloat
    let isDark: Bool
    let cardBg: Color
    let content: Content

    init(pad: CGFloat = 16, isDark: Bool, cardBg: Color, @ViewBuilder content: () -> Content) {
        self.pad = pad
        self.isDark = isDark
        self.cardBg = cardBg
        self.content = content()
    }

    var body: some View {
        content
            .padding(pad)
            .background(
                RoundedRectangle(cornerRadius: QuietStyle.cardRadius)
                    .fill(cardBg)

            )
    }
}

// MARK: - Goal Progress Ring (Dashboard Hero)

struct GoalProgressRing: View {
    let progress: Double
    let isDark: Bool
    @EnvironmentObject private var themeStore: ThemeStore
    private var tokens: ThemeTokens { themeStore.tokens }
    private var fraction: Double { min(max(progress, 0), 1) }

    var body: some View {
        ZStack {
            // 목업 .ring: 66pt 원 안쪽 5pt 띠 (conic-gradient, 끝이 각진 모양)
            Circle().inset(by: 2.5).stroke(tokens.accentColor.opacity(0.15), lineWidth: 5)
            Circle().inset(by: 2.5)
                .trim(from: 0, to: fraction)
                .stroke(tokens.accentColor, style: StrokeStyle(lineWidth: 5, lineCap: .butt))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.4), value: progress)
            Text("\(Int((fraction * 100 + 1e-10).rounded(.down)))%")
                .font(AppFont.face(.semiBold, size: 17))
                .foregroundStyle(tokens.mainText)
                .minimumScaleFactor(0.7)
        }
        .frame(width: 66, height: 66)
    }
}

// MARK: - Legacy Progress Ring (used by widget preview, kept for compat)

struct ProgressRing: View {
    let progress: Double
    let primaryColor: Color
    let size: CGFloat = 140

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color(hex: "#E9EAEC"), lineWidth: 8)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    LinearGradient(
                        colors: [primaryColor, primaryColor.opacity(0.7)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.6), value: progress)
            VStack(spacing: 4) {
                Text(String(format: "%.0f%%", progress * 100))
                    .font(.pretendard(.bold, size: 32))
                    .foregroundColor(primaryColor)
                Text("of goal")
                    .font(.pretendard(.medium, size: 12))
                    .foregroundColor(Color(hex: "#8E949F"))
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Stat Chip (Dashboard Summary 2×3 Grid)

struct StatChip: View {
    let icon: String
    let value: String
    let unit: String
    let label: String
    let accentColor: Color
    let accentSoft: Color
    let isDark: Bool
    let cardBg: Color
    var compact: Bool = false

    private var bg: ThemeBackground { isDark ? .black : .white }
    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 7) {
            Text(label)
                .font(AppFont.caption())
                .foregroundStyle(bg.subText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: compact ? 2 : 3) {
                    number
                    if !unit.isEmpty { Text(unit).font(AppFont.caption()).foregroundStyle(bg.subText) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    number
                    if !unit.isEmpty { Text(unit).font(AppFont.caption()).foregroundStyle(bg.subText) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, compact ? 0 : 10)
        .padding(.vertical, compact ? 0 : 12)
        .background(compact ? Color.clear : cardBg, in: RoundedRectangle(cornerRadius: 14))
    }
    private var number: some View {
        Text(value)
            .font(compact ? AppFont.scaled(.semiBold, size: 13, relativeTo: .callout) : AppFont.scaled(.semiBold, size: 18, relativeTo: .title2))
            .tracking(compact ? -0.4 : -0.7)
            .foregroundStyle(bg.mainText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

// MARK: - Eyebrow Label

struct EyebrowLabel: View {
    let text: String
    let color: Color
    var size: CGFloat = 11

    var body: some View {
        Text(text.uppercased())
            .font(AppFont.mono(size: size, medium: true))
            .foregroundColor(color)
            .tracking(1.2)
    }
}

// MARK: - Segmented Picker (HMG style)

struct HMGSegmentedPicker: View {
    let options: [String]
    @Binding var selected: Int
    let isDark: Bool
    let cardBg: Color
    let lineSoft: Color
    let inkMid: Color
    let inkColor: Color

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { i in
                let on = selected == i
                Button(action: { selected = i }) {
                    Text(options[i])
                        .font(.pretendard(on ? .bold : .medium, size: 12.5))
                        .foregroundColor(on ? inkColor : inkMid)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(on ? cardBg : Color.clear)
                                .shadow(
                                    color: on ? (isDark ? .black.opacity(0.4) : Color(hex: "#0D1220").opacity(0.06)) : .clear,
                                    radius: 1, x: 0, y: 1
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(lineSoft)
        )
    }
}

// MARK: - Toggle Row (Settings)

struct SettingsToggleRow: View {
    let icon: String
    let iconBg: Color
    let iconColor: Color
    let title: String
    @Binding var isOn: Bool
    let isDark: Bool
    let inkColor: Color
    let lineSoft: Color
    let isLast: Bool

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 9)
                    .fill(iconBg)
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(iconColor)
            }
            Text(title)
                .font(.pretendard(.semiBold, size: 14))
                .foregroundColor(inkColor)
                .frame(maxWidth: .infinity, alignment: .leading)
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(iconColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            if !isLast {
                Rectangle()
                    .fill(lineSoft)
                    .frame(height: 1)
                    .padding(.leading, 58)
            }
        }
    }
}

// MARK: - Settings Chevron Row

struct SettingsChevronRow: View {
    let icon: String
    let iconBg: Color
    let iconColor: Color
    let title: String
    var value: String = ""
    var isDanger: Bool = false
    let isDark: Bool
    let inkColor: Color
    let inkMid: Color
    let inkOff: Color
    let lineSoft: Color
    let isLast: Bool
    var action: (() -> Void)? = nil

    var body: some View {
        Button(action: { action?() }) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(iconBg)
                        .frame(width: 30, height: 30)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(iconColor)
                }
                Text(title)
                    .font(.pretendard(.semiBold, size: 14))
                    .foregroundColor(isDanger ? Color(hex: "#F13E3E") : inkColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !value.isEmpty {
                    Text(value)
                        .font(.pretendard(.regular, size: 13))
                        .foregroundColor(inkMid)
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(inkOff)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .bottom) {
            if !isLast {
                Rectangle()
                    .fill(lineSoft)
                    .frame(height: 1)
                    .padding(.leading, 58)
            }
        }
    }
}

// MARK: - ModernCard (legacy compat)

struct ModernCard<Content: View>: View {
    let content: Content
    let isDark: Bool

    init(isDark: Bool, @ViewBuilder content: () -> Content) {
        self.isDark = isDark
        self.content = content()
    }

    var body: some View {
        content
            .padding(16)
            .background(isDark ? Color(hex: "#161A22") : Color.white)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isDark ? Color(hex: "#262B36") : Color(hex: "#ECEEF1"), lineWidth: 1)
            )
    }
}

// MARK: - HeatmapCell (legacy compat)

struct HeatmapCell: View {
    let value: Double
    let isDark: Bool
    let primaryColor: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(
                LinearGradient(
                    colors: [
                        isDark ? Color(hex: "#1A2640") : primaryColor.opacity(0.1),
                        primaryColor.opacity(Double(value))
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isDark ? Color(hex: "#262B36") : Color(hex: "#ECEEF1"), lineWidth: 0.5)
            )
    }
}

// MARK: - ModernStatCard (legacy compat)

struct ModernStatCard: View {
    let icon: String
    let value: String
    let unit: String
    let label: String
    let accentColor: Color
    let isDark: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 28, height: 28)
                    .background(accentColor)
                    .cornerRadius(6)
                Spacer()
            }
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(value)
                    .font(.pretendard(.bold, size: 18))
                    .foregroundColor(isDark ? Color(hex: "#F2F3F5") : Color(hex: "#0E1116"))
                if !unit.isEmpty {
                    Text(unit)
                        .font(.pretendard(.medium, size: 11))
                        .foregroundColor(isDark ? Color(hex: "#6B768C") : Color(hex: "#8E949F"))
                }
            }
            Text(label)
                .font(.pretendard(.medium, size: 11))
                .foregroundColor(isDark ? Color(hex: "#6B768C") : Color(hex: "#8E949F"))
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(isDark ? Color(hex: "#1B2029") : Color(hex: "#FAFBFD"))
        .cornerRadius(8)
        .frame(minHeight: 100)
    }
}

// MARK: - SegmentedStatContainer (legacy compat)

struct SegmentedStatContainer: View {
    let distance: String
    let duration: String
    let calories: String
    let accentColor: Color
    let isDark: Bool

    var body: some View {
        HStack(spacing: 12) {
            StatPill(icon: "figure.run",  value: distance, label: "Distance", accentColor: accentColor, isDark: isDark)
            StatPill(icon: "clock.fill",  value: duration, label: "Duration",  accentColor: accentColor, isDark: isDark)
            StatPill(icon: "flame.fill",  value: calories, label: "Calories",  accentColor: accentColor, isDark: isDark)
        }
    }
}

struct StatPill: View {
    let icon: String
    let value: String
    let label: String
    let accentColor: Color
    let isDark: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(accentColor)
            Text(value)
                .font(.pretendard(.bold, size: 13))
                .foregroundColor(isDark ? Color(hex: "#F2F3F5") : Color(hex: "#0E1116"))
            Text(label)
                .font(.pretendard(.medium, size: 10))
                .foregroundColor(isDark ? Color(hex: "#6B768C") : Color(hex: "#8E949F"))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(isDark ? Color(hex: "#1A2640") : accentColor.opacity(0.08))
        .cornerRadius(8)
    }
}


/// 목업의 작은 스위치 (34×20, 둥근 트랙 + 16pt 손잡이)
struct QuietToggle: View {
    @Binding var isOn: Bool
    let accent: Color
    let off: Color
    let knob: Color
    let label: String

    var body: some View {
        Button { isOn.toggle() } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? accent : off).frame(width: 34, height: 20)
                Circle().fill(knob)
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.13), radius: 1.5, y: 1)
                    .padding(2)
            }
            .frame(width: 34, height: 20)
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: isOn)
        .accessibilityRepresentation { Toggle(label, isOn: $isOn) }
    }
}
