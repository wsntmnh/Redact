// Intake.swift — photo/clipboard intake, save/share (spec §10).
import Foundation
import UIKit
import Photos

enum Intake {
    /// Latest screenshot: fetch up to 3 screenshot assets, return the first that decodes.
    static func latestScreenshot() async -> UIImage? {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 3
        let assets = PHAsset.fetchAssets(with: .image, options: options)
        var result: UIImage? = nil
        for i in 0..<assets.count {
            let asset = assets.object(at: i)
            guard asset.mediaSubtypes.contains(.photoScreenshot) else { continue }
            let image = await requestImage(for: asset)
            if let image = image { result = image; break }
        }
        return result
    }

    static func requestImage(for asset: PHAsset) async -> UIImage? {
        await withCheckedContinuation { cont in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.isNetworkAccessAllowed = true
            options.isSynchronous = false
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                guard let data = data, let image = UIImage(data: data) else {
                    cont.resume(returning: nil)
                    return
                }
                cont.resume(returning: image)
            }
        }
    }

    /// Clipboard image, if any.
    static func fromClipboard() -> UIImage? {
        guard UIPasteboard.general.hasImages else { return nil }
        return UIPasteboard.general.image
    }

    /// Copy to clipboard: re-encode to PNG first (strips metadata).
    static func copyToClipboard(_ image: UIImage) -> Bool {
        guard let data = image.pngData(), let clean = UIImage(data: data) else { return false }
        UIPasteboard.general.image = clean
        return true
    }

    /// Save PNG to Photos.
    static func saveToPhotos(_ image: UIImage) async -> Bool {
        guard let data = image.pngData() else { return false }
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .notDetermined {
            _ = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: .photo, data: data, options: nil)
            }
            return true
        } catch {
            return false
        }
    }

    /// Request Photos read/write access once at launch.
    static func requestPhotoAccess() async {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined {
            _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
    }
}
