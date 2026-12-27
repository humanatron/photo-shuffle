import AppIntents
import SwiftUI

/// Built-in things a button can do.
enum WidgetAction: String, CaseIterable {
    case next, back, delete, deleteNow, favourite, undo, share, openPhotos, openApp, sweep, settings, empty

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
        case .settings: return "Widget settings"
        case .empty: return "None (hide this button)"
        }
    }
}

/// A colour you can give a button, to tell albums apart at a glance.
enum ButtonColor: String, AppEnum, Codable {
    case plain, red, orange, yellow, green, mint, teal, blue, indigo, purple, pink, brown

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Colour"
    static let caseDisplayRepresentations: [ButtonColor: DisplayRepresentation] = [
        .plain: "No colour", .red: "Red", .orange: "Orange", .yellow: "Yellow", .green: "Green",
        .mint: "Mint", .teal: "Teal", .blue: "Blue", .indigo: "Indigo", .purple: "Purple",
        .pink: "Pink", .brown: "Brown",
    ]
}

extension ButtonColor {
    var swiftUI: Color? {
        switch self {
        case .plain: return nil
        case .red: return .red
        case .orange: return .orange
        case .yellow: return .yellow
        case .green: return .green
        case .mint: return .mint
        case .teal: return .teal
        case .blue: return .blue
        case .indigo: return .indigo
        case .purple: return .purple
        case .pink: return .pink
        case .brown: return .brown
        }
    }
}

/// The widget's buttons and look, chosen in the app (Settings > Widget).
/// The widget's buttons and look. Set only in the app (Settings > Widget).
struct WidgetPrefs: Codable, Equatable {
    /// "action:<name>" or "album:<album id>", six of them.
    var slots: [String] = WidgetPrefs.defaultSlots
    var colors: [ButtonColor] = Array(repeating: .plain, count: 6)
    var showButtons = true
    var fillPhoto = true
    var tapOpensApp = true

    static let defaultSlots = ["action:delete", "action:favourite", "action:undo",
                               "action:share", "action:openPhotos", "action:openApp"]
    private static let key = "widgetPrefs"

    static func load() -> WidgetPrefs {
        guard let data = AppGroup.defaults.data(forKey: key),
              var prefs = try? JSONDecoder().decode(WidgetPrefs.self, from: data) else { return WidgetPrefs() }
        while prefs.slots.count < 6 { prefs.slots.append("action:empty") }
        while prefs.colors.count < 6 { prefs.colors.append(.plain) }
        return prefs
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { AppGroup.defaults.set(data, forKey: Self.key) }
    }

    static func action(of slot: String) -> WidgetAction? {
        slot.hasPrefix("action:") ? WidgetAction(rawValue: String(slot.dropFirst(7))) : nil
    }

    static func albumID(of slot: String) -> String? {
        slot.hasPrefix("album:") ? String(slot.dropFirst(6)) : nil
    }
}

extension ButtonColor {
    var name: String { self == .plain ? "No colour" : rawValue.capitalized }
}
