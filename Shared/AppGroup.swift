import Foundation

/// Everything the app and the widget share lives in one App Group folder.
/// The group id comes from Info.plist (AppGroupIdentifier), which is filled in from the
/// APP_GROUP_ID build setting, so you only change it in one place.
enum AppGroup {
    static let identifier: String = {
        if let id = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String,
           !id.isEmpty, !id.contains("$(") {
            return id
        }
        return "group.com.example.photoshuffle"
    }()

    static var containerURL: URL {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url
        }
        // App Group not set up (signing problem). Fall back to a private folder so nothing crashes;
        // the widget and app just won't see each other's data.
        let fallback = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: true)
        return fallback
    }

    static var defaults: UserDefaults { UserDefaults(suiteName: identifier) ?? .standard }

    static let urlScheme = "photoshuffle"
}

enum SharedKeys {
    static let toDeleteAlbumID = "toDeleteAlbumID"
    static let testAlbumID = "testAlbumID"
    static let testStatus = "testStatus"
    static let lastError = "lastError"
    static let lastErrorDate = "lastErrorDate"
    static let autoAdvance = "autoAdvance"
    static let shuffleRange = "shuffleRange"
    static let finderAlbumID = "finderAlbumID"
    /// Set when a screenshot is deleted from the widget; the app then offers Screenshot Sweep.
    static let suggestSweep = "suggestSweep"
}

enum WidgetKinds {
    static let shuffle = "ShuffleWidget"
    static let test = "TestAlbumWidget"
}

/// Links the widget opens in the app.
enum DeepLink {
    static func photo(_ id: String) -> URL { make(host: "photo", id: id) }
    static func share(_ id: String) -> URL { make(host: "share", id: id) }
    /// Opens the app, which asks Apple's delete confirmation for this photo (a widget can't show it).
    static func delete(_ id: String) -> URL { make(host: "delete", id: id) }
    /// Opens Photo Shuffle, which then switches to Apple's Photos app.
    static let openPhotos = URL(string: "\(AppGroup.urlScheme)://photos")!
    /// Opens the Screenshot Sweep game.
    static let sweep = URL(string: "\(AppGroup.urlScheme)://sweep")!

    private static func make(host: String, id: String) -> URL {
        var c = URLComponents()
        c.scheme = AppGroup.urlScheme
        c.host = host
        c.queryItems = [URLQueryItem(name: "id", value: id)]
        return c.url ?? URL(string: "\(AppGroup.urlScheme)://")!
    }
}

/// A short message the widget shows after a button fails (for example, no album picked).
enum WidgetStatus {
    static func setError(_ message: String) {
        AppGroup.defaults.set(message, forKey: SharedKeys.lastError)
        AppGroup.defaults.set(Date(), forKey: SharedKeys.lastErrorDate)
    }

    static func clear() {
        AppGroup.defaults.removeObject(forKey: SharedKeys.lastError)
    }

    /// The error, if it happened in the last two minutes.
    static var recentError: String? {
        guard let msg = AppGroup.defaults.string(forKey: SharedKeys.lastError),
              let date = AppGroup.defaults.object(forKey: SharedKeys.lastErrorDate) as? Date,
              Date().timeIntervalSince(date) < 120 else { return nil }
        return msg
    }

    static var isRunningInWidget: Bool {
        Bundle.main.bundleURL.pathExtension == "appex"
    }
}

/// Lets a value be set from inside a PhotoKit change block.
final class Box<T>: @unchecked Sendable {
    var value: T?
    init() {}
}
