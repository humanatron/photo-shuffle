import Foundation

enum ShuffleRangeKind: String, Codable, CaseIterable, Identifiable {
    case all, lastMonth, thisYear, custom, album, onThisDay, screenshots

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All photos"
        case .lastMonth: return "Last month"
        case .thisYear: return "This year"
        case .custom: return "Custom dates"
        case .album: return "One album"
        case .onThisDay: return "On this day"
        case .screenshots: return "Screenshots only"
        }
    }
}

/// Which photos go into the shuffle. Saved in the App Group so the widget can show it.
struct ShuffleRange: Codable, Equatable {
    var kind: ShuffleRangeKind = .all
    var customStart: Date = Calendar.current.date(byAdding: .month, value: -6, to: Date()) ?? Date()
    var customEnd: Date = Date()
    var albumID: String?
    var albumTitle: String?
    /// Optional so ranges saved by older versions still load.
    var skipScreenshotsSetting: Bool?
    var orderSetting: ShuffleOrder?
    var order: ShuffleOrder {
        get { orderSetting ?? .random }
        set { orderSetting = newValue }
    }
    var onDeviceOnlySetting: Bool?
    /// Only photos whose full picture is already stored on this iPhone (no iCloud download).
    var onDeviceOnly: Bool {
        get { onDeviceOnlySetting ?? false }
        set { onDeviceOnlySetting = newValue }
    }
    var skipScreenshots: Bool {
        get { skipScreenshotsSetting ?? false }
        set { skipScreenshotsSetting = newValue }
    }

    static func load() -> ShuffleRange {
        guard let data = AppGroup.defaults.data(forKey: SharedKeys.shuffleRange),
              let range = try? JSONDecoder().decode(ShuffleRange.self, from: data) else { return ShuffleRange() }
        return range
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            AppGroup.defaults.set(data, forKey: SharedKeys.shuffleRange)
        }
    }

    var summary: String {
        switch kind {
        case .custom:
            let f = DateFormatter()
            f.dateStyle = .medium
            return "\(f.string(from: customStart)) to \(f.string(from: customEnd))"
        case .album:
            return albumTitle ?? "Album"
        default:
            return kind.title
        }
    }
}

/// How the photos are lined up in the widget.
enum ShuffleOrder: String, Codable, CaseIterable, Identifiable {
    case random, newestFirst, oldestFirst
    var id: String { rawValue }
    var title: String {
        switch self {
        case .random: return "Random"
        case .newestFirst: return "Newest first"
        case .oldestFirst: return "Oldest first"
        }
    }
}
