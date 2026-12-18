import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            if model.hasAnyAccess {
                TabView {
                    RangeView()
                        .tabItem { Label("Shuffle", systemImage: "shuffle") }
                    ToDeleteView()
                        .tabItem { Label("To delete", systemImage: "trash") }
                    TipsView()
                        .tabItem { Label("Widget", systemImage: "square.grid.2x2") }
                }
            } else {
                WelcomeView()
            }
        }
        .sheet(item: $model.openedPhoto) { opened in
            PhotoDetailView(assetID: opened.assetID, startSharing: opened.share)
        }
    }
}
