import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("albumSetupDone", store: AppGroup.defaults) private var albumSetupDone = false

    var body: some View {
        @Bindable var model = model
        Group {
            if model.hasAnyAccess {
                TabView {
                    RangeView()
                        .tabItem { Label("Shuffle", systemImage: "shuffle") }
                    TipsView()
                        .tabItem { Label("Widget", systemImage: "square.grid.2x2") }
                }
                .sheet(isPresented: Binding(get: { !albumSetupDone && model.openedPhoto == nil },
                                            set: { if !$0 { albumSetupDone = true } })) {
                    AlbumSetupView { albumSetupDone = true }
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
