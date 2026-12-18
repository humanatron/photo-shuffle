import Foundation
import Photos
import UIKit

/// Small JPEGs (600 px on the long side) saved in the App Group.
/// Widgets have very little memory (about 30 MB) and a cap on image size, so the widget
/// only ever loads these, never full photos. Nothing is downloaded from iCloud.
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
    /// Returns nil if the photo is gone or only exists in iCloud.
    static func image(for id: String) -> UIImage? {
        if let cached = cachedImage(for: id) { return cached }
        guard let asset = PhotoLibrary.asset(id), let image = render(asset) else { return nil }
        if let data = image.jpegData(compressionQuality: 0.8) {
            try? data.write(to: fileURL(for: id), options: .atomic)
        }
        return image
    }

    /// Makes thumbnails ahead of time (called by the app, off the main thread).
    static func prewarm(_ ids: some Sequence<String>) {
        for id in ids {
            autoreleasepool { _ = image(for: id) }
        }
    }

    static func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    private static func render(_ asset: PHAsset) -> UIImage? {
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = false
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
