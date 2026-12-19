import SwiftUI
import UIKit

/// An X that sends the app to the background, back to the Home Screen.
/// iOS has no official "close app" call; this uses the same suspend action as swiping up.
struct CloseAppButton: View {
    var body: some View {
        Button {
            let selector = NSSelectorFromString("suspend")
            if UIApplication.shared.responds(to: selector) {
                UIApplication.shared.perform(selector)
            }
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.primary)
                .frame(width: 32, height: 32)
                .background(.fill.secondary, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close app")
    }
}

/// Closes the Settings sheet.
struct SettingsDoneButton: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }.bold()
            }
        }
    }
}

extension View {
    func settingsDoneButton() -> some View { modifier(SettingsDoneButton()) }
}

enum AppSuspender {
    /// Sends the app to the background, like swiping up.
    static func goHome() {
        let selector = NSSelectorFromString("suspend")
        if UIApplication.shared.responds(to: selector) {
            UIApplication.shared.perform(selector)
        }
    }
}
