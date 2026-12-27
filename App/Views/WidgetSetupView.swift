import SwiftUI

/// Settings > Widget: how to set up the widget. Its buttons live in Edit Widget on the Home Screen,
/// so each widget can have its own.
struct WidgetSetupView: View {
    @State private var showTips = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Press and hold the widget on your Home Screen.", systemImage: "hand.tap")
                    Label("Tap Edit Widget.", systemImage: "slider.horizontal.3")
                    Label("Choose each button (an action or one of your albums), its colour, and how the photo looks.", systemImage: "square.grid.2x2")
                } header: {
                    Text("Change the widget's buttons")
                } footer: {
                    Text("Small widgets show buttons 1 and 2, Medium 1 to 4, Large all 6. Pick “None” to leave a spot empty. Each widget has its own buttons, so you can stack two with different albums.")
                }
                Section {
                    Button("How to use the widget") { showTips = true }
                }
            }
            .navigationTitle("Widget")
            .settingsDoneButton()
            .sheet(isPresented: $showTips) { TipsView() }
        }
    }
}
