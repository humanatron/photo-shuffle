import Photos
import SwiftUI
import WidgetKit

/// Screen 3: everything marked for deletion from the widget.
/// Tap a photo to keep it (takes it out of the album). Delete all shows one iOS confirmation.
struct ToDeleteView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var ids: [String] = []
    @State private var errorMessage: String?
    @State private var isWorking = false

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 2)]

    var body: some View {
        NavigationStack {
            Group {
                if ids.isEmpty {
                    ContentUnavailableView("Nothing to delete",
                                           systemImage: "checkmark.circle",
                                           description: Text("Photos you tap Delete on in the widget land here. You can also see them in the “To delete” album in Photos."))
                } else {
                    ScrollView {
                        Text("Tap a photo to keep it.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(ids, id: \.self) { id in
                                Button { Task { await keep(id) } } label: {
                                    AssetThumbnail(assetID: id)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Keep", systemImage: "arrow.uturn.backward") { Task { await keep(id) } }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(PhotoLibrary.existingToDeleteAlbum()?.localizedTitle ?? "To delete")
            .closeAppButton()
            .toolbar {
                if !ids.isEmpty {
                    ToolbarItem(placement: .bottomBar) {
                        Button(role: .destructive) {
                            Task { await deleteAll() }
                        } label: {
                            Text("Delete all \(ids.count)")
                                .bold()
                                .frame(maxWidth: .infinity)
                        }
                        .disabled(isWorking)
                    }
                }
            }
            .alert("Something went wrong", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear(perform: load)
            .onChange(of: scenePhase) { _, phase in if phase == .active { load() } }
            .refreshable { load() }
        }
    }

    private func load() {
        guard let album = PhotoLibrary.existingToDeleteAlbum() else { ids = []; return }
        ids = PhotoLibrary.assetIDs(in: album)
    }

    private func keep(_ id: String) async {
        guard let album = PhotoLibrary.existingToDeleteAlbum() else { return }
        do {
            try await PhotoLibrary.remove(id, from: album)
            withAnimation { ids.removeAll { $0 == id } }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteAll() async {
        guard let album = PhotoLibrary.existingToDeleteAlbum() else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            // iOS shows its own "Allow Photo Shuffle to delete N photos?" confirmation here.
            try await PhotoLibrary.deleteAllPhotos(in: album)
            load()
            WidgetCenter.shared.reloadAllTimelines()
        } catch let error as PHPhotosError where error.code == .userCancelled {
            // The user tapped Don't Allow. Nothing to do.
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
