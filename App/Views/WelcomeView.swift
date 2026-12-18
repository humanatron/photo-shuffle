import SwiftUI

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "photo.stack")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text("Photo Shuffle")
                .font(.largeTitle.bold())
            VStack(alignment: .leading, spacing: 14) {
                Point(symbol: "shuffle", text: "A Home Screen widget shows your photos in a shuffled order.")
                Point(symbol: "hand.tap", text: "Sort each one from the widget: Next, Delete, Favourite or Add to album.")
                Point(symbol: "trash", text: "Delete only moves a photo to a “To delete” album. Nothing is gone until you review it here.")
                Point(symbol: "lock", text: "Choose “Allow Full Access”. With limited access the app can only see the few photos you pick, so the shuffle would be tiny.")
            }
            .padding(.horizontal)
            Spacer()
            if model.authorization == .denied || model.authorization == .restricted {
                Text("Photos access is turned off. Turn it on in Settings to use the app.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    Task { await model.requestAccess() }
                } label: {
                    Text("Allow access to Photos").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
        .padding()
    }
}

private struct Point: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .frame(width: 24)
                .foregroundStyle(.tint)
            Text(text)
        }
    }
}
