import Foundation
import Photos

enum PhotoLibraryError: LocalizedError {
    case noAccess, photoMissing, albumMissing, noAlbumChosen

    var errorDescription: String? {
        switch self {
        case .noAccess: return "Allow full Photos access in the app"
        case .photoMissing: return "That photo is gone"
        case .albumMissing: return "Album not found"
        case .noAlbumChosen: return "Pick an album: hold the widget, Edit Widget"
        }
    }
}

struct AlbumInfo: Identifiable, Hashable {
    let id: String
    let title: String
}

/// Small wrappers around PhotoKit used by both the app and the widget.
enum PhotoLibrary {
    static let toDeleteTitle = "To delete"
    static let testAlbumTitle = "Shuffle test"

    static var hasFullAccess: Bool {
        PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized
    }

    static func asset(_ id: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
    }

    static func album(_ id: String) -> PHAssetCollection? {
        PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
    }

    /// Finds the album saved under `key`, or a regular album with this title, or creates one.
    static func findOrCreateAlbum(title: String, key: String) async throws -> PHAssetCollection {
        guard hasFullAccess else { throw PhotoLibraryError.noAccess }
        let defaults = AppGroup.defaults
        if let id = defaults.string(forKey: key), let existing = album(id) {
            return existing
        }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title == %@", title)
        if let existing = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options).firstObject {
            defaults.set(existing.localIdentifier, forKey: key)
            return existing
        }
        let placeholderID = Box<String>()
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
            placeholderID.value = request.placeholderForCreatedAssetCollection.localIdentifier
        }
        guard let id = placeholderID.value, let created = album(id) else { throw PhotoLibraryError.albumMissing }
        defaults.set(id, forKey: key)
        return created
    }

    /// The user's own album chosen for Delete in the app, if any (nil means the app's "To delete").
    static var customDeleteAlbumID: String? {
        guard let id = AppGroup.defaults.string(forKey: SharedKeys.toDeleteAlbumID),
              let album = album(id), album.localizedTitle != toDeleteTitle else { return nil }
        return id
    }

    /// nil goes back to the app's own "To delete" album (found or made the next time it's needed).
    static func setDeleteAlbum(id: String?) {
        if let id {
            AppGroup.defaults.set(id, forKey: SharedKeys.toDeleteAlbumID)
        } else {
            AppGroup.defaults.removeObject(forKey: SharedKeys.toDeleteAlbumID)
        }
    }

    static func toDeleteAlbum() async throws -> PHAssetCollection {
        try await findOrCreateAlbum(title: toDeleteTitle, key: SharedKeys.toDeleteAlbumID)
    }

    /// The To delete album if it already exists (never creates it).
    static func existingToDeleteAlbum() -> PHAssetCollection? {
        if let id = AppGroup.defaults.string(forKey: SharedKeys.toDeleteAlbumID), let a = album(id) { return a }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title == %@", toDeleteTitle)
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options).firstObject
    }

    /// Creates a new album with this name (used by "Add to Album" in the share panel).
    static func createAlbum(title: String) async throws -> PHAssetCollection {
        guard hasFullAccess else { throw PhotoLibraryError.noAccess }
        let placeholderID = Box<String>()
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: title)
            placeholderID.value = request.placeholderForCreatedAssetCollection.localIdentifier
        }
        guard let id = placeholderID.value, let created = album(id) else { throw PhotoLibraryError.albumMissing }
        return created
    }

    static func add(_ assetID: String, to album: PHAssetCollection) async throws {
        guard let asset = asset(assetID) else { throw PhotoLibraryError.photoMissing }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest(for: album)?.addAssets([asset] as NSArray)
        }
    }

    static func remove(_ assetID: String, from album: PHAssetCollection) async throws {
        guard let asset = asset(assetID) else { throw PhotoLibraryError.photoMissing }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest(for: album)?.removeAssets([asset] as NSArray)
        }
    }

    static func remove(_ assetIDs: [String], from album: PHAssetCollection) async throws {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: assetIDs, options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest(for: album)?.removeAssets(assets)
        }
    }

    /// Really deletes a photo. iOS shows its own confirmation; the photo goes to Recently Deleted.
    static func delete(_ assetID: String) async throws {
        _ = try await delete([assetID])
    }

    /// Deletes several photos with one confirmation. Returns the storage freed, in bytes.
    @discardableResult
    static func delete(_ assetIDs: [String]) async throws -> Int64 {
        let result = PHAsset.fetchAssets(withLocalIdentifiers: assetIDs, options: nil)
        guard result.count > 0 else { throw PhotoLibraryError.photoMissing }
        var bytes: Int64 = 0
        result.enumerateObjects { asset, _, _ in bytes += fileSize(asset) }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(result)
        }
        Stats.addDeleted(count: result.count, bytes: bytes)
        return bytes
    }

    /// The photo's size on disk (all its files, e.g. a Live Photo's video too). 0 if unknown.
    static func fileSize(_ asset: PHAsset) -> Int64 {
        let selector = NSSelectorFromString("fileSize")
        return PHAssetResource.assetResources(for: asset).reduce(Int64(0)) { total, resource in
            guard resource.responds(to: selector),
                  let size = resource.value(forKey: "fileSize") as? NSNumber else { return total }
            return total + size.int64Value
        }
    }

    /// Whether the photo's full picture is stored on this device (not only in iCloud).
    /// Apple has no official check, so this reads the resource's "locallyAvailable" flag; if that
    /// isn't there, it counts the photo as on the device.
    static func isOnDevice(_ asset: PHAsset) -> Bool {
        let resources = PHAssetResource.assetResources(for: asset)
        guard let resource = resources.first(where: { $0.type == .fullSizePhoto })
                ?? resources.first(where: { $0.type == .photo })
                ?? resources.first else { return false }
        let key = "locallyAvailable"
        guard resource.responds(to: NSSelectorFromString(key)) else { return true }
        return (resource.value(forKey: key) as? Bool) ?? true
    }

    /// All screenshots, newest first.
    static func screenshotIDs() -> [String] {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d AND (mediaSubtypes & %d) != 0",
                                        PHAssetMediaType.image.rawValue, PHAssetMediaSubtype.photoScreenshot.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        var ids: [String] = []
        PHAsset.fetchAssets(with: options).enumerateObjects { asset, _, _ in ids.append(asset.localIdentifier) }
        return ids
    }

    static func setHidden(_ assetID: String, _ hidden: Bool) async throws {
        guard let asset = asset(assetID) else { throw PhotoLibraryError.photoMissing }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest(for: asset).isHidden = hidden
        }
    }

    /// The photos taken on the same calendar day, oldest first.
    static func sameDayPhotoIDs(as asset: PHAsset) -> [String] {
        guard let date = asset.creationDate else { return [asset.localIdentifier] }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [asset.localIdentifier] }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d AND creationDate >= %@ AND creationDate < %@",
                                        PHAssetMediaType.image.rawValue, start as NSDate, end as NSDate)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        var ids: [String] = []
        PHAsset.fetchAssets(with: options).enumerateObjects { item, _, _ in ids.append(item.localIdentifier) }
        if !ids.contains(asset.localIdentifier) { ids.append(asset.localIdentifier) }
        return ids
    }

    static func setFavourite(_ assetID: String, _ value: Bool) async throws {
        guard let asset = asset(assetID) else { throw PhotoLibraryError.photoMissing }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest(for: asset).isFavorite = value
        }
    }

    static func isFavourite(_ assetID: String) -> Bool {
        asset(assetID)?.isFavorite ?? false
    }

    static func contains(_ assetID: String, album: PHAssetCollection) -> Bool {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "localIdentifier == %@", assetID)
        options.fetchLimit = 1
        return PHAsset.fetchAssets(in: album, options: options).count > 0
    }

    static func assetIDs(in album: PHAssetCollection) -> [String] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(in: album, options: options)
        var ids: [String] = []
        ids.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in ids.append(asset.localIdentifier) }
        return ids
    }

    /// Really deletes every photo in the album. iOS always shows its own confirmation first.
    /// Deleted photos go to Recently Deleted for 30 days.
    static func deleteAllPhotos(in album: PHAssetCollection) async throws {
        let assets = PHAsset.fetchAssets(in: album, options: nil)
        guard assets.count > 0 else { return }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assets)
        }
    }

    /// Regular albums the user made, for the album pickers.
    /// Holds just the photo for "Show in Photos": the user's shortcut finds it there and opens it.
    /// Kept out of album lists.
    static let finderTitle = "Show in Photos"

    /// Makes the Show in Photos album hold only this photo.
    static func putInFinderAlbum(_ assetID: String) async throws {
        let album = try await findOrCreateAlbum(title: finderTitle, key: "showInPhotosAlbumID")
        let others = assetIDs(in: album).filter { $0 != assetID }
        if !others.isEmpty { try await remove(others, from: album) }
        if !contains(assetID, album: album) { try await add(assetID, to: album) }
    }

    static func userAlbums() -> [AlbumInfo] {
        let result = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        var albums: [AlbumInfo] = []
        result.enumerateObjects { collection, _, _ in
            albums.append(AlbumInfo(id: collection.localIdentifier, title: collection.localizedTitle ?? "Untitled"))
        }
        albums.removeAll { $0.title == finderTitle }
        return albums.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    /// The newest photo in the library, used by the test widget before a shuffle exists.
    static func newestPhotoID() -> String? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        return PHAsset.fetchAssets(with: options).firstObject?.localIdentifier
    }
}
