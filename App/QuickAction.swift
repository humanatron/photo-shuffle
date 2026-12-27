import UIKit

/// "Widget settings" in the menu when you press and hold the app icon.
/// (iOS doesn't let apps add items to a widget's own press-and-hold menu.)
enum QuickAction {
    static let widgetSettingsType = "widgetSettings"
    static let notification = Notification.Name("QuickActionWidgetSettings")
    /// Set when the app was launched from the menu, before the UI was ready.
    static var pending = false

    static func install() {
        UIApplication.shared.shortcutItems = [
            UIApplicationShortcutItem(type: widgetSettingsType, localizedTitle: "Widget settings",
                                      localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "gearshape"))
        ]
    }

    static func handle(_ item: UIApplicationShortcutItem) {
        guard item.type == widgetSettingsType else { return }
        pending = true
        NotificationCenter.default.post(name: notification, object: nil)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        QuickAction.install()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { QuickAction.handle(item) }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = QuickActionSceneDelegate.self
        return config
    }
}

final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        QuickAction.handle(shortcutItem)
        completionHandler(true)
    }
}
