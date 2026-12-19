import SwiftUI
import Photos
import WidgetKit

/// The "To delete" album: look it over, tap any photo to keep it, then delete the rest with one confirmation.
struct ToDeleteReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var ids: [String] = []
    @State private var bytes: Int64 = 0
    @State private var isWorking = false
    @State private var result: String?
    @State private var errorMessage: String?

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 2)]

    var body: some View {
        NavigationStack {
            Group {
                if ids.isEmpty {
                    ContentUnavailableView {
                        Label(result == nil ? "Nothing to delete" : "All clear", systemImage: "trash")
                    } description: {
                        Text(result ?? "Tap Delete on the widget or the photo screen to add photos here.")
                    }
                } else {
                    ScrollView {
                        Text("Tap a photo to keep it (it leaves this album).")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 8)
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(ids, id: \.self) { id in
                                Button {
                                    Task { await keep(id) }
                                } label: {
                                    AssetThumbnail(assetID: id)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .safeAreaInset(edge: .bottom) {
                        VStack(spacing: 6) {
                            Button {
                                Task { await deleteAll() }
                            } label: {
                                Group {
                                    if isWorking { ProgressView() } else {
                                        Text("Delete all \(ids.count) (\(bytes.formatted(.byteCount(style: .file))))").bold()
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                            .disabled(isWorking)
                            Text("Apple asks you once. They stay in Recently Deleted for 30 days.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                        .background(.bar)
                    }
                }
            }
            .navigationTitle("To delete")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Something went wrong", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear(perform: reload)
        }
    }

    private func reload() {
        guard let album = PhotoLibrary.existingToDeleteAlbum() else { ids = []; bytes = 0; return }
        ids = PhotoLibrary.assetIDs(in: album)
        let assets = PHAssetFetch.assets(ids)
        bytes = assets.reduce(Int64(0)) { $0 + PhotoLibrary.fileSize($1) }
    }

    private func keep(_ id: String) async {
        guard let album = PhotoLibrary.existingToDeleteAlbum() else { return }
        do {
            try await PhotoLibrary.remove(id, from: album)
            reload()
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteAll() async {
        isWorking = true
        defer { isWorking = false }
        let count = ids.count
        do {
            let freed = try await PhotoLibrary.delete(ids)
            let gone = Set(ids)
            ShuffleStore.update { state in gone.forEach { state.remove(id: $0) } }
            WidgetCenter.shared.reloadAllTimelines()
            result = "Deleted \(count) photos and cleared \(freed.formatted(.byteCount(style: .file)))."
            reload()
        } catch {
            if (error as NSError).code != 3072 { errorMessage = error.localizedDescription }
        }
    }
}


enum PHAssetFetch {
    static func assets(_ ids: [String]) -> [PHAsset] {
        var list: [PHAsset] = []
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { asset, _, _ in list.append(asset) }
        return list
    }
}
