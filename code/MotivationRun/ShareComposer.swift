//
//  ShareComposer.swift
//  MotivationRun
//
//  공유 흐름: 레이아웃 선택 → 사진첩에서 배경 사진 고르기 → 사진 위치·확대 조정 → ✓ →
//  레이아웃 크기·위치 조정(사진 고정) → 사진 위에 레이아웃을 올린 9:16 이미지(1080×1920)를 공유하거나 사진 앱에 저장.
//
//  사진은 PhotosPicker(시스템 선택기)로 고르므로 사진 보관함 읽기 권한이 필요 없다.
//  저장은 "추가만" 권한 (NSPhotoLibraryAddUsageDescription).
//

import SwiftUI
import PhotosUI

// MARK: - Photo transform

/// 배경 사진의 확대·위치. offset은 프레임 폭 대비 비율이라 미리보기 크기와 내보내기(360pt)에서 똑같이 보인다.
struct SharePhotoTransform: Equatable {
    /// 1 = 프레임을 빈틈없이 채우는 크기
    var scale: CGFloat = 1
    var offset: CGSize = .zero

    static let maxScale: CGFloat = 5

    /// 사진이 프레임 밖으로 밀려 빈 곳이 생기지 않게 위치를 제한한다.
    func clamped(imageSize: CGSize, frameAspect: CGFloat = ShareCanvas.size.height / ShareCanvas.size.width) -> SharePhotoTransform {
        guard imageSize.width > 0, imageSize.height > 0 else { return self }
        let s = min(max(scale, 1), Self.maxScale)
        // 프레임 폭 = 1 기준 사진 크기 (꽉 채움 × 확대)
        let fill = max(1 / imageSize.width, frameAspect / imageSize.height)
        let w = imageSize.width * fill * s
        let h = imageSize.height * fill * s
        let maxX = max((w - 1) / 2, 0)
        let maxY = max((h - frameAspect) / 2, 0)
        return SharePhotoTransform(scale: s,
                                   offset: CGSize(width: min(max(offset.width, -maxX), maxX),
                                                  height: min(max(offset.height, -maxY), maxY)))
    }
}

/// 사진 위에 올린 레이아웃의 크기·위치. offset은 캔버스 폭 대비 비율.
struct ShareLayoutTransform: Equatable {
    var scale: CGFloat = 1
    var offset: CGSize = .zero

    static let minScale: CGFloat = 0.4
    static let maxScale: CGFloat = 1.6

    /// 크기를 제한하고, 레이아웃 중심이 캔버스 밖으로 나가지 않게 한다.
    func clamped(frameAspect: CGFloat = ShareCanvas.size.height / ShareCanvas.size.width) -> ShareLayoutTransform {
        let s = min(max(scale, Self.minScale), Self.maxScale)
        return ShareLayoutTransform(scale: s,
                                    offset: CGSize(width: min(max(offset.width, -0.5), 0.5),
                                                   height: min(max(offset.height, -frameAspect / 2), frameAspect / 2)))
    }
}

/// 공유 캔버스(360×640) 크기의 레이아웃을 width 폭의 프레임에 맞춰 크기·위치를 적용해 그린다.
struct ShareLayoutOverlay: View {
    let layout: ShareLayoutID
    let data: ShareLayoutData
    let context: ShareLayoutContext
    let ink: ShareInk
    let transform: ShareLayoutTransform
    let width: CGFloat

    var body: some View {
        let k = width / ShareCanvas.size.width
        ShareLayoutView(layout: layout, data: data, context: context)
            .environment(\.shareInk, ink)
            .environment(\.dynamicTypeSize, .large)
            .frame(width: ShareCanvas.size.width, height: ShareCanvas.size.height)
            .scaleEffect(k * transform.scale)
            .offset(x: transform.offset.width * width, y: transform.offset.height * width)
            .frame(width: width, height: width * ShareCanvas.size.height / ShareCanvas.size.width)
    }
}

/// 프레임을 채우도록 사진을 그린다 (확대·위치 적용, 밖은 잘림).
struct SharePhotoBackground: View {
    let image: UIImage
    let transform: SharePhotoTransform
    let frame: CGSize

    var body: some View {
        let fill = max(frame.width / max(image.size.width, 1), frame.height / max(image.size.height, 1))
        Image(uiImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: image.size.width * fill * transform.scale,
                   height: image.size.height * fill * transform.scale)
            .offset(x: transform.offset.width * frame.width, y: transform.offset.height * frame.width)
            .frame(width: frame.width, height: frame.height)
            .clipped()
    }
}

/// 사진 + 레이아웃 (공유 캔버스 360×640pt)
struct ShareComposite: View {
    let image: UIImage
    let transform: SharePhotoTransform
    let layout: ShareLayoutID
    let data: ShareLayoutData
    let context: ShareLayoutContext
    let ink: ShareInk
    var layoutTransform = ShareLayoutTransform()

    var body: some View {
        ZStack {
            Color.black
            SharePhotoBackground(image: image, transform: transform, frame: ShareCanvas.size)
            ShareLayoutOverlay(layout: layout, data: data, context: context, ink: ink,
                               transform: layoutTransform, width: ShareCanvas.size.width)
        }
        .frame(width: ShareCanvas.size.width, height: ShareCanvas.size.height)
        .clipped()
    }

    /// 1080×1920 JPEG
    @MainActor
    func jpegData(quality: CGFloat = 0.92) -> Data? {
        renderedImage()?.jpegData(compressionQuality: quality)
    }

    @MainActor
    func renderedImage() -> UIImage? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = ShareCanvas.exportScale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

enum SharePhotoLoader {
    /// 고른 사진을 편집하기 좋은 크기로 줄인다 (긴 변 2400px — 1080×1920 출력에 충분).
    static func image(from data: Data, maxSide: CGFloat = 2400) -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide else { return image }
        let k = maxSide / longest
        return image.preparingThumbnail(of: CGSize(width: (image.size.width * k).rounded(),
                                                   height: (image.size.height * k).rounded())) ?? image
    }
}

// MARK: - Composer screen

struct ShareComposeItem: Identifiable {
    let id = UUID()
    let layout: ShareLayoutID
    let image: UIImage
}

struct ShareComposerView: View {
    let layout: ShareLayoutID
    let title: String
    let data: ShareLayoutData
    let context: ShareLayoutContext
    let language: AppLanguage
    @Binding var ink: ShareInk
    let onSave: (Data) async -> ShareSaveResult

    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage
    @State private var transform = SharePhotoTransform()
    @State private var gestureStart = SharePhotoTransform()
    @State private var layoutTransform = ShareLayoutTransform()
    @State private var layoutStart = ShareLayoutTransform()
    @State private var placed = false
    @State private var rendered: UIImage?
    @State private var pickerItem: PhotosPickerItem?
    @State private var isSaving = false
    @State private var toast: ShareToastMessage?

    init(item: ShareComposeItem, title: String, data: ShareLayoutData, context: ShareLayoutContext,
         language: AppLanguage, ink: Binding<ShareInk>, onSave: @escaping (Data) async -> ShareSaveResult) {
        self.layout = item.layout
        self.title = title
        self.data = data
        self.context = context
        self.language = language
        self._ink = ink
        self.onSave = onSave
        self._image = State(initialValue: item.image)
    }

    private func t(_ key: LK) -> String { L(key, language) }

    private var insets: UIEdgeInsets {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })?
            .keyWindow?.safeAreaInsets ?? UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
            VStack(spacing: 16) {
                topBar
                GeometryReader { geo in
                    let w = min(geo.size.width, geo.size.height * 9 / 16)
                    canvas(width: w)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
                bottomBar
            }
            .padding(.horizontal, 20)
            .padding(.top, insets.top + 8)
            .padding(.bottom, insets.bottom + 12)

            if let toast {
                toastView(toast)
                    .padding(.bottom, insets.bottom + 120)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        // 사진 선택 직후 띄운 fullScreenCover는 safe area가 0으로 오는 경우가 있어
        // 창의 실제 inset으로 직접 여백을 준다.
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .onChange(of: pickerItem) { loadPickedPhoto() }
        .onChange(of: ink) { if placed { renderForSharing() } }
    }

    // MARK: Top

    private var topBar: some View {
        HStack {
            circleButton(systemName: "xmark", label: t(.shareCloseEditor)) { dismiss() }
            Spacer(minLength: 8)
            Text(title)
                .font(AppFont.face(.semiBold, size: 15))
                .foregroundColor(.white)
                .lineLimit(1)
            Spacer(minLength: 8)
            if placed {
                circleButton(systemName: "arrow.uturn.backward", label: t(.shareBackToAdjust)) {
                    withAnimation(.easeInOut(duration: 0.2)) { placed = false }
                }
            } else {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    circleLabel(systemName: "photo.on.rectangle")
                }
                .accessibilityLabel(t(.shareChangePhoto))
            }
        }
    }

    private func circleButton(systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { circleLabel(systemName: systemName) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }

    private func circleLabel(systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: 38, height: 38)
            .background(Circle().fill(Color.white.opacity(0.14)))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    // MARK: Canvas

    private func canvas(width: CGFloat) -> some View {
        let size = CGSize(width: width, height: width * 16 / 9)
        return ZStack {
            Color(white: 0.08)
            SharePhotoBackground(image: image, transform: transform, frame: size)
            if placed {
                ShareLayoutOverlay(layout: layout, data: data, context: context, ink: ink,
                                   transform: layoutTransform, width: width)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .gesture(adjustGesture(frameWidth: width))
        .onTapGesture(count: 2) {
            if placed {
                withAnimation(.easeOut(duration: 0.2)) { layoutTransform = ShareLayoutTransform() }
                layoutStart = layoutTransform
                renderForSharing()
            } else {
                withAnimation(.easeOut(duration: 0.2)) { transform = SharePhotoTransform() }
                gestureStart = transform
            }
        }
        .accessibilityElement()
        .accessibilityLabel(title)
    }

    /// 조정 단계에서는 사진을, ✓ 이후에는 레이아웃을 움직인다 (사진은 고정).
    private func adjustGesture(frameWidth: CGFloat) -> some Gesture {
        let drag = DragGesture(minimumDistance: 0)
            .onChanged { value in
                let dx = value.translation.width / frameWidth, dy = value.translation.height / frameWidth
                if placed {
                    var next = layoutTransform
                    next.offset = CGSize(width: layoutStart.offset.width + dx, height: layoutStart.offset.height + dy)
                    layoutTransform = next.clamped()
                } else {
                    var next = transform
                    next.offset = CGSize(width: gestureStart.offset.width + dx, height: gestureStart.offset.height + dy)
                    transform = next.clamped(imageSize: image.size)
                }
            }
            .onEnded { _ in gestureEnded() }
        let pinch = MagnifyGesture()
            .onChanged { value in
                if placed {
                    var next = layoutTransform
                    next.scale = layoutStart.scale * value.magnification
                    layoutTransform = next.clamped()
                } else {
                    var next = transform
                    next.scale = gestureStart.scale * value.magnification
                    transform = next.clamped(imageSize: image.size)
                }
            }
            .onEnded { _ in gestureEnded() }
        return SimultaneousGesture(drag, pinch)
    }

    private func gestureEnded() {
        if placed {
            guard layoutStart != layoutTransform else { return }
            layoutStart = layoutTransform
            renderForSharing()
        } else {
            gestureStart = transform
        }
    }

    // MARK: Bottom

    @ViewBuilder private var bottomBar: some View {
        if placed {
            VStack(spacing: 14) {
                Text(t(.shareLayoutHint))
                    .font(AppFont.face(.regular, size: 13))
                    .foregroundColor(.white.opacity(0.7))
                inkPicker
                HStack(spacing: 10) {
                    Button(action: save) {
                        HStack(spacing: 8) {
                            if isSaving {
                                ProgressView().tint(.white).frame(width: 16, height: 16)
                            } else {
                                Image(systemName: "arrow.down.to.line").font(.system(size: 15, weight: .semibold))
                            }
                            Text(t(.shareSavePhoto)).font(AppFont.face(.medium, size: 15))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)
                    .disabled(isSaving)

                    if let rendered {
                        ShareLink(item: Image(uiImage: rendered),
                                  preview: SharePreview(title, image: Image(uiImage: rendered))) {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold))
                                Text(t(.shareAction)).font(AppFont.face(.semiBold, size: 15))
                            }
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                        }
                    } else {
                        ProgressView().tint(.white).frame(maxWidth: .infinity, minHeight: 50)
                    }
                }
            }
        } else {
            VStack(spacing: 14) {
                Text(t(.shareAdjustHint))
                    .font(AppFont.face(.regular, size: 13))
                    .foregroundColor(.white.opacity(0.7))
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.2)) { placed = true }
                    gestureStart = transform
                    layoutStart = layoutTransform
                    renderForSharing()
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.black)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(Color.white))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t(.shareApplyLayout))
            }
        }
    }

    private var inkPicker: some View {
        HStack(spacing: 8) {
            ForEach([ShareInk.black, .white], id: \.self) { option in
                let on = option == ink
                Button { ink = option } label: {
                    Text(option == .white ? t(.shareInkWhite) : t(.shareInkBlack))
                        .font(AppFont.face(on ? .semiBold : .regular, size: 13))
                        .foregroundColor(on ? .black : .white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    // MARK: Actions

    private var composite: ShareComposite {
        ShareComposite(image: image, transform: transform, layout: layout, data: data, context: context, ink: ink,
                       layoutTransform: layoutTransform)
    }

    private func renderForSharing() {
        rendered = nil
        let current = composite
        Task { @MainActor in rendered = current.renderedImage() }
    }

    private func save() {
        guard !isSaving else { return }
        isSaving = true
        toast = nil
        let current = composite
        Task { @MainActor in
            let result: ShareSaveResult
            if let jpeg = current.jpegData() { result = await onSave(jpeg) } else { result = .failed }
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

    private func loadPickedPhoto() {
        guard let item = pickerItem else { return }
        Task { @MainActor in
            if let data = try? await item.loadTransferable(type: Data.self),
               let picked = SharePhotoLoader.image(from: data) {
                image = picked
                transform = SharePhotoTransform()
                gestureStart = transform
            } else {
                showToast(t(.sharePhotoLoadFailed), icon: "exclamationmark.triangle")
            }
            pickerItem = nil
        }
    }

    private func showToast(_ text: String, icon: String) {
        let message = ShareToastMessage(text: text, icon: icon)
        withAnimation(.easeOut(duration: 0.2)) { toast = message }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if toast?.id == message.id { withAnimation(.easeIn(duration: 0.2)) { toast = nil } }
        }
    }

    private func toastView(_ message: ShareToastMessage) -> some View {
        HStack(spacing: 8) {
            Image(systemName: message.icon).font(.system(size: 14, weight: .bold))
            Text(message.text).font(AppFont.face(.semiBold, size: 13))
        }
        .foregroundColor(.black)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Capsule().fill(Color.white))
        .shadow(color: .black.opacity(0.3), radius: 9, y: 6)
        .accessibilityLabel(message.text)
    }
}
