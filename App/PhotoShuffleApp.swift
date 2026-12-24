import SwiftUI
import WidgetKit

@main
struct PhotoShuffleApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if TipJar.enabled { TipJar.listenForTransactions() }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .onOpenURL { model.handle(url: $0) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.refresh() }
                    if phase == .background { WidgetCenter.shared.reloadAllTimelines() }
                }
        }
    }
}
