import SwiftUI

/// Screen 4: how to add and set up the widget.
struct TipsView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Add the widget") {
                    Step(n: 1, text: "Touch and hold an empty spot on your Home Screen until the apps jiggle.")
                    Step(n: 2, text: "Tap Edit in the top corner, then Add Widget.")
                    Step(n: 3, text: "Search for Photo Shuffle and pick Small, Medium or Large.")
                }
                Section("Set its album and buttons") {
                    Step(n: 1, text: "Touch and hold the widget and choose Edit Widget.")
                    Step(n: 2, text: "Choose what each button does: an action, or one of your albums. Small shows buttons 1 and 2, Medium 1 to 4, Large 1 to 6.")
                    Step(n: 3, text: "Each widget has its own buttons, so you can stack two with different albums.")
                }
                Section("What the buttons do") {
                    Row(symbol: "hand.tap", text: "Tap the photo for the next one.")
                    Row(symbol: "trash", text: "Delete moves it to the “To delete” album and shows the next one. Review it in the To delete tab.")
                    Row(symbol: "heart", text: "Favourite toggles the heart in Photos.")
                    Row(symbol: "rectangle.stack.badge.plus", text: "An album button adds the photo to that album. Tap again to take it out.")
                    Row(symbol: "square.and.arrow.up", text: "Share opens the app with the photo ready to send.")
                    Row(symbol: "arrow.uturn.backward", text: "Undo reverses the last button you tapped.")
                    Row(symbol: "photo.on.rectangle", text: "Photos opens Apple's Photos app.")
                    Row(symbol: "arrow.up.forward.app", text: "App opens this photo in Photo Shuffle.")
                }
                Section {
                    Text("Tap the photo or the small arrow in the bottom right for the next photo, and the arrow in the bottom left to go back.")
                    Text("Each button's icon and label can have its own colour, to tell albums apart: Edit Widget, then “Button colour”.")
                    Text("The Delete button moves photos into an album for review, never deletes them. Choose which album in the Shuffle tab.")
                } header: {
                    Text("Tips")
                }
                Section {
                    Text("iOS doesn't let any app open a specific photo inside Apple's Photos app, and Share can't either. To find one: tap App on the widget to open the photo here, then tap the magnifying glass. It copies the photo's file name (like “IMG_4821”) and opens Photos. Tap Search, then paste. The “i” button shows everything the app can read about the photo; tap any line to copy it.")
                } header: {
                    Text("Finding a photo in Apple Photos")
                }
                Section {
                    Text("Add the “Test: add to album” widget (Small) and tap its button. Then check the “Shuffle test” album in Photos. The widget and the Shuffle tab show whether it worked and whether it ran inside the widget.")
                } header: {
                    Text("First test")
                } footer: {
                    Text("Buttons don't work while the iPhone is locked. iOS asks you to unlock first.")
                }
            }
            .navigationTitle("Widget")
            .closeAppButton()
        }
    }
}

private struct Step: View {
    let n: Int
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").bold().foregroundStyle(.tint).frame(width: 20)
            Text(text)
        }
    }
}

private struct Row: View {
    let symbol: String
    let text: String
    var body: some View {
        Label(text, systemImage: symbol)
    }
}
