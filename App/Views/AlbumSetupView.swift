import SwiftUI
import WidgetKit

/// Shown once after photo access: offers to make the two albums the widget works best with.
struct AlbumSetupView: View {
    let onDone: () -> Void

    @State private var makeToDelete = true
    @State private var makeFinder = true
    @State private var isWorking = false
    @State private var errorMessage: String?
    private let hasToDelete = PhotoLibrary.existingToDeleteAlbum() != nil

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: $makeToDelete) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("“\(PhotoLibrary.toDeleteTitle)”")
                            Text(hasToDelete
                                 ? "You already have one. The widget will use it."
                                 : "Tap its widget button on photos you don't want, then delete them all at once in Photos.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(hasToDelete)
                    Toggle(isOn: $makeFinder) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("“\(PhotoLibrary.finderTitle)”")
                            Text("Find in Photos puts the photo here so you can open it in Apple's Photos app. It only ever holds one photo.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red)
                    } else {
                        Text("Albums only group photos. Nothing is moved or deleted. You can add your own albums as widget buttons any time.")
                    }
                }
            }
            .navigationTitle("Set up albums")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button {
                        Task { await create() }
                    } label: {
                        Group {
                            if isWorking { ProgressView() } else { Text("Continue").bold() }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isWorking)
                    Button("Not now") { onDone() }
                        .disabled(isWorking)
                }
                .padding()
            }
            .interactiveDismissDisabled()
        }
    }

    private func create() async {
        isWorking = true
        defer { isWorking = false }
        do {
            if makeToDelete || hasToDelete { _ = try await PhotoLibrary.toDeleteAlbum() }
            if makeFinder {
                _ = try await PhotoLibrary.findOrCreateAlbum(title: PhotoLibrary.finderTitle, key: SharedKeys.finderAlbumID)
            }
            WidgetCenter.shared.reloadAllTimelines()
            onDone()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
