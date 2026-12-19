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

extension View {
    /// Adds the close-app X to the top right of a tab's screen.
    func closeAppButton() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarTrailing) { CloseAppButton() }
        }
    }
}
