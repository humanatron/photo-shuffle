import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("albumSetupDone", store: AppGroup.defaults) private var albumSetupDone = false
    @AppStorage("widgetIntroDone", store: AppGroup.defaults) private var widgetIntroDone = false

    var body: some View {
        if model.hasAnyAccess {
            MainPhotoScreen()
                // First run, in one sheet: the To delete album, then how to add the widget and
                // set its buttons in Edit Widget.
                .sheet(isPresented: Binding(get: { !albumSetupDone || !widgetIntroDone },
                                            set: { if !$0 { albumSetupDone = true; widgetIntroDone = true } })) {
                    if !albumSetupDone {
                        AlbumSetupView { albumSetupDone = true }
                    } else {
                        WidgetIntroView { widgetIntroDone = true }
                    }
                }
        } else {
            WelcomeView()
        }
    }
}

/// The app's main page: the photo, full screen. Settings and tips live behind the gear.
struct MainPhotoScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSettings = false
    @State private var refresh = UUID()

    private var target: OpenedPhoto? {
        _ = refresh
        if let opened = model.openedPhoto { return opened }
        return ShuffleStore.load().currentID.map { OpenedPhoto(assetID: $0, share: false) }
    }

    var body: some View {
        Group {
            if let target {
                PhotoDetailView(assetID: target.assetID, startSharing: target.share, startDeleting: target.delete,
                                isMain: true, onSettings: { showSettings = true })
                    .id(model.openedPhoto?.id ?? target.assetID)
            } else {
                NavigationStack {
                    ContentUnavailableView {
                        Label("No photos yet", systemImage: "photo.on.rectangle")
                    } description: {
                        Text("Pick which photos to shuffle in Settings.")
                    } actions: {
                        Button("Open Settings") { showSettings = true }
                    }
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                showSettings = true
                            } label: {
                                Image(systemName: "gearshape")
                            }
                        }
                    }
                }
            }
        }
        .task {
            // Have the first Screenshot Sweep batch ready before the game is even opened.
            PhotoImages.prefetchShuffle()
            SweepImages.prefetch(SweepImages.order(), from: 0)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                // Next time the app opens from its icon, show the widget's current photo.
                if !showSettings { model.openedPhoto = nil }
            case .active:
                refresh = UUID()
                PhotoImages.prefetchShuffle()
            default:
                break
            }
        }
        .fullScreenCover(isPresented: Binding(get: { model.showSweep }, set: { model.showSweep = $0 })) {
            ScreenshotSweepView()
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            // After changing the range or reshuffling, show the widget's current photo.
            model.openedPhoto = nil
            refresh = UUID()
        }) {
            SettingsView()
        }
    }
}

/// Everything that isn't the photo: what to shuffle, and widget tips.
struct SettingsView: View {
    var body: some View {
        TabView {
            RangeView()
                .tabItem { Label("Photos", systemImage: "photo.stack") }
            WidgetSetupView()
                .tabItem { Label("Widget", systemImage: "square.grid.2x2") }
            StatsView()
                .tabItem { Label("Stats", systemImage: "chart.bar") }
            TipsView()
                .tabItem { Label("Help", systemImage: "questionmark.circle") }
        }
    }
}
