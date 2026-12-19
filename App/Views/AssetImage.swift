import Photos
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Loads photos for the app's screens. Unlike the widget, the app may download from iCloud.
enum AssetImageLoader {
    static func image(for id: String, targetSize: CGSize, allowNetwork: Bool = true) async -> UIImage? {
        guard let asset = PhotoLibrary.asset(id) else { return nil }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = allowNetwork
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFill, options: options) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }

    /// The original photo saved to a temporary file, for sharing at full quality.
    static func shareableFile(for id: String) async -> URL? {
        guard let asset = PhotoLibrary.asset(id) else { return nil }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.version = .current
        options.deliveryMode = .highQualityFormat
        let result: (Data?, String?) = await withCheckedContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, uti, _, _ in
                continuation.resume(returning: (data, uti))
            }
        }
        guard let data = result.0 else { return nil }
        let ext = result.1.flatMap { UTType($0)?.preferredFilenameExtension } ?? "jpg"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Photo").appendingPathExtension(ext)
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

struct AssetThumbnail: View {
    let assetID: String
    @State private var image: UIImage?

    var body: some View {
        Color.gray.opacity(0.15)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .clipped()
            .task(id: assetID) {
                image = await AssetImageLoader.image(for: assetID, targetSize: CGSize(width: 300, height: 300))
            }
    }
}

/// The iOS share sheet.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items,
                                                  applicationActivities: assetID.map { [AddToAlbumActivity(assetID: $0)] })
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Shows the iOS share sheet straight from UIKit, on top of whatever is on screen.
/// More reliable than a SwiftUI sheet when the app was just opened from the widget.
@MainActor
enum SharePresenter {
    static func present(_ items: [Any], assetID: String? = nil) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let window = scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first
        guard let root = window?.rootViewController else { return }
        var top = root
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        let controller = UIActivityViewController(activityItems: items,
                                                  applicationActivities: assetID.map { [AddToAlbumActivity(assetID: $0)] })
        controller.popoverPresentationController?.sourceView = top.view
        controller.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 1, height: 1)
        top.present(controller, animated: true)
    }
}
