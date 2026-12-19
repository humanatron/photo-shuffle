import SwiftUI
import WidgetKit

/// Shown once after photo access: offers to make a "To delete" album for the widget.
struct AlbumSetupView: View {
    let onDone: () -> Void

    @State private var makeToDelete = true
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
                } footer: {
                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red)
                    } else {
                        Text("Albums only group photos. Nothing is moved or deleted. You can add your own albums as widget buttons any time.")
                    }
                }
            }
            .navigationTitle("Set up a To delete album")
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
            WidgetCenter.shared.reloadAllTimelines()
            onDone()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
