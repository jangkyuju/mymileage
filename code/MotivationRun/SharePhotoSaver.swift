//
//  SharePhotoSaver.swift
//  MotivationRun
//
//  공유 이미지(1080×1920 투명 PNG)를 사진 앱에 저장한다.
//
//  UIImageWriteToSavedPhotosAlbum은 이미지를 다시 인코딩하면서 투명 배경이 사라질 수 있어
//  PNG 데이터를 그대로 사진 보관함에 넣는다 (PHAssetCreationRequest).
//  권한은 "추가만"(.addOnly) — 사진을 읽지 않는다. 문구: Info.plist NSPhotoLibraryAddUsageDescription.
//

import Photos
import UniformTypeIdentifiers

enum SharePhotoSaver {
    /// ShareView.onSave에 그대로 넘기는 저장 함수
    static func save(png: Data) async -> ShareSaveResult {
        await save(data: png, type: .png)
    }

    /// 사진 배경 위에 레이아웃을 올린 공유 이미지 (JPEG)
    static func save(jpeg: Data) async -> ShareSaveResult {
        await save(data: jpeg, type: .jpeg)
    }

    private static func save(data: Data, type: UTType) async -> ShareSaveResult {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return .denied }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let options = PHAssetResourceCreationOptions()
                options.uniformTypeIdentifier = type.identifier
                options.originalFilename = fileName(ext: type.preferredFilenameExtension ?? "png")
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: options)
            }
            return .saved
        } catch {
            print("❌ [Share] 사진 저장 실패: \(error.localizedDescription)")
            return .failed
        }
    }

    /// MyMileage-20261009-0712.png
    static func fileName(date: Date = Date(), ext: String = "png") -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmm"
        return "MyMileage-\(f.string(from: date)).\(ext)"
    }
}
