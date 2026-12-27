import SwiftUI
import WidgetKit

@main
struct PhotoShuffleApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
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
                .onReceive(NotificationCenter.default.publisher(for: QuickAction.notification)) { _ in
                    QuickAction.pending = false
                    model.showWidgetSettings = true
                }
                .onAppear {
                    if QuickAction.pending { QuickAction.pending = false; model.showWidgetSettings = true }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.refresh() }
                    if phase == .background { WidgetCenter.shared.reloadAllTimelines() }
                }
        }
    }
}
