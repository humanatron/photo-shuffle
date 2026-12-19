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
