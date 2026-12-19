import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Timeline

struct ShuffleEntry: TimelineEntry {
    let date: Date
    var assetID: String?
    var image: UIImage?
    var isFavourite = false
    var isInAlbum = false
    var albumID: String?
    var albumTitle: String?
    var slots: [WidgetAction] = []
    var canUndo = false
    var message: String?

    static let placeholder = ShuffleEntry(date: Date(), slots: [.next, .delete, .favourite, .addToAlbum, .share, .undo])
}

struct ShuffleProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ShuffleEntry {
        var entry = ShuffleEntry.placeholder
        entry.slots = Array(entry.slots.prefix(context.family.slotCount))
        return entry
    }

    func snapshot(for configuration: ShuffleWidgetConfiguration, in context: Context) async -> ShuffleEntry {
        makeEntry(configuration, family: context.family, allowAutoAdvance: false)
    }

    func timeline(for configuration: ShuffleWidgetConfiguration, in context: Context) async -> Timeline<ShuffleEntry> {
        let entry = makeEntry(configuration, family: context.family, allowAutoAdvance: true)
        // iOS limits background refreshes, so hourly is the most we ask for. Taps always refresh at once.
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: Date()) ?? Date().addingTimeInterval(3600)
        return Timeline(entries: [entry], policy: .after(next))
    }

    private func makeEntry(_ config: ShuffleWidgetConfiguration, family: WidgetFamily, allowAutoAdvance: Bool) -> ShuffleEntry {
        var entry = ShuffleEntry(date: Date())
        entry.slots = Array(config.slots.filter { $0 != .empty }.prefix(family.slotCount))
        entry.albumID = config.album?.id
        entry.albumTitle = config.album?.title

        guard PhotoLibrary.hasFullAccess else {
            entry.message = "Open Photo Shuffle to allow access to your photos"
            return entry
        }

        var state = ShuffleStore.load()
        guard !state.ids.isEmpty else {
            entry.message = "Open Photo Shuffle and choose photos to shuffle"
            return entry
        }

        var changed = false
        if allowAutoAdvance,
           AppGroup.defaults.bool(forKey: SharedKeys.autoAdvance),
           Date().timeIntervalSince(state.lastAdvance) > 55 * 60 {
            state.advance()
            changed = true
        }

        // Find the next photo that has an image on this phone (a saved thumbnail, or the phone's
        // own small preview for iCloud photos). Photos that are gone are dropped from the list.
        var attempts = 0
        while let id = state.currentID, attempts < 15 {
            if let image = ThumbnailCache.image(for: id) {
                entry.assetID = id
                entry.image = image
                break
            }
            state.remove(id: id)
            changed = true
            attempts += 1
        }
        if changed { ShuffleStore.save(state) }

        guard let id = entry.assetID else {
            entry.message = "No photos on this iPhone in the range. Open the app to pick another."
            return entry
        }

        entry.isFavourite = PhotoLibrary.isFavourite(id)
        if let albumID = entry.albumID, let album = PhotoLibrary.album(albumID) {
            entry.isInAlbum = PhotoLibrary.contains(id, album: album)
        }
        entry.canUndo = !state.history.isEmpty
        entry.message = WidgetStatus.recentError
        return entry
    }
}

extension WidgetFamily {
    var slotCount: Int {
        switch self {
        case .systemSmall: return 2
        case .systemMedium: return 4
        default: return 6
        }
    }
}

// MARK: - Views

struct ShuffleWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShuffleEntry

    var body: some View {
        Group {
            if entry.assetID == nil {
                EmptyStateView(message: entry.message ?? "")
                    .containerBackground(.fill.tertiary, for: .widget)
            } else {
                switch family {
                case .systemSmall: small
                case .systemMedium: medium
                default: large
                }
            }
        }
        .widgetURL(entry.assetID.map(DeepLink.photo))
    }

    private var small: some View {
        VStack(spacing: 0) {
            ErrorBanner(message: entry.message)
            Spacer()
            HStack(spacing: 6) {
                Spacer()
                ForEach(Array(entry.slots.enumerated()), id: \.offset) { _, action in
                    ActionButton(action: action, entry: entry, style: .compact)
                }
            }
        }
        .padding(8)
        .containerBackground(for: .widget) {
            PhotoView(image: entry.image)
        }
    }

    private var medium: some View {
        HStack(spacing: 10) {
            PhotoView(image: entry.image)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(spacing: 6) {
                ErrorBanner(message: entry.message)
                ButtonGrid(slots: entry.slots, entry: entry, columns: 2)
            }
            .frame(maxWidth: 150)
        }
        .padding(10)
        .containerBackground(.background, for: .widget)
    }

    private var large: some View {
        VStack(spacing: 8) {
            PhotoView(image: entry.image)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            ErrorBanner(message: entry.message)
            ButtonGrid(slots: entry.slots, entry: entry, columns: 3)
                .frame(height: 96)
        }
        .padding(12)
        .containerBackground(.background, for: .widget)
    }
}

struct PhotoView: View {
    let image: UIImage?

    var body: some View {
        Color.gray.opacity(0.2)
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .keepsFullColor()
                        .scaledToFill()
                }
            }
            .clipped()
    }
}

extension Image {
    /// On tinted or clear Home Screens (iOS 18+), keep photos in full colour.
    @ViewBuilder func keepsFullColor() -> some View {
        if #available(iOS 18.0, *) {
            self.widgetAccentedRenderingMode(.fullColor)
        } else {
            self
        }
    }
}

struct ButtonGrid: View {
    let slots: [WidgetAction]
    let entry: ShuffleEntry
    let columns: Int

    var body: some View {
        let rows = stride(from: 0, to: slots.count, by: columns).map { Array(slots[$0..<min($0 + columns, slots.count)]) }
        VStack(spacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 6) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, action in
                        ActionButton(action: action, entry: entry, style: .labelled)
                    }
                }
            }
        }
    }
}

struct ActionButton: View {
    enum Style { case compact, labelled }

    let action: WidgetAction
    let entry: ShuffleEntry
    let style: Style

    var body: some View {
        if let id = entry.assetID {
            switch action {
            case .next:
                Button(intent: NextPhotoIntent(assetID: id)) { face("Next", "arrow.right") }
                    .buttonStyle(.plain)
            case .delete:
                Button(intent: MarkForDeletionIntent(assetID: id)) { face("Delete", "trash", tint: .red) }
                    .buttonStyle(.plain)
            case .favourite:
                Button(intent: ToggleFavouriteIntent(assetID: id)) {
                    face("Favourite", entry.isFavourite ? "heart.fill" : "heart", tint: .pink)
                }
                .buttonStyle(.plain)
            case .addToAlbum:
                Button(intent: ToggleAlbumIntent(assetID: id, albumID: entry.albumID ?? "")) {
                    face(entry.albumTitle ?? "Album",
                         entry.isInAlbum ? "checkmark.rectangle.stack.fill" : "rectangle.stack.badge.plus")
                }
                .buttonStyle(.plain)
            case .share:
                // A widget can't show the share sheet, so Share opens the app with the photo ready.
                Link(destination: DeepLink.share(id)) { face("Share", "square.and.arrow.up") }
            case .undo:
                Button(intent: UndoIntent()) { face("Undo", "arrow.uturn.backward") }
                    .buttonStyle(.plain)
                    .opacity(entry.canUndo ? 1 : 0.4)
            case .empty:
                Color.clear
            }
        }
    }

    @ViewBuilder
    private func face(_ title: String, _ symbol: String, tint: Color = .primary) -> some View {
        switch style {
        case .compact:
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint == .primary ? .white : tint)
                .frame(width: 34, height: 34)
                .background(.black.opacity(0.45), in: Circle())
        case .labelled:
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

struct ErrorBanner: View {
    let message: String?

    var body: some View {
        if let message {
            Text(message)
                .font(.caption2)
                .lineLimit(2)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 6))
        }
    }
}

struct EmptyStateView: View {
    let message: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.title2)
            Text(message)
                .font(.caption)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}

// MARK: - Widget

struct ShuffleWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKinds.shuffle,
                               intent: ShuffleWidgetConfiguration.self,
                               provider: ShuffleProvider()) { entry in
            ShuffleWidgetView(entry: entry)
        }
        .configurationDisplayName("Photo Shuffle")
        .description("Shuffle your photos. Next, Delete, Favourite and more, right from the Home Screen.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
