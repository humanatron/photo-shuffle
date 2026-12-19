import UIKit
import Photos

/// Apple doesn't let apps open one specific photo in Photos. The workaround: put just that photo
/// into an album called "Opened from Shuffle", then open Photos. Open that album, tap the photo,
/// and use "…" > "Show in All Photos" to jump to where it sits in your library.
enum PhotoFinder {
    static let albumTitle = PhotoLibrary.finderTitle

    @MainActor
    static func open(_ assetID: String) async {
        do {
            let album = try await PhotoLibrary.findOrCreateAlbum(title: albumTitle, key: SharedKeys.finderAlbumID)
            let others = PhotoLibrary.assetIDs(in: album).filter { $0 != assetID }
            if !others.isEmpty { try await PhotoLibrary.remove(others, from: album) }
            if !PhotoLibrary.contains(assetID, album: album) {
                try await PhotoLibrary.add(assetID, to: album)
            }
        } catch {
            // Still open Photos; the date is on the clipboard as a fallback.
        }
        if let date = PhotoLibrary.asset(assetID)?.creationDate {
            UIPasteboard.general.string = date.formatted(.dateTime.month(.wide).year())
        }
        if let url = URL(string: "photos-redirect://") {
            await UIApplication.shared.open(url)
        }
    }
}
