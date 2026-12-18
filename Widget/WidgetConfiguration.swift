import AppIntents
import Photos
import WidgetKit

/// An album the user can pick in Edit Widget, for the Add to album button.
struct AlbumEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Album"
    static let defaultQuery = AlbumQuery()

    var id: String
    var title: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }
}

struct AlbumQuery: EntityQuery {
    func entities(for identifiers: [AlbumEntity.ID]) async throws -> [AlbumEntity] {
        let result = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: identifiers, options: nil)
        var albums: [AlbumEntity] = []
        result.enumerateObjects { collection, _, _ in
            albums.append(AlbumEntity(id: collection.localIdentifier, title: collection.localizedTitle ?? "Untitled"))
        }
        return albums
    }

    func suggestedEntities() async throws -> [AlbumEntity] {
        PhotoLibrary.userAlbums()
            .filter { $0.title != PhotoLibrary.toDeleteTitle }
            .map { AlbumEntity(id: $0.id, title: $0.title) }
    }
}

/// What goes in each button slot. Chosen per widget in Edit Widget.
enum WidgetAction: String, AppEnum {
    case next, delete, favourite, addToAlbum, share, undo, empty

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Button"
    static let caseDisplayRepresentations: [WidgetAction: DisplayRepresentation] = [
        .next: "Next",
        .delete: "Delete (to the To delete album)",
        .favourite: "Favourite",
        .addToAlbum: "Add to album",
        .share: "Share",
        .undo: "Undo",
        .empty: "Nothing",
    ]
}

/// The settings shown when you long-press the widget and choose Edit Widget.
/// Small shows buttons 1 and 2, Medium 1 to 4, Large 1 to 6.
struct ShuffleWidgetConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Photo Shuffle"
    static let description = IntentDescription("Shuffle through your photos and sort them from the Home Screen.")

    @Parameter(title: "Album for Add to album")
    var album: AlbumEntity?

    @Parameter(title: "Button 1", default: .next) var slot1: WidgetAction
    @Parameter(title: "Button 2", default: .delete) var slot2: WidgetAction
    @Parameter(title: "Button 3", default: .favourite) var slot3: WidgetAction
    @Parameter(title: "Button 4", default: .addToAlbum) var slot4: WidgetAction
    @Parameter(title: "Button 5", default: .share) var slot5: WidgetAction
    @Parameter(title: "Button 6", default: .undo) var slot6: WidgetAction

    init() {}

    var slots: [WidgetAction] { [slot1, slot2, slot3, slot4, slot5, slot6] }
}
