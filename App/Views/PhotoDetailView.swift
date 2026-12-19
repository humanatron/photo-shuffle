import SwiftUI
import WidgetKit

/// Opened from the widget: tap the photo to see it full size, or tap Share to send it (screen 5).
struct PhotoDetailView: View {
    let assetID: String
    let startSharing: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var shareItems: [Any] = []
    @State private var isPreparingShare = false
    @State private var isFavourite = false
    @State private var markedForDeletion = false
    @State private var missing = false
    @State private var dateTaken: String?
    @State private var info: PhotoInfo?
    @State private var showInfo = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                } else if missing {
                    ContentUnavailableView("Photo not found", systemImage: "photo")
                        .foregroundStyle(.white)
                } else {
                    ProgressView().tint(.white)
                }
            }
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
                        Image(systemName: "info")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.white.opacity(0.2), in: Circle())
                    }
                    .accessibilityLabel("Photo details")
                    .disabled(info == nil)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.white.opacity(0.2), in: Circle())
                    }
                    .accessibilityLabel("Close")
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        Task { await toggleFavourite() }
                    } label: {
                        Image(systemName: isFavourite ? "heart.fill" : "heart")
                    }
                    Spacer()
                    Button {
                        info?.copySearchAndOpenPhotos()
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Copy search and open Photos")
                    .disabled(info == nil)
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
                    Spacer()
                    Button(role: .destructive) {
                        Task { await markForDeletion() }
                    } label: {
                        Image(systemName: markedForDeletion ? "trash.fill" : "trash")
                    }
                    .disabled(markedForDeletion)
                }
            }
            .toolbarBackground(.visible, for: .bottomBar)
            .sheet(isPresented: $showInfo) {
                if let info {
                    PhotoInfoSheet(info: info)
                        .presentationDetents([.medium, .large])
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        guard let asset = PhotoLibrary.asset(assetID) else { missing = true; return }
        dateTaken = asset.creationDate?.formatted(date: .long, time: .omitted)
        isFavourite = PhotoLibrary.isFavourite(assetID)
        if let album = PhotoLibrary.existingToDeleteAlbum() {
            markedForDeletion = PhotoLibrary.contains(assetID, album: album)
        }
        Task { info = await PhotoInfo.load(for: asset) }
        let screen = UIScreen.main.bounds.size
        let scale = UIScreen.main.scale
        image = await AssetImageLoader.image(for: assetID,
                                             targetSize: CGSize(width: screen.width * scale, height: screen.height * scale))
        if startSharing {
            // Give the photo screen time to finish sliding up; iOS drops a sheet opened mid-animation.
            try? await Task.sleep(for: .milliseconds(700))
            await share()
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
        if !shareItems.isEmpty { SharePresenter.present(shareItems) }
    }

    private func toggleFavourite() async {
        let newValue = !isFavourite
        do {
            try await PhotoLibrary.setFavourite(assetID, newValue)
            isFavourite = newValue
            WidgetCenter.shared.reloadAllTimelines()
        } catch {}
    }

    private func markForDeletion() async {
        do {
            let album = try await PhotoLibrary.toDeleteAlbum()
            try await PhotoLibrary.add(assetID, to: album)
            markedForDeletion = true
            ShuffleStore.update { $0.remove(id: assetID) }
            WidgetCenter.shared.reloadAllTimelines()
        } catch {}
    }
}

/// The "i" panel: what the app can read about the photo, and a button to find it in Apple Photos.
struct PhotoInfoSheet: View {
    let info: PhotoInfo
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        info.copySearchAndOpenPhotos()
                        copied = true
                    } label: {
                        Label("Copy search & open Photos", systemImage: "magnifyingglass")
                    }
                    if !info.searchText.isEmpty {
                        Text("“\(info.searchText)”")
                            .font(.callout.monospaced())
                            .textSelection(.enabled)
                    }
                } footer: {
                    Text("In Photos, tap Search, then tap the search bar and choose Paste. If nothing comes up, delete the place and search by date only.")
                }
                Section("Details") {
                    if let date = info.date {
                        LabeledContent("Taken", value: date.formatted(date: .long, time: .shortened))
                    }
                    if let place = info.place {
                        LabeledContent("Place", value: place)
                    } else if info.hasLocation {
                        LabeledContent("Place", value: "Has a location, name unavailable")
                    } else {
                        LabeledContent("Place", value: "No location saved")
                    }
                    if let filename = info.filename {
                        LabeledContent("File name", value: filename)
                    }
                    if let size = info.size {
                        LabeledContent("Size", value: size)
                    }
                    if !info.kind.isEmpty {
                        LabeledContent("Type", value: info.kind.joined(separator: ", "))
                    }
                }
                if !info.albums.isEmpty {
                    Section("In albums") {
                        ForEach(info.albums, id: \.self) { Text($0) }
                    }
                }
            }
            .navigationTitle("Photo details")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
