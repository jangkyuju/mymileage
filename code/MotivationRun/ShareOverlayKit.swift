//
//  ShareOverlayKit.swift
//  MotivationRun
//
//  공유 화면 투명 PNG 레이아웃의 그리기 부품.
//  디자인 캔버스(Run Share Layouts, 카드 300×533)를 360×640 캔버스로 옮긴다:
//  디자인 px × 1.2 = 캔버스 pt, 저장은 ×3 → 1080×1920 PNG.
//
//  - 배경은 항상 투명. 글자색만 흰색 / 검은색 (ShareInk).
//  - 위 13% / 아래 15%는 인스타그램 UI 영역이라 비운다 (ShareCanvas.safe*).
//  - Export는 Dynamic Type 영향을 받지 않도록 고정 크기로 렌더링한다.
//

import SwiftUI
import UIKit
import CoreText

// MARK: - Canvas

enum ShareCanvas {
    /// 렌더링 캔버스 (pt). ×3 = 1080×1920
    static let size = CGSize(width: 360, height: 640)
    static let exportScale: CGFloat = 3
    /// 디자인 px → 캔버스 pt
    static let k: CGFloat = 1.2
    static func d(_ designPx: CGFloat) -> CGFloat { designPx * k }

    /// 좌우 여백 (디자인 22px)
    static let sideInset: CGFloat = d(22)
    /// 위 안전 영역 (디자인 68px ≈ 13%)
    static let safeTop: CGFloat = d(68)
    /// 아래 안전 영역 (디자인 80px = 15%)
    static let safeBottom: CGFloat = d(80)
}

// MARK: - Ink (글자색)

enum ShareInk: String, CaseIterable, Identifiable {
    case white, black
    var id: String { rawValue }

    private var base: Color {
        self == .white ? .white : Color(red: 11 / 255, green: 12 / 255, blue: 16 / 255) // #0B0C10
    }
    /// 주 색 (숫자·막대)
    var fg: Color { base }
    /// 보조 글자 (라벨·단위)
    var f2: Color { base.opacity(self == .white ? 0.72 : 0.70) }
    /// 흐린 선·점선
    var f3: Color { base.opacity(self == .white ? 0.38 : 0.36) }
    /// 트랙·빈 칸
    var f4: Color { base.opacity(self == .white ? 0.18 : 0.13) }
    /// fg 위에 올리는 반대색 (달력 타일 안 숫자)
    var inverse: Color { self == .white ? Color(red: 11 / 255, green: 12 / 255, blue: 16 / 255) : .white }

    /// 흰 글자는 밝은 사진 위에서도 읽히도록 약한 그림자
    var shadowColor: Color { self == .white ? .black.opacity(0.35) : .clear }
}

private struct ShareInkKey: EnvironmentKey {
    static let defaultValue: ShareInk = .white
}

extension EnvironmentValues {
    var shareInk: ShareInk {
        get { self[ShareInkKey.self] }
        set { self[ShareInkKey.self] = newValue }
    }
}

// MARK: - Typography

enum ShareType {
    static func font(_ weight: PretendardWeight, _ designPx: CGFloat) -> Font {
        AppFont.face(weight, size: ShareCanvas.d(designPx))
    }
    /// em 단위 자간 → pt
    static func tracking(_ em: CGFloat, _ designPx: CGFloat) -> CGFloat {
        em * ShareCanvas.d(designPx)
    }
}

// MARK: - Card container

/// 360×640 투명 카드. 내용은 아래(또는 위) 안전 영역 안에 붙는다.
struct ShareCard<Content: View>: View {
    var alignment: Alignment = .bottomLeading
    @ViewBuilder var content: () -> Content
    @Environment(\.shareInk) private var ink

    var body: some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .padding(.horizontal, ShareCanvas.sideInset)
            .padding(.top, ShareCanvas.safeTop)
            .padding(.bottom, ShareCanvas.safeBottom)
            .frame(width: ShareCanvas.size.width, height: ShareCanvas.size.height)
            .shadow(color: ink.shadowColor, radius: ShareCanvas.d(4) / 2, x: 0, y: ShareCanvas.d(1))
            .environment(\.dynamicTypeSize, .large)
    }
}

// MARK: - Text pieces

/// 작은 대문자 라벨 (디자인 .lb: 9px 600 · 자간 .2em)
struct ShareLabel: View {
    let text: String
    var size: CGFloat = 9
    var tracking: CGFloat = 0.2
    var color: Color? = nil
    @Environment(\.shareInk) private var ink

    var body: some View {
        Text(text.uppercased())
            .font(.custom("IBMPlexMono-Medium", size: ShareCanvas.d(size)))
            .tracking(ShareType.tracking(tracking, size))
            .foregroundColor(color ?? ink.f2)
            .lineLimit(1)
            .fixedSize()
    }
}

/// 큰 숫자 + 단위 (디자인 .hn/.hero/.u)
struct ShareHero: View {
    let value: String
    var unit: String? = nil
    let size: CGFloat
    var unitSize: CGFloat? = nil
    @Environment(\.shareInk) private var ink

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ShareCanvas.d(6)) {
            Text(value)
                .font(.custom("BarlowCondensed-Bold", size: ShareCanvas.d(size)))
                .tracking(ShareType.tracking(-0.023, size))
                .monospacedDigit()
                .foregroundColor(ink.fg)
            if let unit {
                Text(unit)
                    .font(ShareType.font(.light, unitSize ?? size * 0.29))
                    .foregroundColor(ink.f2)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// 지표 하나: 값 + 작은 단위 + 아래 라벨 (디자인 .st)
struct ShareStat: View {
    let value: String
    var suffix: String? = nil
    let label: String
    var valueSize: CGFloat = 17
    @Environment(\.shareInk) private var ink

    var body: some View {
        VStack(alignment: .leading, spacing: ShareCanvas.d(4)) {
            HStack(alignment: .firstTextBaseline, spacing: ShareCanvas.d(2)) {
                Text(value)
                    .font(ShareType.font(.bold, valueSize))
                    .tracking(ShareType.tracking(-0.03, valueSize))
                    .monospacedDigit()
                    .foregroundColor(ink.fg)
                if let suffix {
                    Text(suffix)
                        .font(ShareType.font(.light, 11))
                        .foregroundColor(ink.f2)
                }
            }
            ShareLabel(text: label, size: 8)
        }
        .fixedSize()
    }
}

struct ShareStatRow: View {
    let stats: [ShareStat]
    var gap: CGFloat = 22

    var body: some View {
        HStack(alignment: .top, spacing: ShareCanvas.d(gap)) {
            ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in stat }
        }
    }
}

/// 리포트 스타일 지표 (디자인 F: 값 19px 600, 라벨 11px 400 — 대문자 아님)
struct ShareReportStat: View {
    let value: String
    let label: String
    @Environment(\.shareInk) private var ink

    var body: some View {
        VStack(alignment: .leading, spacing: ShareCanvas.d(3)) {
            Text(value)
                .font(ShareType.font(.semiBold, 19))
                .tracking(ShareType.tracking(-0.01, 19))
                .monospacedDigit()
                .foregroundColor(ink.fg)
            Text(label)
                .font(ShareType.font(.regular, 11))
                .foregroundColor(ink.f2)
        }
        .fixedSize()
    }
}

// MARK: - Outline number (디자인 E · Editorial)

/// 글자 외곽선만 그리는 숫자. SwiftUI Text에는 stroke가 없어서 CoreText 글리프 경로를 쓴다.
struct ShareOutlineText: View {
    let text: String
    let size: CGFloat
    var lineWidth: CGFloat = 1.4
    @Environment(\.shareInk) private var ink

    var body: some View {
        let shape = OutlineGlyphShape(text: text,
                                      fontName: "BarlowCondensed-Bold",
                                      fontSize: ShareCanvas.d(size),
                                      kern: ShareType.tracking(-0.023, size))
        shape
            .stroke(ink.fg, lineWidth: ShareCanvas.d(lineWidth))
            .frame(width: shape.bounds.width, height: shape.bounds.height)
    }
}

struct OutlineGlyphShape: Shape {
    let text: String
    let fontName: String
    let fontSize: CGFloat
    let kern: CGFloat

    private var ctFont: CTFont {
        CTFontCreateWithName(fontName as CFString, fontSize, nil)
    }

    private var line: CTLine {
        let attr = NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): ctFont,
            .kern: kern
        ])
        return CTLineCreateWithAttributedString(attr)
    }

    /// 글자 상자 (폭 = 조판 폭, 높이 = ascent + descent)
    var bounds: CGSize {
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
        return CGSize(width: ceil(CGFloat(width)), height: ceil(ascent + descent))
    }

    func path(in rect: CGRect) -> Path {
        let glyphs = CGMutablePath()
        let runs = (CTLineGetGlyphRuns(line) as? [CTRun]) ?? []
        for run in runs {
            let attrs = CTRunGetAttributes(run) as NSDictionary
            let runFont: CTFont = attrs[kCTFontAttributeName as String].map { $0 as! CTFont } ?? ctFont
            let count = CTRunGetGlyphCount(run)
            for i in 0..<count {
                let range = CFRange(location: i, length: 1)
                var glyph = CGGlyph()
                var position = CGPoint.zero
                CTRunGetGlyphs(run, range, &glyph)
                CTRunGetPositions(run, range, &position)
                if let glyphPath = CTFontCreatePathForGlyph(runFont, glyph, nil) {
                    glyphs.addPath(glyphPath, transform: CGAffineTransform(translationX: position.x, y: position.y))
                }
            }
        }
        // CoreText는 기준선 원점·y 위쪽 → SwiftUI 좌표(위 원점·y 아래쪽)로 뒤집기
        let ascent = CTFontGetAscent(ctFont)
        var flip = CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -ascent)
        return Path(glyphs.copy(using: &flip) ?? glyphs)
    }
}

// MARK: - Goal bar (디자인 .gt/.gf/.gk)

/// 목표 막대: 원점(0)부터 현재까지 채움, 끝에 손잡이. 초과 달성은 끝까지만.
struct ShareGoalBar: View {
    let fraction: Double
    var height: CGFloat = 10
    var showsKnob: Bool = true
    @Environment(\.shareInk) private var ink

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let f = CGFloat(min(max(fraction, 0), 1))
            let h = ShareCanvas.d(height)
            let knob = ShareCanvas.d(14)
            ZStack(alignment: .leading) {
                Capsule().fill(ink.f4)
                Capsule().fill(ink.fg).frame(width: max(w * f, f > 0 ? h : 0))
                if showsKnob {
                    Circle().fill(ink.fg)
                        .frame(width: knob, height: knob)
                        .offset(x: min(max(w * f - knob / 2, -knob / 2), w - knob / 2))
                }
            }
            .frame(height: h)
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: ShareCanvas.d(max(height, showsKnob ? 14 : height)))
    }
}

/// 목표 막대 위 한 줄: 왼쪽 라벨(대문자) + 오른쪽 값
struct ShareGoalHeader: View {
    let label: String
    let value: String
    var detail: String? = nil
    @Environment(\.shareInk) private var ink

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            ShareLabel(text: label)
            Spacer(minLength: ShareCanvas.d(8))
            HStack(alignment: .firstTextBaseline, spacing: ShareCanvas.d(3)) {
                Text(value)
                    .font(ShareType.font(.bold, 11))
                    .foregroundColor(ink.fg)
                if let detail {
                    Text(detail)
                        .font(ShareType.font(.light, 11))
                        .foregroundColor(ink.f2)
                }
            }
            .monospacedDigit()
            .fixedSize()
        }
    }
}

// MARK: - Ring

/// 12시 방향부터 채우는 링 (월간 E, 개별 C, 분기 D)
struct ShareRing: View {
    let fraction: Double
    let diameter: CGFloat
    var lineWidth: CGFloat = 4
    var roundCap: Bool = true
    @Environment(\.shareInk) private var ink

    var body: some View {
        let d = ShareCanvas.d(diameter), lw = ShareCanvas.d(lineWidth)
        ZStack {
            Circle().stroke(ink.f4, lineWidth: lw)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(fraction, 0), 1)))
                .stroke(ink.fg, style: StrokeStyle(lineWidth: lw, lineCap: roundCap ? .round : .butt))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: d - lw, height: d - lw)
        .frame(width: d, height: d)
    }
}

// MARK: - Vertical bars (요일·일별·월별 막대)

struct ShareBarItem {
    let value: Double
    var isFuture: Bool = false
    /// 막대 위 값 표시 (빈 문자열이면 생략)
    var valueLabel: String = ""
}

/// 아래 정렬 세로 막대. 0인 칸은 짧은 빈 막대(stub), 아직 안 온 칸은 흐리게.
struct ShareBarColumns: View {
    let items: [ShareBarItem]
    let maxValue: Double
    let height: CGFloat
    let barWidth: CGFloat
    var stubHeight: CGFloat = 4
    var rounded: Bool = true
    var showsValueLabels: Bool = false
    @Environment(\.shareInk) private var ink

    var body: some View {
        let h = ShareCanvas.d(height)
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(spacing: ShareCanvas.d(6)) {
                    if showsValueLabels && !item.valueLabel.isEmpty {
                        Text(item.valueLabel)
                            .font(ShareType.font(.bold, 10))
                            .foregroundColor(ink.fg)
                            .fixedSize()
                    }
                    bar(item, fullHeight: h)
                }
                .frame(maxWidth: .infinity, alignment: .bottom)
                .opacity(item.isFuture ? 0.5 : 1)
            }
        }
        .frame(height: h + (showsValueLabels ? ShareCanvas.d(18) : 0), alignment: .bottom)
    }

    @ViewBuilder
    private func bar(_ item: ShareBarItem, fullHeight h: CGFloat) -> some View {
        let w = ShareCanvas.d(barWidth)
        let hasValue = item.value > 0 && maxValue > 0
        let barH = hasValue ? max(h * CGFloat(min(item.value / maxValue, 1)), ShareCanvas.d(2)) : ShareCanvas.d(stubHeight)
        let shape = RoundedRectangle(cornerRadius: rounded ? w / 2 : 0, style: .continuous)
        shape
            .fill(hasValue ? ink.fg : ink.f4)
            .frame(width: w, height: barH)
    }
}

/// 막대 아래 라벨 줄 (요일 M T W…, 일 1 5 10…). 칸 가운데에 맞춘다.
struct ShareAxisLabels: View {
    /// (칸 번호 0-based, 라벨)
    let labels: [(index: Int, text: String)]
    let slotCount: Int
    var size: CGFloat = 9
    var emphasized: Set<Int> = []
    var dimmed: Set<Int> = []
    @Environment(\.shareInk) private var ink

    var body: some View {
        GeometryReader { geo in
            let slot = geo.size.width / CGFloat(max(slotCount, 1))
            ForEach(Array(labels.enumerated()), id: \.offset) { _, l in
                Text(l.text)
                    .font(ShareType.font(.semiBold, size))
                    .foregroundColor(emphasized.contains(l.index) ? ink.fg : (dimmed.contains(l.index) ? ink.f3 : ink.f2))
                    .fixedSize()
                    .position(x: slot * (CGFloat(l.index) + 0.5), y: geo.size.height / 2)
            }
        }
        .frame(height: ShareCanvas.d(size + 3))
    }
}

// MARK: - Dot heatmap (연간 꾸준함)

/// 점 히트맵. 칸은 열 우선(위→아래, 왼→오른)으로 채운다 — 디자인 .hs (7행 × 53열).
struct ShareDotHeatmap: View {
    /// 0 = 빈 칸(자리만), 그 외 ShareBucket.level 0…3 + isFuture
    let cells: [(level: Int, isFuture: Bool, isPadding: Bool)]
    let rows: Int
    var rowHeight: CGFloat = 5
    /// 레벨별 점 지름 (디자인 px): 안 뜀, 1, 2, 3
    var dotSizes: [CGFloat] = [1.6, 2.6, 3.4, 4.2]
    @Environment(\.shareInk) private var ink

    var body: some View {
        let columns = Int((Double(cells.count) / Double(rows)).rounded(.up))
        GeometryReader { geo in
            let colW = geo.size.width / CGFloat(max(columns, 1))
            let rowH = ShareCanvas.d(rowHeight)
            Canvas { ctx, _ in
                for (i, cell) in cells.enumerated() where !cell.isPadding {
                    let col = i / rows, row = i % rows
                    let size = ShareCanvas.d(dotSizes[min(max(cell.level, 0), dotSizes.count - 1)])
                    let cx = colW * (CGFloat(col) + 0.5), cy = rowH * (CGFloat(row) + 0.5)
                    let rect = CGRect(x: cx - size / 2, y: cy - size / 2, width: size, height: size)
                    let color = cell.level > 0 ? ink.fg : ink.f4.opacity(cell.isFuture ? 0.5 : 1)
                    ctx.fill(Path(ellipseIn: rect), with: .color(color))
                }
            }
        }
        .frame(height: ShareCanvas.d(rowHeight) * CGFloat(rows))
    }
}

// MARK: - Report chart (디자인 F · Report)

/// 막대 차트 + 가로 눈금선 + 오른쪽 축 숫자 + 평균 점선.
struct ShareReportChart: View {
    let values: [Double]
    /// 축 눈금 값 (예: [0, 4, 8, 12]) — 마지막이 차트 최대값
    let ticks: [Double]
    let average: Double
    let averageLabel: String
    /// 0 눈금에 붙는 단위 ("0km")
    let unitSymbol: String
    let barWidth: CGFloat
    /// x축 라벨 (칸 번호 0-based, 라벨)
    let xLabels: [(index: Int, text: String)]
    var plotHeight: CGFloat = 118
    @Environment(\.shareInk) private var ink

    private let axisGutter: CGFloat = 28

    var body: some View {
        let h = ShareCanvas.d(plotHeight)
        let gutter = ShareCanvas.d(axisGutter)
        let maxTick = ticks.last ?? 1
        VStack(spacing: ShareCanvas.d(5)) {
            GeometryReader { geo in
                let plotW = geo.size.width - gutter
                let y: (Double) -> CGFloat = { v in h - h * CGFloat(min(v / maxTick, 1)) }
                ZStack(alignment: .topLeading) {
                    // 눈금선 + 축 숫자
                    ForEach(Array(ticks.enumerated()), id: \.offset) { _, t in
                        Rectangle().fill(ink.f4)
                            .frame(width: plotW, height: 1)
                            .position(x: plotW / 2, y: y(t))
                        Text(t == 0 ? "0\(unitSymbol)" : Self.tickText(t))
                            .font(ShareType.font(.medium, 9))
                            .foregroundColor(ink.f2)
                            .fixedSize()
                            .position(x: plotW + ShareCanvas.d(4) + ShareCanvas.d(10), y: y(t))
                    }
                    // 막대
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(Array(values.enumerated()), id: \.offset) { _, v in
                            Rectangle().fill(ink.fg)
                                .frame(width: ShareCanvas.d(barWidth), height: h * CGFloat(min(max(v, 0) / maxTick, 1)))
                                .frame(maxWidth: .infinity, alignment: .bottom)
                        }
                    }
                    .frame(width: plotW, height: h, alignment: .bottom)
                    // 평균 점선 + 값
                    if average > 0 {
                        Path { p in
                            p.move(to: CGPoint(x: 0, y: y(average)))
                            p.addLine(to: CGPoint(x: plotW, y: y(average)))
                        }
                        .stroke(ink.f3, style: StrokeStyle(lineWidth: 1, dash: [ShareCanvas.d(3), ShareCanvas.d(3)]))
                        Text(averageLabel)
                            .font(ShareType.font(.medium, 9))
                            .foregroundColor(ink.f2)
                            .fixedSize()
                            .position(x: plotW - ShareCanvas.d(14), y: y(average) - ShareCanvas.d(9))
                    }
                }
            }
            .frame(height: h)

            ShareAxisLabels(labels: xLabels, slotCount: values.count)
                .padding(.trailing, gutter)
        }
    }

    static func tickText(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v)
    }

    /// 최대값에 맞는 보기 좋은 눈금 3칸 (0 포함 4개). 예: 10.2 → [0, 4, 8, 12]
    static func niceTicks(maxValue: Double, steps: Int = 3) -> [Double] {
        guard maxValue > 0 else { return [0, 1, 2, 3] }
        let raw = maxValue / Double(steps)
        let magnitude = pow(10, floor(log10(raw)))
        let candidates = [1, 2, 2.5, 3, 4, 5, 10].map { $0 * magnitude }
        let step = candidates.first { $0 >= raw } ?? raw
        return (0...steps).map { Double($0) * step }
    }
}

// MARK: - Checkerboard (미리보기 전용 — 저장 이미지에는 들어가지 않음)

struct ShareCheckerboard: View {
    let ink: ShareInk
    var cell: CGFloat = 9

    var body: some View {
        // 흰 글자 → 어두운 체크무늬, 검은 글자 → 밝은 체크무늬 (Quiet Performance 목업 값)
        let a = ink == .white ? Color(red: 0x20 / 255, green: 0x26 / 255, blue: 0x2B / 255) : Color(red: 0xF9 / 255, green: 0xFA / 255, blue: 0xF8 / 255)
        let b = ink == .white ? Color(red: 0x2C / 255, green: 0x33 / 255, blue: 0x39 / 255) : Color(red: 0xE0 / 255, green: 0xE3 / 255, blue: 0xE5 / 255)
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(a))
            let cols = Int(ceil(size.width / cell)), rows = Int(ceil(size.height / cell))
            for r in 0..<rows {
                for c in 0..<cols where (r + c) % 2 == 1 {
                    ctx.fill(Path(CGRect(x: CGFloat(c) * cell, y: CGFloat(r) * cell, width: cell, height: cell)), with: .color(b))
                }
            }
        }
    }
}

// MARK: - Export

@MainActor
enum ShareExporter {
    /// 레이아웃을 1080×1920 투명 PNG로 렌더링한다.
    static func pngData<V: View>(_ view: V, ink: ShareInk) -> Data? {
        image(view, ink: ink)?.pngData()
    }

    static func image<V: View>(_ view: V, ink: ShareInk) -> UIImage? {
        let content = view
            .environment(\.shareInk, ink)
            .environment(\.dynamicTypeSize, .large)
            .frame(width: ShareCanvas.size.width, height: ShareCanvas.size.height)
        let renderer = ImageRenderer(content: content)
        renderer.scale = ShareCanvas.exportScale
        renderer.isOpaque = false
        return renderer.uiImage
    }
}
