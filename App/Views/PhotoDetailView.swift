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
    @State private var showInfo = false
    @State private var showEditor = false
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
                }
                if toDeleteCount > 0 {
                    Button {
                        showReview = true
                    } label: {
                        Label("\(toDeleteCount) in To delete · Review & empty", systemImage: "trash")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.red.opacity(0.85), in: Capsule())
                            .foregroundStyle(.white)
                    }
                    .padding(.vertical, 6)
                }
                if sameDay.count > 1 {
                    SameDayStrip(ids: sameDay, selected: $assetID)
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
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSweep = true
                    } label: {
                        Label("Sweep", systemImage: "sparkles")
                            .labelStyle(.titleAndIcon)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(.orange.opacity(0.85), in: Capsule())
                    }
                    .accessibilityLabel("Screenshot Sweep game")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if isMain { AppSuspender.goHome() } else { dismiss() }
                    } label: {
                        circleIcon("xmark")
                    }
                    .accessibilityLabel(isMain ? "Close app" : "Close")
                }
                ToolbarItemGroup(placement: .bottomBar) {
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
                        showEditor = true
                    } label: {
                        Image(systemName: "crop.rotate")
                    }
                    .accessibilityLabel("Crop and rotate")
                    .disabled(image == nil)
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
                        Task { await markForDeletion() }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel("Add to To delete")
                }
            }
            .toolbarBackground(.visible, for: .bottomBar)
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
            .fullScreenCover(isPresented: $showEditor) {
                CropRotateView(assetID: assetID) { edited in
                    if edited { Task { await load() } }
                }
            }
            .alert("Something went wrong", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .task(id: assetID) { await load() }
        }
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
            // From the widget's Delete button: ask right away, then go back to the Home Screen.
            try? await Task.sleep(for: .milliseconds(400))
            if await delete() { AppSuspender.goHome() }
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

    /// Trash button: adds the photo to "To delete" and moves on. Empty the album later in one go.
    private func markForDeletion() async {
        do {
            let album = try await PhotoLibrary.toDeleteAlbum()
            try await PhotoLibrary.add(assetID, to: album)
            refreshToDeleteCount()
            photoGone()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func hide() async {
        do {
            try await PhotoLibrary.setHidden(assetID, true)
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
                                .opacity(id == selected ? 1 : 0.7)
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
