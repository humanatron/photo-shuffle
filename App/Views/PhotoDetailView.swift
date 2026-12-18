import SwiftUI
import WidgetKit

/// Opened from the widget: tap the photo to see it full size, or tap Share to send it (screen 5).
struct PhotoDetailView: View {
    let assetID: String
    let startSharing: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var shareURL: URL?
    @State private var showShare = false
    @State private var isFavourite = false
    @State private var markedForDeletion = false
    @State private var missing = false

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
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        Task { await toggleFavourite() }
                    } label: {
                        Image(systemName: isFavourite ? "heart.fill" : "heart")
                    }
                    Spacer()
                    Button {
                        Task { await share() }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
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
            .sheet(isPresented: $showShare) {
                if let shareURL {
                    ActivityView(items: [shareURL])
                        .presentationDetents([.medium, .large])
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        guard PhotoLibrary.asset(assetID) != nil else { missing = true; return }
        isFavourite = PhotoLibrary.isFavourite(assetID)
        if let album = PhotoLibrary.existingToDeleteAlbum() {
            markedForDeletion = PhotoLibrary.contains(assetID, album: album)
        }
        let screen = UIScreen.main.bounds.size
        let scale = UIScreen.main.scale
        image = await AssetImageLoader.image(for: assetID,
                                             targetSize: CGSize(width: screen.width * scale, height: screen.height * scale))
        if startSharing { await share() }
    }

    private func share() async {
        if shareURL == nil { shareURL = await AssetImageLoader.shareableFile(for: assetID) }
        if shareURL != nil { showShare = true }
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
