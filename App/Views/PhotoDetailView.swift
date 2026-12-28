import SwiftUI
import Photos
import WidgetKit

/// Opened from the widget: the photo full size, with the things you'd otherwise go to Photos for.
struct PhotoDetailView: View {
    let startSharing: Bool
    var startDeleting = false
    /// The app's main page (vs. opened on top of something): X leaves the app, and there's a gear.
    var isMain = false
    var onSettings: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var assetID: String
    @State private var image: UIImage?
    @State private var shareItems: [Any] = []
    @State private var isPreparingShare = false
    @State private var isFavourite = false
    @State private var missing = false
    @State private var dateTaken: String?
    @State private var info: PhotoInfo?
    @State private var showShortcutSetup = false
    @State private var showInfo = false
    @State private var marked: Set<String> = []
    @State private var undoStack: [UndoStep] = []

    /// Things the Undo button can take back.
    enum UndoStep {
        case marked(id: String, position: Int)
        case unmarked(id: String)
        case hidden(id: String, position: Int)
        case favourite(id: String, was: Bool)
    }
    @State private var sameDay: [String] = []
    @State private var errorMessage: String?
    @State private var didAutoShare = false
    @State private var didAutoDelete = false
    @State private var showSweep = false
    @State private var showReview = false
    @State private var toDeleteCount = 0
    @State private var showAlbums = false

    init(assetID: String, startSharing: Bool, startDeleting: Bool = false, isMain: Bool = false, onSettings: (() -> Void)? = nil) {
        self.startSharing = startSharing
        self.startDeleting = startDeleting
        self.isMain = isMain
        self.onSettings = onSettings
        _assetID = State(initialValue: assetID)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if missing {
                    ZStack {
                        Color.black
                        ContentUnavailableView("Photo not found", systemImage: "photo")
                            .foregroundStyle(.white)
                    }
                } else {
                    // Swipe left and right through the photos from the same day; pinch to zoom.
                    TabView(selection: $assetID) {
                        ForEach(sameDay.isEmpty ? [assetID] : sameDay, id: \.self) { id in
                            PhotoPage(assetID: id).tag(id)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .overlay(alignment: .top) {
                        if marked.contains(assetID) {
                            Label("In To delete · tap the trash again to keep it", systemImage: "trash.fill")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.red.opacity(0.85), in: Capsule())
                                .foregroundStyle(.white)
                                .padding(.top, 8)
                        }
                    }
                }
                // Shortcuts under the photo (kept out of the top bar, where iOS hides their labels).
                HStack(spacing: 8) {
                    Button {
                        showSweep = true
                    } label: {
                        pill("Screenshot Sweep", "sparkles", .orange)
                    }
                    .accessibilityLabel("Screenshot Sweep game")
                    if toDeleteCount > 0 {
                        Button {
                            showReview = true
                        } label: {
                            pill("\(toDeleteCount) to delete · Review", "trash", .red)
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(.vertical, 6)
                if sameDay.count > 1 {
                    SameDayStrip(ids: sameDay, selected: $assetID, marked: marked)
                }
                if isMain {
                    HStack {
                        bottomButtons
                    }
                    .font(.title2)
                    .tint(.white)
                    .frame(height: 44)
                    .padding(.horizontal, 28)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
                    Label("Swipe up from the bottom to close", systemImage: "chevron.up")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.45))
                        .padding(.bottom, 2)
                        .accessibilityHidden(true)
                }
            }
            .background(Color.black.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if let dateTaken {
                        Text(dateTaken)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showInfo = true
                    } label: {
                        circleIcon("info")
                    }
                    .accessibilityLabel("Photo details")
                    .disabled(info == nil)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if #available(iOS 27, *) {
                            Button("Show in Photos", systemImage: "photo.on.rectangle.angled") {
                                Task { await showInPhotos() }
                            }
                        }
                        Button("Open the Photos app", systemImage: "photo.on.rectangle") {
                            if let url = URL(string: "photos-redirect://") { UIApplication.shared.open(url) }
                        }
                        Button("Delete now", systemImage: "trash.fill", role: .destructive) {
                            Task { await delete() }
                        }
                        Button("Hide photo", systemImage: "eye.slash") {
                            Task { await hide() }
                        }
                    } label: {
                        circleIcon("ellipsis")
                    }
                    .accessibilityLabel("More")
                }
                if let onSettings {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            onSettings()
                        } label: {
                            circleIcon("gearshape")
                        }
                        .accessibilityLabel("Settings")
                    }
                }
                // On the main page there's nothing to close: swipe up to leave, like any app.
                // (Apple doesn't allow apps to close themselves.)
                if !isMain {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            dismiss()
                        } label: {
                            circleIcon("xmark")
                        }
                        .accessibilityLabel("Close")
                    }
                }
                if !isMain {
                    ToolbarItemGroup(placement: .bottomBar) {
                        bottomButtons
                    }
                }
            }
            .toolbarBackground(.visible, for: .bottomBar)
            .sheet(isPresented: $showShortcutSetup) {
                ShowInPhotosSetupView(assetID: assetID) {
                    showShortcutSetup = false
                    Task { await showInPhotos() }
                }
            }
            .sheet(isPresented: $showInfo) {
                if let info {
                    PhotoInfoSheet(info: info)
                        .presentationDetents([.medium, .large])
                }
            }
            .sheet(isPresented: $showAlbums) {
                AlbumPickerView(assetID: assetID) { showAlbums = false }
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showReview, onDismiss: refreshToDeleteCount) {
                ToDeleteReviewView()
            }
            .fullScreenCover(isPresented: $showSweep) {
                ScreenshotSweepView()
            }
            .alert("Something went wrong", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .task(id: assetID) { await load() }
        }
    }

    private func pill(_ title: String, _ symbol: String, _ color: Color) -> some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(color.opacity(0.85), in: Capsule())
            .foregroundStyle(.white)
    }

    /// Favourite, album, undo, share, trash. In the toolbar on pushed screens; on the main page,
    /// drawn in the page itself so the swipe-up hint can sit underneath, clear of the Home swipe.
    @ViewBuilder private var bottomButtons: some View {
        Button {
            Task { await toggleFavourite() }
        } label: {
            Image(systemName: isFavourite ? "heart.fill" : "heart")
        }
        .accessibilityLabel("Favourite")
        .sensoryFeedback(.success, trigger: isFavourite) { _, new in new }
        Spacer()
        Button {
            showAlbums = true
        } label: {
            Image(systemName: "rectangle.stack.badge.plus")
        }
        .accessibilityLabel("Add to album")
        Spacer()
        Button {
            Task { await undo() }
        } label: {
            Image(systemName: "arrow.uturn.backward")
        }
        .accessibilityLabel("Undo")
        .disabled(undoStack.isEmpty)
        Spacer()
        Button {
            Task { await share() }
        } label: {
            if isPreparingShare {
                ProgressView()
            } else {
                Image(systemName: "square.and.arrow.up")
            }
        }
        .accessibilityLabel("Share")
        Spacer()
        Button(role: .destructive) {
            Task { await toggleMarked() }
        } label: {
            Image(systemName: marked.contains(assetID) ? "trash.slash.fill" : "trash")
        }
        .accessibilityLabel(marked.contains(assetID) ? "Take out of To delete" : "Add to To delete")
    }

    private func circleIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(.white.opacity(0.2), in: Circle())
    }

    private func load() async {
        guard let asset = PhotoLibrary.asset(assetID) else { missing = true; return }
        missing = false
        shareItems = []
        info = nil
        dateTaken = asset.creationDate?.formatted(date: .abbreviated, time: .omitted)
        isFavourite = PhotoLibrary.isFavourite(assetID)
        refreshToDeleteCount()
        if marked.isEmpty, let album = PhotoLibrary.existingToDeleteAlbum() {
            marked = Set(PhotoLibrary.assetIDs(in: album))
        }
        if sameDay.isEmpty || !sameDay.contains(assetID) {
            sameDay = PhotoLibrary.sameDayPhotoIDs(as: asset)
        }
        // Download the neighbours you're likely to swipe to.
        if let index = sameDay.firstIndex(of: assetID) {
            PhotoImages.prefetch(Array(sameDay[max(0, index - 3)..<min(sameDay.count, index + 6)]))
        }
        let id = assetID
        Task { info = await PhotoInfo.load(for: asset) }
        let screen = UIScreen.main.bounds.size
        let scale = UIScreen.main.scale
        let loaded = await AssetImageLoader.image(for: id,
                                                  targetSize: CGSize(width: screen.width * scale, height: screen.height * scale))
        guard id == assetID else { return }
        image = loaded
        if startSharing && !didAutoShare {
            didAutoShare = true
            // Give the photo screen time to finish sliding up; iOS drops a sheet opened mid-animation.
            try? await Task.sleep(for: .milliseconds(700))
            await share()
        }
        if startDeleting && !didAutoDelete {
            didAutoDelete = true
            // From the widget's Delete now button: ask right away.
            try? await Task.sleep(for: .milliseconds(400))
            await delete()
        }
    }

    /// Hands the photo to the user's "Open in Photos" shortcut, which opens it in Apple's Photos.
    /// (Apps can't open one photo in Photos themselves; Shortcuts' Open Photo action can.)
    private func showInPhotos() async {
        guard ShowInPhotos.isSetUp else { showShortcutSetup = true; return }
        do {
            try await PhotoLibrary.putInFinderAlbum(assetID)
            ShowInPhotos.run()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func share() async {
        guard !isPreparingShare else { return }
        isPreparingShare = true
        defer { isPreparingShare = false }
        if shareItems.isEmpty {
            if let url = await AssetImageLoader.shareableFile(for: assetID) {
                shareItems = [url]
            } else if let image {
                shareItems = [image]
            }
        }
        if !shareItems.isEmpty { SharePresenter.present(shareItems, assetID: assetID) }
    }

    private func toggleFavourite() async {
        let newValue = !isFavourite
        do {
            try await PhotoLibrary.setFavourite(assetID, newValue)
            undoStack.append(.favourite(id: assetID, was: !newValue))
            isFavourite = newValue
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Really deletes the photo. iOS asks to confirm, and it stays in Recently Deleted for 30 days.
    @discardableResult
    private func delete() async -> Bool {
        do {
            try await PhotoLibrary.delete(assetID)
            photoGone()
            return true
        } catch {
            // Tapping "Don't Allow" on Apple's confirmation lands here too; that's not worth an alert.
            if (error as NSError).code != 3072 { errorMessage = error.localizedDescription }
            return false
        }
    }

    private func refreshToDeleteCount() {
        toDeleteCount = PhotoLibrary.existingToDeleteAlbum().map { PhotoLibrary.assetIDs(in: $0).count } ?? 0
    }

    /// Trash button: selects the photo for deletion (adds it to "To delete") and moves to the next one,
    /// or, if it's already selected, takes it back out. Empty the album later in one go.
    private func toggleMarked() async {
        let id = assetID
        do {
            let album = try await PhotoLibrary.toDeleteAlbum()
            if marked.contains(id) {
                try await PhotoLibrary.remove(id, from: album)
                marked.remove(id)
                restoreToShuffle(id, at: ShuffleStore.load().pointer)
                undoStack.append(.unmarked(id: id))
            } else {
                try await PhotoLibrary.add(id, to: album)
                marked.insert(id)
                var position = 0
                ShuffleStore.update { state in
                    position = state.ids.firstIndex(of: id) ?? state.pointer
                    state.remove(id: id)
                }
                undoStack.append(.marked(id: id, position: position))
                moveToNextUnmarked()
            }
            refreshToDeleteCount()
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Next photo from the same day that isn't selected; otherwise the next shuffle photo.
    private func moveToNextUnmarked() {
        if let index = sameDay.firstIndex(of: assetID),
           let next = sameDay[(index + 1)...].first(where: { !marked.contains($0) }) {
            assetID = next
        } else if isMain, let next = ShuffleStore.load().currentID, next != assetID {
            sameDay = []
            assetID = next
        }
    }

    private func restoreToShuffle(_ id: String, at position: Int) {
        ShuffleStore.update { state in
            let pointer = state.pointer
            state.reinsert(id: id, at: position)
            state.pointer = min(pointer, max(state.ids.count - 1, 0))
        }
    }

    private func undo() async {
        guard let step = undoStack.popLast() else { return }
        do {
            switch step {
            case let .marked(id, position):
                if let album = PhotoLibrary.existingToDeleteAlbum() { try await PhotoLibrary.remove(id, from: album) }
                marked.remove(id)
                restoreToShuffle(id, at: position)
                show(id)
            case let .unmarked(id):
                let album = try await PhotoLibrary.toDeleteAlbum()
                try await PhotoLibrary.add(id, to: album)
                marked.insert(id)
                ShuffleStore.update { $0.remove(id: id) }
                show(id)
            case let .hidden(id, position):
                try await PhotoLibrary.setHidden(id, false)
                restoreToShuffle(id, at: position)
                sameDay = []
                show(id)
            case let .favourite(id, was):
                try await PhotoLibrary.setFavourite(id, was)
                show(id)
                isFavourite = was
            }
            refreshToDeleteCount()
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func show(_ id: String) {
        if !sameDay.isEmpty && !sameDay.contains(id) { sameDay = [] }
        assetID = id
    }

    private func hide() async {
        let id = assetID
        do {
            let position = ShuffleStore.load().ids.firstIndex(of: id) ?? ShuffleStore.load().pointer
            try await PhotoLibrary.setHidden(id, true)
            undoStack.append(.hidden(id: id, position: position))
            photoGone()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// After a delete or hide: drop it from the shuffle and show the next photo from that day, or close.
    private func photoGone() {
        let gone = assetID
        ShuffleStore.update { $0.remove(id: gone) }
        WidgetCenter.shared.reloadAllTimelines()
        let index = sameDay.firstIndex(of: gone)
        sameDay.removeAll { $0 == gone }
        if let index, !sameDay.isEmpty {
            assetID = sameDay[min(index, sameDay.count - 1)]
        } else if isMain, let next = ShuffleStore.load().currentID {
            sameDay = []
            assetID = next
        } else {
            dismiss()
        }
    }
}

/// Thumbnails of the other photos taken the same day. Tap one to show it.
struct SameDayStrip: View {
    let ids: [String]
    @Binding var selected: String
    var marked: Set<String> = []

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 3) {
                    ForEach(ids, id: \.self) { id in
                        Button {
                            selected = id
                        } label: {
                            AssetThumbnail(assetID: id)
                                .frame(width: 48, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay {
                                    if id == selected {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(.white, lineWidth: 2)
                                    }
                                }
                                .overlay(alignment: .bottomTrailing) {
                                    if marked.contains(id) {
                                        Image(systemName: "trash.circle.fill")
                                            .symbolRenderingMode(.multicolor)
                                            .foregroundStyle(.white, .red)
                                            .font(.system(size: 16))
                                            .padding(2)
                                    }
                                }
                                .opacity(id == selected ? 1 : (marked.contains(id) ? 0.45 : 0.7))
                        }
                        .buttonStyle(.plain)
                        .id(id)
                    }
                }
                .padding(.horizontal, 8)
            }
            .frame(height: 60)
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
            .onChange(of: selected) { _, id in
                withAnimation { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }
}

/// The "i" panel: what the app can read about the photo. Tap any row to copy it.
struct PhotoInfoSheet: View {
    let info: PhotoInfo
    @State private var copiedText: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Apple doesn't let apps open a photo in the Photos app. To find it there: tap the date below to copy it, open Photos, tap Search and paste. The day shows under Collections, not Photos.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button {
                        if let url = URL(string: "photos-redirect://") { UIApplication.shared.open(url) }
                    } label: {
                        Label("Open the Photos app", systemImage: "photo.on.rectangle")
                    }
                } header: {
                    Text("Find it in Photos")
                }
                Section {
                    if let filename = info.filename { row("File name", filename) }
                    if let date = info.date {
                        row("Taken", date.formatted(date: .long, time: .shortened))
                    }
                    if let dateSearch = info.dateSearch { row("Date", dateSearch) }
                    if let place = info.place {
                        row("Place", place)
                    } else {
                        row("Place", info.hasLocation ? "Has a location, name unavailable" : "No location saved", copyable: false)
                    }
                    if let size = info.size { row("Size", size) }
                    if !info.kind.isEmpty { row("Type", info.kind.joined(separator: ", ")) }
                } header: {
                    Text("Details")
                } footer: {
                    Text("Tap any line to copy it.")
                }
                if !info.albums.isEmpty {
                    Section("In albums") {
                        ForEach(info.albums, id: \.self) { album in
                            copyButton(album) { Text(album).foregroundStyle(.primary) }
                        }
                    }
                }
            }
            .navigationTitle("Photo details")
            .navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .bottom) {
                if let copiedText {
                    Label("Copied \(copiedText)", systemImage: "checkmark.circle.fill")
                        .lineLimit(1)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 24)
                        .padding(.horizontal, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: copiedText)
        }
    }

    @ViewBuilder
    private func row(_ label: String, _ value: String, copyable: Bool = true) -> some View {
        let content = LabeledContent {
            Text(value).multilineTextAlignment(.trailing)
        } label: {
            Text(label).foregroundStyle(.primary)
        }
        if copyable {
            copyButton(value) {
                HStack {
                    content
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
        } else {
            content
        }
    }

    private func copyButton<Content: View>(_ value: String, @ViewBuilder label: () -> Content) -> some View {
        Button {
            UIPasteboard.general.string = value
            copiedText = "“\(value)”"
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                if copiedText == "“\(value)”" { copiedText = nil }
            }
        } label: {
            label()
        }
        .contextMenu {
            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = value }
        }
    }
}
