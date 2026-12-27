import SwiftUI

/// Screen 4: how to add and set up the widget.
struct TipsView: View {
    var body: some View {
        NavigationStack {
            List {
                if TipJar.enabled { TipJarSection() }
                Section("Add the widget") {
                    Step(n: 1, text: "Touch and hold an empty spot on your Home Screen until the apps jiggle.")
                    Step(n: 2, text: "Tap Edit in the top corner, then Add Widget.")
                    Step(n: 3, text: "Search for Photo Shuffle and pick Small, Medium or Large.")
                }
                Section("Set its buttons") {
                    Step(n: 1, text: "Open Settings > Widget in this app. Shortcut: press and hold the Photo Shuffle app icon and tap Widget settings, or add a Settings button to the widget.")
                    Step(n: 2, text: "Choose what each button does: an action, or one of your albums. Small shows buttons 1 and 2, Medium 1 to 4, Large 1 to 6.")
                    Step(n: 3, text: "Every Photo Shuffle widget uses these settings.")
                }
                Section("What the buttons do") {
                    Row(symbol: "trash", text: "Delete adds the photo to the “To delete” album and shows the next one. When you're ready, open the app and tap “Review & empty”: Apple asks once for the whole batch.")
                    Row(symbol: "hand.tap", text: "Tap the photo to open it full size in Photo Shuffle. Pinch to zoom and swipe for other photos from that day. Tap the trash to select a photo for deleting (tap again to unselect), and Undo takes back your last step.")
                    Row(symbol: "heart", text: "Favourite toggles the heart in Photos.")
                    Row(symbol: "rectangle.stack.badge.plus", text: "An album button adds the photo to that album. Tap again to take it out.")
                    Row(symbol: "square.and.arrow.up", text: "Share opens the app with the photo ready to send.")
                    Row(symbol: "arrow.uturn.backward", text: "Undo reverses the last button you tapped.")
                    Row(symbol: "photo.on.rectangle", text: "Photos opens Apple's Photos app.")
                    Row(symbol: "arrow.up.forward.app", text: "App opens this photo in Photo Shuffle. The gear there has settings and these tips.")
                }
                Section {
                    Text("Choose the widget's buttons, colours and look in Settings > Widget. Pick “None” to leave a spot empty, or turn off “Show buttons on the photo” for just the photo and arrows.")
                    Text("Use the arrows in the bottom corners for the next or previous photo. To make a photo tap go to the next photo instead, turn off “Tap photo to open it in the app” in Settings > Widget.")
                    Text("Each button's icon and label can have its own colour, to tell albums apart: Settings > Widget.")
                    Text("To clear out photos: tap the “To delete” button on photos you don't want (the app offers to make this album when you first open it). Later, open that album in Photos, select all and delete. You can swap in any album of your own.")
                } header: {
                    Text("Tips")
                }
                Section {
                    Text("Tap the orange Screenshot Sweep button under the photo (or add a Sweep button to the widget) to play Screenshot Sweep: a 60-second run through your screenshots. Swipe left to delete, right to keep, and decide fast for a combo. Nothing is deleted until the end, when Apple asks once. Your totals are in Settings > Stats.")
                } header: {
                    Text("Screenshot Sweep")
                }
                Section {
                    Text("iOS doesn't let any app open a specific photo in Apple's Photos app. To find one: open the photo here, tap “i”, and tap the date to copy it. Then open Photos (the widget's Photos button works), tap Search and paste. The day shows under Collections, not Photos.")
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
            .navigationTitle("Help")
            .settingsDoneButton()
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
