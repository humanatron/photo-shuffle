import SwiftUI

/// Screen 2: choose which photos go into the shuffle.
struct RangeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var albums: [AlbumInfo] = []
    @State private var deleteAlbumID: String = ""

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                if model.authorization == .limited {
                    Section {
                        Text("You gave access to only some photos, so the shuffle only includes those. For the full library, allow full access in Settings.")
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                }

                Section {
                    Picker("Range", selection: $model.range.kind) {
                        ForEach(ShuffleRangeKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }

                    if model.range.kind == .custom {
                        DatePicker("From", selection: $model.range.customStart, displayedComponents: .date)
                        DatePicker("To", selection: $model.range.customEnd, displayedComponents: .date)
                    }

                    if model.range.kind == .album {
                        Picker("Album", selection: $model.range.albumID) {
                            Text("Choose…").tag(String?.none)
                            ForEach(albums) { album in
                                Text(album.title).tag(Optional(album.id))
                            }
                        }
                        .onChange(of: model.range.albumID) { _, newID in
                            model.range.albumTitle = albums.first { $0.id == newID }?.title
                        }
                    }

                    Button {
                        Task { await model.rebuild() }
                    } label: {
                        HStack {
                            Text(model.photoCount == 0 ? "Start shuffle" : "Reshuffle")
                            Spacer()
                            if model.isBuilding { ProgressView() }
                        }
                    }
                    .disabled(model.isBuilding || (model.range.kind == .album && model.range.albumID == nil))
                } header: {
                    Text("Shuffle these photos")
                } footer: {
                    Text("Photos only. Live Photos show as stills. Photos stored in iCloud are included; the app fetches small copies ahead of time.")
                }

                Section {
                    Picker("Delete puts photos in", selection: $deleteAlbumID) {
                        Text("“\(PhotoLibrary.toDeleteTitle)” (made by this app)").tag("")
                        ForEach(albums.filter { $0.title != PhotoLibrary.toDeleteTitle }) { album in
                            Text(album.title).tag(album.id)
                        }
                    }
                    .onChange(of: deleteAlbumID) { _, newID in
                        PhotoLibrary.setDeleteAlbum(id: newID.isEmpty ? nil : newID)
                    }
                } header: {
                    Text("Delete button")
                } footer: {
                    Text("The widget's Delete button never deletes anything. It moves the photo into this album so you can review it in the To delete tab. Pick your own album if you already have one for this.")
                }

                Section("Now shuffling") {
                    LabeledContent("Range", value: model.rangeSummary.isEmpty ? "Not started" : model.rangeSummary)
                    LabeledContent("Photos", value: model.photoCount.formatted())
                    if model.photoCount > 0 {
                        LabeledContent("Showing", value: "\(model.position) of \(model.photoCount)")
                    }
                    Toggle("Change photo every hour", isOn: Binding(
                        get: { model.autoAdvance },
                        set: { model.setAutoAdvance($0) }
                    ))
                }

                Section {
                    Text(model.testStatus ?? "Not run yet. Add the “Test: add to album” widget and tap its button.")
                        .font(.callout)
                } header: {
                    Text("Widget test result")
                } footer: {
                    Text("Proves the widget can change your photo library on its own. See the Widget tab.")
                }
            }
            .navigationTitle("Shuffle")
            .closeAppButton()
            .onAppear {
                albums = PhotoLibrary.userAlbums()
                deleteAlbumID = PhotoLibrary.customDeleteAlbumID ?? ""
            }
            .refreshable { model.refresh() }
        }
    }
}
