import AppIntents
import Photos
import WidgetKit

/// Built-in things a button can do.
enum WidgetAction: String, CaseIterable {
    case next, back, delete, deleteNow, favourite, undo, share, openPhotos, openApp, sweep, empty

    var title: String {
        switch self {
        case .next: return "Next"
        case .back: return "Back (previous photo)"
        case .delete: return "Delete (adds to To delete)"
        case .deleteNow: return "Delete now (asks to confirm)"
        case .favourite: return "Favourite"
        case .undo: return "Undo"
        case .share: return "Share"
        case .openPhotos: return "Open the Photos app"
        case .sweep: return "Screenshot Sweep game"
        case .openApp: return "Open Photo Shuffle"
        case .empty: return "None (hide this button)"
        }
    }
}

/// A colour you can give a button, to tell albums apart at a glance.
enum ButtonColor: String, AppEnum {
    case plain, red, orange, yellow, green, mint, teal, blue, indigo, purple, pink, brown

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Colour"
    static let caseDisplayRepresentations: [ButtonColor: DisplayRepresentation] = [
        .plain: "No colour", .red: "Red", .orange: "Orange", .yellow: "Yellow", .green: "Green",
        .mint: "Mint", .teal: "Teal", .blue: "Blue", .indigo: "Indigo", .purple: "Purple",
        .pink: "Pink", .brown: "Brown",
    ]
}

/// One choice for a button slot in Edit Widget: a built-in action, or "add to" one of your albums.
struct SlotEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Button"
    static let defaultQuery = SlotQuery()

    /// "action:delete" or "album:<album id>"
    var id: String
    var title: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }

    var action: WidgetAction? {
        id.hasPrefix("action:") ? WidgetAction(rawValue: String(id.dropFirst("action:".count))) : nil
    }

    var albumID: String? {
        id.hasPrefix("album:") ? String(id.dropFirst("album:".count)) : nil
    }

    static func forAction(_ action: WidgetAction) -> SlotEntity {
        SlotEntity(id: "action:\(action.rawValue)", title: action.title)
    }

    static func album(id: String, title: String) -> SlotEntity {
        SlotEntity(id: "album:\(id)", title: "Album: \(title)")
    }
}

struct SlotQuery: EntityQuery {
    func entities(for identifiers: [SlotEntity.ID]) async throws -> [SlotEntity] {
        let albumIDs = identifiers.compactMap { $0.hasPrefix("album:") ? String($0.dropFirst(6)) : nil }
        var titles: [String: String] = [:]
        if !albumIDs.isEmpty {
            PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: albumIDs, options: nil)
                .enumerateObjects { c, _, _ in titles[c.localIdentifier] = c.localizedTitle ?? "Untitled" }
        }
        return identifiers.compactMap { id -> SlotEntity? in
            if id.hasPrefix("action:") {
                return WidgetAction(rawValue: String(id.dropFirst(7))).map(SlotEntity.forAction)
            }
            let albumID = String(id.dropFirst(6))
            return titles[albumID].map { SlotEntity.album(id: albumID, title: $0) }
        }
    }

    func suggestedEntities() async throws -> [SlotEntity] {
        // "None" first, so hiding a button is easy to find.
        let actions = ([.empty] + WidgetAction.allCases.filter { $0 != .empty }).map(SlotEntity.forAction)
        let albums = PhotoLibrary.userAlbums()
            .map { SlotEntity.album(id: $0.id, title: $0.title) }
        return actions + albums
    }
}

/// The settings shown when you long-press the widget and choose Edit Widget.
/// Small shows buttons 1 and 2, Medium 1 to 4, Large 1 to 6. Set a button to "None" to remove it.
struct ShuffleWidgetConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Photo Shuffle"
    static let description = IntentDescription("Each button can be an action or one of your albums. Set any button to None to hide it, or turn off Show buttons.")

    // First in Edit Widget, so it's easy to find.
    @Parameter(title: "Show buttons on the photo", default: true) var showButtons: Bool
    @Parameter(title: "Button 1") var slot1: SlotEntity?
    @Parameter(title: "Button 1 colour", default: .plain) var color1: ButtonColor
    @Parameter(title: "Button 2") var slot2: SlotEntity?
    @Parameter(title: "Button 2 colour", default: .plain) var color2: ButtonColor
    @Parameter(title: "Button 3") var slot3: SlotEntity?
    @Parameter(title: "Button 3 colour", default: .plain) var color3: ButtonColor
    @Parameter(title: "Button 4") var slot4: SlotEntity?
    @Parameter(title: "Button 4 colour", default: .plain) var color4: ButtonColor
    @Parameter(title: "Button 5") var slot5: SlotEntity?
    @Parameter(title: "Button 5 colour", default: .plain) var color5: ButtonColor
    @Parameter(title: "Button 6") var slot6: SlotEntity?
    @Parameter(title: "Button 6 colour", default: .plain) var color6: ButtonColor
    @Parameter(title: "Photo fills the widget", default: true) var fillPhoto: Bool
    @Parameter(title: "Tap photo to open it in the app", default: true) var tapOpensApp: Bool

    init() {}

    /// What a slot does when it hasn't been set.
    static let defaults: [WidgetAction] = [.delete, .favourite, .undo, .share, .openPhotos, .openApp]

    var colors: [ButtonColor] { [color1, color2, color3, color4, color5, color6] }

    var slots: [SlotEntity] {
        zip([slot1, slot2, slot3, slot4, slot5, slot6], Self.defaults).map { $0 ?? .forAction($1) }
    }
}
