import Foundation
import Photos
import WidgetKit

/// Builds the shuffled list of photo IDs for the chosen range and saves it for the widget.
enum ShuffleBuilder {
    static func build(range: ShuffleRange) async {
        let ids = await Task.detached(priority: .userInitiated) { () -> [String] in
            var ids = fetchIDs(for: range)
            if let album = PhotoLibrary.existingToDeleteAlbum() {
                let marked = Set(PhotoLibrary.assetIDs(in: album))
                ids.removeAll { marked.contains($0) }
            }
            if range.order == .random { ids.shuffle() }
            return ids
        }.value

        var state = ShuffleState()
        state.ids = ids
        state.builtAt = Date()
        state.rangeSummary = range.summary
        ShuffleStore.save(state)

        // Start fresh thumbnails and make the first batch before the widget asks.
        ThumbnailCache.removeAll()
        let first = Array(ids.prefix(100))
        await Task.detached(priority: .userInitiated) { ThumbnailCache.prewarm(first.prefix(5)) }.value
        WidgetCenter.shared.reloadAllTimelines()
        Task.detached(priority: .utility) { ThumbnailCache.prewarm(first.dropFirst(5)) }
    }

    /// Photos only (no videos). Live Photos are included and show as stills.
    static func fetchIDs(for range: ShuffleRange) -> [String] {
        let calendar = Calendar.current
        let now = Date()
        var predicates = [NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)]

        switch range.kind {
        case .all, .album, .onThisDay:
            break
        case .lastMonth:
            let start = calendar.date(byAdding: .month, value: -1, to: now) ?? now
            predicates.append(NSPredicate(format: "creationDate >= %@", start as NSDate))
        case .thisYear:
            let start = calendar.date(from: calendar.dateComponents([.year], from: now)) ?? now
            predicates.append(NSPredicate(format: "creationDate >= %@", start as NSDate))
        case .custom:
            let start = calendar.startOfDay(for: min(range.customStart, range.customEnd))
            let endDay = calendar.startOfDay(for: max(range.customStart, range.customEnd))
            let end = calendar.date(byAdding: .day, value: 1, to: endDay) ?? endDay
            predicates.append(NSPredicate(format: "creationDate >= %@ AND creationDate < %@", start as NSDate, end as NSDate))
        case .screenshots:
            predicates.append(NSPredicate(format: "(mediaSubtypes & %d) != 0", PHAssetMediaSubtype.photoScreenshot.rawValue))
        }

        if range.skipScreenshots && range.kind != .screenshots {
            predicates.append(NSPredicate(format: "(mediaSubtypes & %d) == 0", PHAssetMediaSubtype.photoScreenshot.rawValue))
        }

        let options = PHFetchOptions()
        if range.order != .random {
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: range.order == .oldestFirst)]
        }
        options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)

        let result: PHFetchResult<PHAsset>
        if range.kind == .album, let id = range.albumID, let album = PhotoLibrary.album(id) {
            result = PHAsset.fetchAssets(in: album, options: options)
        } else if range.kind == .album {
            return []
        } else {
            result = PHAsset.fetchAssets(with: options)
        }

        var ids: [String] = []
        ids.reserveCapacity(result.count)
        let today = calendar.dateComponents([.month, .day], from: now)
        result.enumerateObjects { asset, _, _ in
            if range.kind == .onThisDay {
                guard let date = asset.creationDate else { return }
                let parts = calendar.dateComponents([.month, .day, .year], from: date)
                guard parts.month == today.month, parts.day == today.day,
                      parts.year != calendar.component(.year, from: now) else { return }
            }
            if range.onDeviceOnly && !PhotoLibrary.isOnDevice(asset) { return }
            ids.append(asset.localIdentifier)
        }
        return ids
    }
}
