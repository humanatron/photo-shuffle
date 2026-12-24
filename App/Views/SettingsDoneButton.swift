import SwiftUI
import UIKit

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
