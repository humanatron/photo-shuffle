import SwiftUI

/// "Show in Photos": Apple doesn't let apps open one photo in the Photos app, but on iOS 27
/// the Shortcuts action Open Photo can. The app puts the photo alone in the "Show in Photos"
/// album and runs the user's "Open in Photos" shortcut, which finds it there and opens it.
enum ShowInPhotos {
    static let shortcutName = "Open in Photos"
    private static let readyKey = "showInPhotosReady"

    static var isSetUp: Bool {
        get { AppGroup.defaults.bool(forKey: readyKey) }
        set { AppGroup.defaults.set(newValue, forKey: readyKey) }
    }

    static func run() {
        var components = URLComponents(string: "shortcuts://run-shortcut")!
        components.queryItems = [URLQueryItem(name: "name", value: shortcutName)]
        if let url = components.url { UIApplication.shared.open(url) }
    }
}

struct ShowInPhotosSetupView: View {
    let assetID: String
    let onReady: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var preparing = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Apple doesn't let apps jump to a photo in the Photos app, but a shortcut can. Make this one-time shortcut and “Show in Photos” will open the photo right in Photos.")
                }
                Section("Make the shortcut (about a minute)") {
                    SetupStep(n: 1, text: "Open the Shortcuts app, tap +, and name the shortcut “\(ShowInPhotos.shortcutName)” exactly.")
                    SetupStep(n: 2, text: "Add the action Find Photos. Tap Add Filter, then set it to: Album is “\(PhotoLibrary.finderTitle)”. (Tap “Prepare the album” below first so it's in the list.)")
                    SetupStep(n: 3, text: "Still in Find Photos, turn on Limit and set it to 1.")
                    SetupStep(n: 4, text: "Add the action Open Photo. Be careful: Shortcuts may suggest Quick Look instead. You want Open Photo from Photos.")
                    SetupStep(n: 5, text: "If Open Photo's Photo field is empty, press and hold it and choose Photos (the result of Find Photos).")
                    SetupStep(n: 6, text: "Tap Done. Come back here and tap “It's made, try it”.")
                }
                Section {
                    Button {
                        preparing = true
                        Task {
                            try? await PhotoLibrary.putInFinderAlbum(assetID)
                            preparing = false
                        }
                    } label: {
                        HStack {
                            Text("Prepare the album")
                            if preparing { Spacer(); ProgressView() }
                        }
                    }
                    Button("It's made, try it") {
                        ShowInPhotos.isSetUp = true
                        onReady()
                    }
                    .bold()
                } footer: {
                    Text("The “\(PhotoLibrary.finderTitle)” album only ever holds the photo you last showed. Needs iOS 27 or later.")
                }
            }
            .navigationTitle("Show in Photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not now") { dismiss() }
                }
            }
        }
    }
}

private struct SetupStep: View {
    let n: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(.tint, in: Circle())
            Text(text)
        }
        .padding(.vertical, 2)
    }
}
