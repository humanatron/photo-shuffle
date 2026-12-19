import Photos
import SwiftUI
import UIKit

/// Full-screen pictures: shows the widget's saved thumbnail at once, a quick preview next,
/// then the sharp version, and downloads upcoming photos ahead of time.
enum PhotoImages {
    static let manager = PHCachingImageManager()

    static var size: CGSize {
        let screen = UIScreen.main.bounds.size
        let scale = UIScreen.main.scale
        return CGSize(width: screen.width * scale * 1.5, height: screen.height * scale * 1.5)
    }

    static var options: PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        return options
    }

    static func prefetch(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        let result = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        var assets: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in assets.append(asset) }
        manager.startCachingImages(for: assets, targetSize: size, contentMode: .aspectFit, options: options)
    }

    /// The current widget photo and the next ones in the shuffle.
    static func prefetchShuffle(count: Int = 12) {
        let state = ShuffleStore.load()
        prefetch(Array(state.ids.dropFirst(state.pointer).prefix(count)))
    }
}

/// One page of the full-screen viewer: the photo with pinch and double-tap zoom.
struct PhotoPage: View {
    let assetID: String
    @State private var image: UIImage?
    @State private var isSharp = false

    var body: some View {
        ZStack {
            Color.black
            if let image {
                ZoomableImage(image: image)
            } else {
                ProgressView().tint(.white)
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        if image == nil { image = ThumbnailCache.cachedImage(for: assetID) }
        guard !isSharp, let asset = PhotoLibrary.asset(assetID) else { return }
        PhotoImages.manager.requestImage(for: asset, targetSize: PhotoImages.size, contentMode: .aspectFit,
                                         options: PhotoImages.options) { picture, info in
            guard let picture else { return }
            let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
            DispatchQueue.main.async {
                if degraded {
                    // Use the quick preview only if it beats what's already showing.
                    if let current = image, current.size.width * current.scale >= picture.size.width * picture.scale { return }
                } else {
                    isSharp = true
                }
                image = picture
            }
        }
    }
}

/// A photo you can pinch to zoom, pan when zoomed, and double-tap to zoom in or out.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ZoomScrollView {
        let scrollView = ZoomScrollView()
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 6
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.bouncesZoom = true
        scrollView.backgroundColor = .clear
        scrollView.contentInsetAdjustmentBehavior = .never

        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        scrollView.addSubview(imageView)
        scrollView.imageView = imageView
        context.coordinator.imageView = imageView

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
        return scrollView
    }

    func updateUIView(_ scrollView: ZoomScrollView, context: Context) {
        if scrollView.imageView?.image !== image {
            scrollView.imageView?.image = image
            scrollView.setZoomScale(1, animated: false)
            scrollView.setNeedsLayout()
        }
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var imageView: UIImageView?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

        @objc func doubleTapped(_ gesture: UITapGestureRecognizer) {
            guard let scrollView = gesture.view as? UIScrollView, let imageView else { return }
            if scrollView.zoomScale > 1.01 {
                scrollView.setZoomScale(1, animated: true)
            } else {
                let point = gesture.location(in: imageView)
                let size = CGSize(width: scrollView.bounds.width / 3, height: scrollView.bounds.height / 3)
                scrollView.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                           width: size.width, height: size.height), animated: true)
            }
        }
    }
}

/// Keeps the photo filling the screen while not zoomed.
final class ZoomScrollView: UIScrollView {
    weak var imageView: UIImageView?

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let imageView else { return }
        if zoomScale <= 1.001 {
            imageView.frame = bounds
            contentSize = bounds.size
        }
    }
}
