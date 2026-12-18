import Foundation

enum RecordedAction: String, Codable {
    case next, delete, favourite, addToAlbum
}

/// One step that Undo can reverse.
struct HistoryEntry: Codable {
    var action: RecordedAction
    var assetID: String
    /// Where the photo sat in the list before the action.
    var pointerBefore: Int
    var albumID: String?
    /// Favourite / in-album state before the action.
    var previousFlag: Bool?
}

/// The shuffled list of photo IDs and a pointer into it. Stored as JSON in the App Group.
/// The app builds the list; the widget only moves the pointer and removes photos marked for deletion.
struct ShuffleState: Codable {
    var ids: [String] = []
    var pointer: Int = 0
    var history: [HistoryEntry] = []
    var builtAt: Date?
    var lastAdvance: Date = Date()
    var rangeSummary: String = ""

    static let historyLimit = 30

    var currentID: String? { ids.indices.contains(pointer) ? ids[pointer] : nil }

    mutating func record(_ entry: HistoryEntry) {
        history.append(entry)
        if history.count > Self.historyLimit {
            history.removeFirst(history.count - Self.historyLimit)
        }
    }

    /// Moves to the next photo. When the list runs out it reshuffles and starts again,
    /// so nothing repeats until every photo has been shown once.
    mutating func advance() {
        guard !ids.isEmpty else { return }
        pointer += 1
        if pointer >= ids.count {
            ids.shuffle()
            pointer = 0
            history.removeAll()
        }
        lastAdvance = Date()
    }

    /// Takes a photo out of the list. If it was the current one, the next photo slides into place.
    mutating func remove(id: String) {
        guard let index = ids.firstIndex(of: id) else { return }
        ids.remove(at: index)
        if index < pointer { pointer -= 1 }
        if pointer >= ids.count { pointer = 0 }
    }

    /// Puts a photo back into the list at a position and shows it.
    mutating func reinsert(id: String, at position: Int) {
        if let existing = ids.firstIndex(of: id) {
            pointer = existing
            return
        }
        let index = min(max(position, 0), ids.count)
        ids.insert(id, at: index)
        pointer = index
    }

    /// Shows a specific photo if it is in the list.
    mutating func show(id: String, fallback: Int) {
        if let index = ids.firstIndex(of: id) {
            pointer = index
        } else if !ids.isEmpty {
            pointer = min(max(fallback, 0), ids.count - 1)
        }
    }
}

enum ShuffleStore {
    static var fileURL: URL { AppGroup.containerURL.appendingPathComponent("shuffle.json") }

    static func load() -> ShuffleState {
        guard let data = try? Data(contentsOf: fileURL),
              let state = try? JSONDecoder().decode(ShuffleState.self, from: data) else { return ShuffleState() }
        return state
    }

    static func save(_ state: ShuffleState) {
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    /// Load, change, save in one go.
    static func update(_ body: (inout ShuffleState) -> Void) {
        var state = load()
        body(&state)
        save(state)
    }
}
