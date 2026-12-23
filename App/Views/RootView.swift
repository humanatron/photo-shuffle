import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("albumSetupDone", store: AppGroup.defaults) private var albumSetupDone = false

    var body: some View {
        if model.hasAnyAccess {
            MainPhotoScreen()
                .sheet(isPresented: Binding(get: { !albumSetupDone },
                                            set: { if !$0 { albumSetupDone = true } })) {
                    AlbumSetupView { albumSetupDone = true }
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
    @State private var offerSweep = false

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
        .alert("Clear out more screenshots?", isPresented: $offerSweep) {
            Button("Yes, play Screenshot Sweep") { model.showSweep = true }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("You just deleted a screenshot from the widget. Screenshot Sweep lets you go through the rest in 60 seconds.")
        }
        .task {
            checkSweepOffer()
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
                checkSweepOffer()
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

extension MainPhotoScreen {
    /// After a screenshot was deleted from the widget, ask once whether to play Screenshot Sweep.
    func checkSweepOffer() {
        guard AppGroup.defaults.bool(forKey: SharedKeys.suggestSweep) else { return }
        AppGroup.defaults.set(false, forKey: SharedKeys.suggestSweep)
        Task {
            // Let the photo screen settle first.
            try? await Task.sleep(for: .milliseconds(600))
            if !model.showSweep { offerSweep = true }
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
