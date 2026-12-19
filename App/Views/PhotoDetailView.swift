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
        if !shareItems.isEmpty { SharePresenter.present(shareItems, assetID: assetID) }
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

/// The "i" panel: what the app can read about the photo. Tap any row to copy it.
struct PhotoInfoSheet: View {
    let info: PhotoInfo
    @State private var copiedText: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        info.copySearchAndOpenPhotos()
                    } label: {
                        Label("Copy “\(info.searchText)” & open Photos", systemImage: "magnifyingglass")
                    }
                } footer: {
                    Text("Apple doesn't let apps type into the Photos search for you. In Photos, tap Search, tap the search bar and choose Paste.")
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
