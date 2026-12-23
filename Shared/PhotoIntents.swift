import AppIntents
import Foundation
import WidgetKit

// The widget's buttons. Each one runs one of these App Intents, and when perform() returns,
// iOS redraws the widget. They are in both the app and the widget targets.
// Every intent carries the ID of the photo the widget was showing, so a tap always acts on
// the photo you saw, even if the widget was a little out of date.

struct NextPhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "Next photo"
    static let isDiscoverable: Bool = false

    @Parameter(title: "Photo ID") var assetID: String

    init() {}
    init(assetID: String) { self.assetID = assetID }

    func perform() async throws -> some IntentResult {
        WidgetStatus.clear()
        ShuffleStore.update { state in
            guard state.currentID == assetID else { return }
            state.record(HistoryEntry(action: .next, assetID: assetID, pointerBefore: state.pointer))
            state.advance()
        }
        Stats.addSeen()
        return .result()
    }
}

/// Goes back to the previous photo in the shuffle.
struct PreviousPhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "Previous photo"
    static let isDiscoverable: Bool = false

    @Parameter(title: "Photo ID") var assetID: String

    init() {}
    init(assetID: String) { self.assetID = assetID }

    func perform() async throws -> some IntentResult {
        WidgetStatus.clear()
        ShuffleStore.update { state in
            guard state.currentID == assetID, state.pointer > 0 else { return }
            state.pointer -= 1
            state.lastAdvance = Date()
        }
        return .result()
    }
}

/// "Delete" from the widget: adds the photo to the To delete album and shows the next one.
/// Nothing is really deleted until you review the album in the app.
struct MarkForDeletionIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark photo for deletion"
    static let isDiscoverable: Bool = false

    @Parameter(title: "Photo ID") var assetID: String

    init() {}
    init(assetID: String) { self.assetID = assetID }

    func perform() async throws -> some IntentResult {
        WidgetStatus.clear()
        do {
            let album = try await PhotoLibrary.toDeleteAlbum()
            try await PhotoLibrary.add(assetID, to: album)
            if let asset = PhotoLibrary.asset(assetID), asset.mediaSubtypes.contains(.photoScreenshot) {
                AppGroup.defaults.set(true, forKey: SharedKeys.suggestSweep)
            }
            ShuffleStore.update { state in
                let position = state.ids.firstIndex(of: assetID) ?? state.pointer
                state.record(HistoryEntry(action: .delete, assetID: assetID, pointerBefore: position,
                                          albumID: album.localIdentifier))
                state.remove(id: assetID)
            }
        } catch {
            WidgetStatus.setError(error.localizedDescription)
        }
        return .result()
    }
}

/// Toggles the heart in Photos.
struct ToggleFavouriteIntent: AppIntent {
    static let title: LocalizedStringResource = "Favourite photo"
    static let isDiscoverable: Bool = false

    @Parameter(title: "Photo ID") var assetID: String

    init() {}
    init(assetID: String) { self.assetID = assetID }

    func perform() async throws -> some IntentResult {
        WidgetStatus.clear()
        do {
            let was = PhotoLibrary.isFavourite(assetID)
            try await PhotoLibrary.setFavourite(assetID, !was)
            ShuffleStore.update { state in
                state.record(HistoryEntry(action: .favourite, assetID: assetID, pointerBefore: state.pointer,
                                          previousFlag: was))
            }
        } catch {
            WidgetStatus.setError(error.localizedDescription)
        }
        return .result()
    }
}

/// Adds the photo to the album chosen in the widget's settings (or takes it out if it's already there).
struct ToggleAlbumIntent: AppIntent {
    static let title: LocalizedStringResource = "Add photo to album"
    static let isDiscoverable: Bool = false

    @Parameter(title: "Photo ID") var assetID: String
    @Parameter(title: "Album ID") var albumID: String

    init() {}
    init(assetID: String, albumID: String) {
        self.assetID = assetID
        self.albumID = albumID
    }

    func perform() async throws -> some IntentResult {
        WidgetStatus.clear()
        do {
            guard !albumID.isEmpty else { throw PhotoLibraryError.noAlbumChosen }
            guard let album = PhotoLibrary.album(albumID) else { throw PhotoLibraryError.albumMissing }
            let wasIn = PhotoLibrary.contains(assetID, album: album)
            if wasIn {
                try await PhotoLibrary.remove(assetID, from: album)
            } else {
                try await PhotoLibrary.add(assetID, to: album)
            }
            ShuffleStore.update { state in
                state.record(HistoryEntry(action: .addToAlbum, assetID: assetID, pointerBefore: state.pointer,
                                          albumID: albumID, previousFlag: wasIn))
            }
        } catch {
            WidgetStatus.setError(error.localizedDescription)
        }
        return .result()
    }
}

/// Reverses the last widget action and shows that photo again.
struct UndoIntent: AppIntent {
    static let title: LocalizedStringResource = "Undo last action"
    static let isDiscoverable: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        WidgetStatus.clear()
        guard let entry = ShuffleStore.load().history.last else { return .result() }
        do {
            switch entry.action {
            case .next:
                break
            case .delete:
                if let id = entry.albumID, let album = PhotoLibrary.album(id) {
                    try await PhotoLibrary.remove(entry.assetID, from: album)
                }
            case .favourite:
                try await PhotoLibrary.setFavourite(entry.assetID, entry.previousFlag ?? false)
            case .addToAlbum:
                if let id = entry.albumID, let album = PhotoLibrary.album(id) {
                    if entry.previousFlag == true {
                        try await PhotoLibrary.add(entry.assetID, to: album)
                    } else {
                        try await PhotoLibrary.remove(entry.assetID, from: album)
                    }
                }
            }
            ShuffleStore.update { state in
                if let last = state.history.last, last.assetID == entry.assetID, last.action == entry.action {
                    state.history.removeLast()
                }
                if entry.action == .delete {
                    state.reinsert(id: entry.assetID, at: entry.pointerBefore)
                } else {
                    state.show(id: entry.assetID, fallback: entry.pointerBefore)
                }
            }
        } catch {
            WidgetStatus.setError(error.localizedDescription)
        }
        return .result()
    }
}

// MARK: - Build step 1: the test widget's single button

/// Adds the shown photo to a "Shuffle test" album and records what happened, and in which
/// process it ran, so the test widget can show whether widget-side photo changes work.
struct TestAddToAlbumIntent: AppIntent {
    static let title: LocalizedStringResource = "Test: add photo to album"
    static let isDiscoverable: Bool = false

    @Parameter(title: "Photo ID") var assetID: String

    init() {}
    init(assetID: String) { self.assetID = assetID }

    func perform() async throws -> some IntentResult {
        let place = WidgetStatus.isRunningInWidget ? "widget" : "app"
        let time = Date().formatted(date: .omitted, time: .shortened)
        do {
            let album = try await PhotoLibrary.findOrCreateAlbum(title: PhotoLibrary.testAlbumTitle,
                                                                 key: SharedKeys.testAlbumID)
            try await PhotoLibrary.add(assetID, to: album)
            AppGroup.defaults.set("✅ Added at \(time) (ran in \(place))", forKey: SharedKeys.testStatus)
        } catch {
            AppGroup.defaults.set("❌ \(time) (\(place)): \(error.localizedDescription)", forKey: SharedKeys.testStatus)
        }
        return .result()
    }
}
