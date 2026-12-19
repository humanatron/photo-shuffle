import Foundation
import Photos
import UIKit

/// Small JPEGs (600 px on the long side) saved in the App Group.
/// Widgets have very little memory (about 30 MB) and a cap on image size, so the widget
/// only ever loads these, never full photos. The widget never downloads; the app fetches
/// small copies of iCloud photos ahead of time.
enum ThumbnailCache {
    static let maxPixel: CGFloat = 600

    static var directory: URL {
        let dir = AppGroup.containerURL.appendingPathComponent("Thumbnails", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func fileURL(for id: String) -> URL {
        let safe = id.replacingOccurrences(of: "/", with: "_")
        return directory.appendingPathComponent(safe).appendingPathExtension("jpg")
    }

    static func cachedImage(for id: String) -> UIImage? {
        UIImage(contentsOfFile: fileURL(for: id).path)
    }

    /// The small image for a photo, made and saved if needed.
    /// - allowNetwork: the app passes true so photos stored in iCloud ("Optimize iPhone Storage")
    ///   get a 600 px copy downloaded ahead of time. The widget passes false and, if there's no
    ///   good local copy yet, falls back to the phone's own small preview (shown, not saved,
    ///   so the app can still save a sharper one later).
    /// Returns nil only if the photo is gone or has no image at all on this phone.
    static func image(for id: String, allowNetwork: Bool = false) -> UIImage? {
        if let cached = cachedImage(for: id) { return cached }
        guard let asset = PhotoLibrary.asset(id) else { return nil }
        if let image = render(asset, mode: .highQualityFormat, allowNetwork: allowNetwork) {
            if let data = image.jpegData(compressionQuality: 0.8) {
                try? data.write(to: fileURL(for: id), options: .atomic)
            }
            return image
        }
        if !allowNetwork {
            return render(asset, mode: .fastFormat, allowNetwork: false)
        }
        return nil
    }

    /// Makes thumbnails ahead of time, downloading small copies from iCloud when needed.
    /// Called by the app, off the main thread.
    static func prewarm(_ ids: some Sequence<String>) {
        for id in ids {
            autoreleasepool { _ = image(for: id, allowNetwork: true) }
        }
    }

    static func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    private static func render(_ asset: PHAsset, mode: PHImageRequestOptionsDeliveryMode, allowNetwork: Bool) -> UIImage? {
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = mode
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = allowNetwork
        options.version = .current

        let longSide = CGFloat(max(asset.pixelWidth, asset.pixelHeight, 1))
        let scale = min(1, maxPixel / longSide)
        let target = CGSize(width: max(1, CGFloat(asset.pixelWidth) * scale),
                            height: max(1, CGFloat(asset.pixelHeight) * scale))

        var result: UIImage?
        PHImageManager.default().requestImage(for: asset, targetSize: target, contentMode: .aspectFit, options: options) { image, _ in
            result = image
        }
        guard let image = result else { return nil }
        return downscaled(image)
    }

    /// PhotoKit can hand back something bigger than asked; make sure it fits.
    private static func downscaled(_ image: UIImage) -> UIImage {
        let pixelW = image.size.width * image.scale
        let pixelH = image.size.height * image.scale
        let longSide = max(pixelW, pixelH)
        guard longSide > maxPixel else { return image }
        let factor = maxPixel / longSide
        let size = CGSize(width: (pixelW * factor).rounded(), height: (pixelH * factor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
