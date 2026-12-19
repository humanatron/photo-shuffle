import SwiftUI
import UIKit
import Photos
import WidgetKit

/// "Add to Album" in the share panel, next to Apple's "Add to Shared Album".
final class AddToAlbumActivity: UIActivity {
    private let assetID: String

    init(assetID: String) {
        self.assetID = assetID
        super.init()
    }

    override class var activityCategory: UIActivity.Category { .action }
    override var activityType: UIActivity.ActivityType? { UIActivity.ActivityType("photoshuffle.addToAlbum") }
    override var activityTitle: String? { "Add to Album" }
    override var activityImage: UIImage? { UIImage(systemName: "rectangle.stack.badge.plus") }
    override func canPerform(withActivityItems activityItems: [Any]) -> Bool { true }

    override var activityViewController: UIViewController? {
        let picker = AlbumPickerView(assetID: assetID) { [weak self] in
            self?.activityDidFinish(true)
        }
        return UIHostingController(rootView: picker)
    }
}

/// Tap albums to add or remove the photo. Changes happen right away.
struct AlbumPickerView: View {
    let assetID: String
    let onDone: () -> Void

    @State private var albums: [AlbumInfo] = []
    @State private var inAlbum: Set<String> = []
    @State private var askingForName = false
    @State private var newName = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        newName = ""
                        askingForName = true
                    } label: {
                        Label("New album…", systemImage: "plus")
                    }
                }
                Section {
                    ForEach(albums) { album in
                        Button {
                            Task { await toggle(album) }
                        } label: {
                            HStack {
                                Text(album.title).foregroundStyle(.primary)
                                Spacer()
                                if inAlbum.contains(album.id) {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                } footer: {
                    if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Add to Album")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { onDone() }
                }
            }
            .alert("New album", isPresented: $askingForName) {
                TextField("Album name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Create") { Task { await createAlbum() } }
            }
            .onAppear(perform: reload)
        }
    }

    private func reload() {
        albums = PhotoLibrary.userAlbums()
        inAlbum = Set(albums.compactMap { info in
            guard let album = PhotoLibrary.album(info.id) else { return nil }
            return PhotoLibrary.contains(assetID, album: album) ? info.id : nil
        })
    }

    private func toggle(_ info: AlbumInfo) async {
        guard let album = PhotoLibrary.album(info.id) else { return }
        do {
            if inAlbum.contains(info.id) {
                try await PhotoLibrary.remove(assetID, from: album)
                inAlbum.remove(info.id)
            } else {
                try await PhotoLibrary.add(assetID, to: album)
                inAlbum.insert(info.id)
            }
            errorMessage = nil
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func createAlbum() async {
        let title = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        do {
            let album = try await PhotoLibrary.createAlbum(title: title)
            try await PhotoLibrary.add(assetID, to: album)
            reload()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
