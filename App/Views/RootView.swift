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
    @State private var settingsTab = SettingsTab.photos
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
        .onChange(of: model.showWidgetSettings, initial: true) { _, show in
            guard show else { return }
            model.showWidgetSettings = false
            settingsTab = .widget
            showSettings = true
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            settingsTab = .photos
            // After changing the range or reshuffling, show the widget's current photo.
            model.openedPhoto = nil
            refresh = UUID()
        }) {
            SettingsView(tab: $settingsTab)
        }
    }
}

/// Everything that isn't the photo: what to shuffle, and widget tips.
enum SettingsTab: Hashable { case photos, widget, stats, help }

struct SettingsView: View {
    @Binding var tab: SettingsTab

    var body: some View {
        TabView(selection: $tab) {
            RangeView()
                .tabItem { Label("Photos", systemImage: "photo.stack") }
                .tag(SettingsTab.photos)
            WidgetSetupView()
                .tabItem { Label("Widget", systemImage: "square.grid.2x2") }
                .tag(SettingsTab.widget)
            StatsView()
                .tabItem { Label("Stats", systemImage: "chart.bar") }
                .tag(SettingsTab.stats)
            TipsView()
                .tabItem { Label("Help", systemImage: "questionmark.circle") }
                .tag(SettingsTab.help)
        }
    }
}
