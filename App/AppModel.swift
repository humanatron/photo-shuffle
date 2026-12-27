import Observation
import Photos
import SwiftUI
import WidgetKit

/// A photo opened from the widget (tap the photo, or the Share button).
struct OpenedPhoto: Identifiable {
    let assetID: String
    let share: Bool
    var delete: Bool = false
    /// New each time, so opening the same photo again from the widget still refreshes the screen.
    let token = UUID()
    var id: String { assetID + (share ? "#share" : "") + token.uuidString }
}

@MainActor
@Observable
final class AppModel {
    var authorization: PHAuthorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    var range: ShuffleRange = .load()
    var isBuilding = false
    var photoCount = 0
    var position = 0
    var lastBuilt: Date?
    var rangeSummary = ""
    var openedPhoto: OpenedPhoto?
    var showSweep = false
    /// Set by the widget's Settings button or the app icon's "Widget settings" menu item.
    var showWidgetSettings = false
    private(set) var autoAdvance: Bool = AppGroup.defaults.bool(forKey: SharedKeys.autoAdvance)
    var testStatus: String?

    var hasAnyAccess: Bool { authorization == .authorized || authorization == .limited }

    init() {
        refresh()
    }

    func refresh() {
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        let state = ShuffleStore.load()
        photoCount = state.ids.count
        position = state.ids.isEmpty ? 0 : state.pointer + 1
        lastBuilt = state.builtAt
        rangeSummary = state.rangeSummary
        testStatus = AppGroup.defaults.string(forKey: SharedKeys.testStatus)

        // Keep a few thumbnails ready ahead of the widget.
        if !state.ids.isEmpty, hasAnyAccess {
            let upcoming = Array(state.ids.dropFirst(state.pointer).prefix(100))
            Task.detached(priority: .utility) { ThumbnailCache.prewarm(upcoming) }
        }
    }

    func setAutoAdvance(_ on: Bool) {
        autoAdvance = on
        AppGroup.defaults.set(on, forKey: SharedKeys.autoAdvance)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func requestAccess() async {
        authorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        if hasAnyAccess {
            if ShuffleStore.load().ids.isEmpty { await rebuild() }
        }
    }

    func rebuild() async {
        guard !isBuilding else { return }
        isBuilding = true
        range.save()
        await ShuffleBuilder.build(range: range)
        isBuilding = false
        refresh()
    }

    func handle(url: URL) {
        guard url.scheme == AppGroup.urlScheme else { return }
        let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "id" })?.value
        if url.host == "settings" {
            showWidgetSettings = true
            return
        }
        if url.host == "sweep" {
            showSweep = true
            return
        }
        if url.host == "photos" {
            if let photos = URL(string: "photos-redirect://") {
                UIApplication.shared.open(photos)
            }
            return
        }
        guard let id else { return }
        openedPhoto = OpenedPhoto(assetID: id, share: url.host == "share", delete: url.host == "delete")
    }
}
