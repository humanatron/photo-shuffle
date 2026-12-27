import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Timeline

/// What one button shows and does.
enum Slot {
    case action(WidgetAction)
    case album(id: String, title: String, contains: Bool)
}

struct ShuffleEntry: TimelineEntry {
    let date: Date
    var assetID: String?
    var image: UIImage?
    var isFavourite = false
    var slots: [Slot] = []
    var colors: [ButtonColor] = []
    var canUndo = false
    var fillPhoto = true
    var tapOpensApp = true
    var canGoBack = false
    var message: String?

    static let placeholder = ShuffleEntry(date: Date(), slots: ShuffleWidgetConfiguration.defaults.map { .action($0) })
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
        // Each widget has its own buttons, set in Edit Widget.
        entry.fillPhoto = config.fillPhoto
        entry.tapOpensApp = config.tapOpensApp
        // "Show buttons" off: just the photo and the arrows.
        // Every slot keeps its place: a "None" slot stays an empty gap, so one button can sit bottom right.
        var chosenPairs = config.showButtons ? Array(zip(config.slots, config.colors).prefix(family.slotCount)) : []
        if chosenPairs.allSatisfy({ $0.0.action == .empty }) { chosenPairs = [] }
        let chosen = chosenPairs.map(\.0)
        entry.colors = chosenPairs.map(\.1)
        entry.slots = chosen.map { slot in
            if let albumID = slot.albumID {
                return .album(id: albumID, title: String(slot.title.dropFirst("Album: ".count)), contains: false)
            }
            return .action(slot.action ?? .empty)
        }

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
        entry.slots = entry.slots.map { slot in
            guard case let .album(albumID, title, _) = slot else { return slot }
            let contains = PhotoLibrary.album(albumID).map { PhotoLibrary.contains(id, album: $0) } ?? false
            return .album(id: albumID, title: title, contains: contains)
        }
        entry.canUndo = !state.history.isEmpty
        entry.canGoBack = state.pointer > 0
        entry.message = WidgetStatus.recentError
        return entry
    }
}

extension ShuffleEntry {
    /// True when at least one slot shows a button.
    var hasButtons: Bool { slots.contains { if case .action(.empty) = $0 { return false } else { return true } } }

    /// Slots split into rows, keeping each slot's place; rows with no buttons at all are left out.
    struct PlacedSlot { let index: Int; let slot: Slot }

    func buttonRows(columns: Int) -> [[PlacedSlot]] {
        stride(from: 0, to: slots.count, by: columns).map { start in
            (start..<(start + columns)).map { PlacedSlot(index: $0, slot: $0 < slots.count ? slots[$0] : .action(.empty)) }
        }
        .filter { row in row.contains { if case .action(.empty) = $0.slot { return false } else { return true } } }
    }

    func color(at index: Int) -> ButtonColor {
        colors.indices.contains(index) ? colors[index] : .plain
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
                case .systemMedium: if entry.fillPhoto || !entry.hasButtons { fullMedium } else { medium }
                default: if entry.fillPhoto || !entry.hasButtons { fullLarge } else { large }
                }
            }
        }
    }

    private var small: some View {
        ZStack {
            PhotoTap(entry: entry) { Color.clear.contentShape(Rectangle()) }
            VStack(spacing: 0) {
                ErrorBanner(message: entry.message)
                Spacer()
                HStack(spacing: 2) {
                    NavButton(direction: .back, entry: entry, hitPadding: 4)
                    Spacer(minLength: 0)
                    ForEach(Array(entry.slots.enumerated()), id: \.offset) { index, slot in
                        ActionButton(slot: slot, entry: entry, style: .compact, color: entry.color(at: index))
                    }
                    Spacer(minLength: 0)
                    NavButton(direction: .next, entry: entry, hitPadding: 4)
                }
            }
            .padding(4)
        }
        .containerBackground(for: .widget) {
            PhotoView(image: entry.image)
        }
    }

    private var medium: some View {
        HStack(spacing: 10) {
            TappablePhoto(entry: entry, cornerRadius: 14)
            VStack(spacing: 6) {
                ErrorBanner(message: entry.message)
                ButtonGrid(slots: entry.slots, entry: entry, columns: 2)
            }
            .frame(maxWidth: 150)
        }
        .padding(10)
        .containerBackground(.background, for: .widget)
    }

    /// The whole photo, behind everything else: opens it in the app (or goes to the next one).
    private var photoTapArea: some View {
        PhotoTap(entry: entry) { Color.clear.contentShape(Rectangle()) }
    }

    private var fullMedium: some View {
        ZStack {
            photoTapArea
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading) {
                    ErrorBanner(message: entry.message)
                    Spacer()
                    NavButton(direction: .back, entry: entry)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    NavButton(direction: .next, entry: entry)
                    if entry.hasButtons {
                        // One row for 1 or 2 buttons, two rows for 3 or 4.
                        ButtonGrid(slots: entry.slots, entry: entry, columns: 2, style: .overlay)
                            .frame(width: 136, height: entry.buttonRows(columns: 2).count > 1 ? 98 : 46)
                    }
                }
            }
            .padding(10)
        }
        .containerBackground(for: .widget) { PhotoView(image: entry.image) }
    }

    private var fullLarge: some View {
        ZStack {
            photoTapArea
            VStack(alignment: .leading, spacing: 8) {
                ErrorBanner(message: entry.message)
                Spacer()
                HStack {
                    NavButton(direction: .back, entry: entry)
                    Spacer()
                    NavButton(direction: .next, entry: entry)
                }
                if entry.hasButtons {
                    ButtonGrid(slots: entry.slots, entry: entry, columns: 3, style: .overlay)
                        .frame(height: entry.buttonRows(columns: 3).count > 1 ? 92 : 43)
                }
            }
            .padding(10)
        }
        .containerBackground(for: .widget) { PhotoView(image: entry.image) }
    }

    private var large: some View {
        VStack(spacing: 8) {
            TappablePhoto(entry: entry, cornerRadius: 16)
            ErrorBanner(message: entry.message)
            ButtonGrid(slots: entry.slots, entry: entry, columns: 3)
                .frame(height: entry.buttonRows(columns: 3).count > 1 ? 96 : 46)
        }
        .padding(12)
        .containerBackground(.background, for: .widget)
    }
}

/// The photo as a Next button, with small Back and Next buttons in the bottom corners.
struct TappablePhoto: View {
    let entry: ShuffleEntry
    let cornerRadius: CGFloat

    var body: some View {
        ZStack {
            PhotoTap(entry: entry) { PhotoView(image: entry.image) }
            VStack {
                Spacer()
                HStack {
                    NavButton(direction: .back, entry: entry)
                    Spacer()
                    NavButton(direction: .next, entry: entry)
                }
            }
            .padding(6)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Tapping the photo: opens it in Photo Shuffle, or shows the next photo (a widget setting).
struct PhotoTap<Content: View>: View {
    let entry: ShuffleEntry
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let id = entry.assetID {
            if entry.tapOpensApp {
                Link(destination: DeepLink.photo(id)) { content() }
            } else {
                Button(intent: NextPhotoIntent(assetID: id)) { content() }
                    .buttonStyle(.plain)
            }
        } else {
            content()
        }
    }
}

/// The small round Back and Next buttons on the photo. The tap area is bigger than the circle,
/// so a slightly-off tap still counts as Back/Next rather than opening the photo.
struct NavButton: View {
    enum Direction { case back, next }
    let direction: Direction
    let entry: ShuffleEntry
    var hitPadding: CGFloat = 8

    var body: some View {
        if let id = entry.assetID {
            switch direction {
            case .back:
                Button(intent: PreviousPhotoIntent(assetID: id)) { face("arrow.backward") }
                    .buttonStyle(.plain)
                    .opacity(entry.canGoBack ? 1 : 0.4)
            case .next:
                Button(intent: NextPhotoIntent(assetID: id)) { face("arrow.forward") }
                    .buttonStyle(.plain)
            }
        }
    }

    private func face(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(.black.opacity(0.4), in: Circle())
            .padding(hitPadding)
            .contentShape(Rectangle())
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
    let slots: [Slot]
    let entry: ShuffleEntry
    let columns: Int
    var style: ActionButton.Style = .labelled

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Array(entry.buttonRows(columns: columns).enumerated()), id: \.offset) { _, row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.index) { item in
                        ActionButton(slot: item.slot, entry: entry, style: style, color: entry.color(at: item.index))
                    }
                }
            }
        }
    }
}

struct ActionButton: View {
    enum Style { case compact, labelled, overlay }

    let slot: Slot
    let entry: ShuffleEntry
    let style: Style
    var color: ButtonColor = .plain

    var body: some View {
        if let id = entry.assetID {
            switch slot {
            case let .album(albumID, title, contains):
                Button(intent: ToggleAlbumIntent(assetID: id, albumID: albumID)) {
                    face(title, contains ? "checkmark.rectangle.stack.fill" : "rectangle.stack.badge.plus",
                         tint: contains ? .green : .primary)
                }
                .buttonStyle(.plain)
            case let .action(action):
                actionButton(action, id: id)
            }
        }
    }

    @ViewBuilder
    private func actionButton(_ action: WidgetAction, id: String) -> some View {
        switch action {
        case .next:
            Button(intent: NextPhotoIntent(assetID: id)) { face("Next", "arrow.right") }
                .buttonStyle(.plain)
        case .back:
            Button(intent: PreviousPhotoIntent(assetID: id)) { face("Back", "arrow.left") }
                .buttonStyle(.plain)
                .opacity(entry.canGoBack ? 1 : 0.4)
        case .delete:
            // Adds it to "To delete" and shows the next photo; empty the album in the app.
            Button(intent: MarkForDeletionIntent(assetID: id)) { face("Delete", "trash", tint: .red) }
                .buttonStyle(.plain)
        case .deleteNow:
            // A widget can't show Apple's delete confirmation, so this opens the app to ask.
            Link(destination: DeepLink.delete(id)) { face("Delete now", "trash.fill", tint: .red) }
        case .favourite:
            Button(intent: ToggleFavouriteIntent(assetID: id)) {
                face("Favourite", entry.isFavourite ? "heart.fill" : "heart", tint: .pink)
            }
            .buttonStyle(.plain)
        case .undo:
            Button(intent: UndoIntent()) { face("Undo", "arrow.uturn.backward") }
                .buttonStyle(.plain)
                .opacity(entry.canUndo ? 1 : 0.4)
        case .share:
            // A widget can't show the share sheet, so Share opens the app with the photo ready.
            Link(destination: DeepLink.share(id)) { face("Share", "square.and.arrow.up") }
        case .openPhotos:
            Link(destination: DeepLink.openPhotos) { face("Photos", "photo.on.rectangle") }
        case .sweep:
            Link(destination: DeepLink.sweep) { face("Sweep", "timer", tint: .orange) }
        case .openApp:
            Link(destination: DeepLink.photo(id)) { face("App", "arrow.up.forward.app") }
        case .empty:
            // A gap that holds its slot's place.
            if style == .compact {
                Color.clear.frame(width: 34, height: 34)
            } else {
                Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func face(_ title: String, _ symbol: String, tint: Color = .primary) -> some View {
        // A chosen button colour tints the icon and label; the button itself keeps its normal look.
        let custom = color.swiftUI
        switch style {
        case .compact:
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(custom ?? (tint == .primary ? .white : tint))
                .frame(width: 34, height: 34)
                .background(Color.black.opacity(0.55), in: Circle())
        case .labelled:
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(custom ?? tint)
                Text(title)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(custom.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.fill.tertiary)
            }
        case .overlay:
            // Floating over the photo: frosted glass, always light text.
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(custom ?? (tint == .primary ? .white : tint))
                Text(title)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(custom ?? .white.opacity(0.9))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(Color.black.opacity(0.35))
                }
            }
            .environment(\.colorScheme, .dark)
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
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()
    }
}
