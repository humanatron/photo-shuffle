import Photos
import CoreLocation
import UIKit

/// Everything Photo Shuffle can read about one photo, plus a search phrase for Apple's Photos app.
struct PhotoInfo {
    var date: Date?
    var place: String?          // e.g. "Calgary, Alberta"
    var searchPlace: String?    // the most specific place name, e.g. "Calgary"
    var dateSearch: String? { date?.formatted(.dateTime.month(.wide).day().year()) }
    var filename: String?
    var size: String?
    var kind: [String] = []
    var albums: [String] = []
    var hasLocation = false

    /// What to type into Photos search: the file name without its extension (e.g. "IMG_4821"),
    /// or the date and place when there's no file name.
    var searchText: String {
        if let filename, !filename.isEmpty {
            return (filename as NSString).deletingPathExtension
        }
        var parts: [String] = []
        if let date {
            parts.append(date.formatted(.dateTime.month(.wide).day().year()))
        }
        if let searchPlace { parts.append(searchPlace) }
        return parts.joined(separator: " ")
    }

    static func load(for asset: PHAsset) async -> PhotoInfo {
        var info = PhotoInfo()
        info.date = asset.creationDate
        info.size = "\(asset.pixelWidth) × \(asset.pixelHeight)"
        info.filename = PHAssetResource.assetResources(for: asset).first?.originalFilename

        if asset.mediaSubtypes.contains(.photoScreenshot) { info.kind.append("Screenshot") }
        if asset.mediaSubtypes.contains(.photoLive) { info.kind.append("Live Photo") }
        if asset.mediaSubtypes.contains(.photoDepthEffect) { info.kind.append("Portrait") }
        if asset.mediaSubtypes.contains(.photoPanorama) { info.kind.append("Panorama") }
        if asset.mediaSubtypes.contains(.photoHDR) { info.kind.append("HDR") }

        let collections = PHAssetCollection.fetchAssetCollectionsContaining(asset, with: .album, options: nil)
        collections.enumerateObjects { collection, _, _ in
            if let title = collection.localizedTitle { info.albums.append(title) }
        }

        if let location = asset.location {
            info.hasLocation = true
            if let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first {
                let specific = placemark.locality ?? placemark.subAdministrativeArea ?? placemark.administrativeArea ?? placemark.country
                info.searchPlace = specific
                info.place = [placemark.name == placemark.locality ? nil : placemark.name,
                              placemark.locality,
                              placemark.administrativeArea,
                              placemark.country]
                    .compactMap { $0 }
                    .reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                    .joined(separator: ", ")
            }
        }
        return info
    }

    /// Copies the search phrase and opens Apple's Photos app.
    @MainActor
    func copySearchAndOpenPhotos() {
        UIPasteboard.general.string = searchText
        if let url = URL(string: "photos-redirect://") {
            UIApplication.shared.open(url)
        }
    }
}
