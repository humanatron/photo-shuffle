import SwiftUI

/// Shown once to new users: how to add the widget and where its buttons are set (Edit Widget).
struct WidgetIntroView: View {
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    WidgetSketch()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    Text("Photo Shuffle lives on your Home Screen")
                        .font(.title2.bold())

                    IntroStep(n: 1, title: "Add the widget",
                              text: "Touch and hold an empty spot on your Home Screen, tap Edit, then Add Widget, and choose Photo Shuffle.")
                    IntroStep(n: 2, title: "Pick its buttons in Edit Widget",
                              text: "Touch and hold the widget and tap Edit Widget. Choose what each button does (Delete, Favourite, one of your albums and more) and give it a colour.")
                    IntroStep(n: 3, title: "Sort as you go",
                              text: "Tap a button to sort the photo, or tap the photo to open it here full screen.")

                    Text("You can find these steps again in Settings > Widget.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(24)
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    onDone()
                } label: {
                    Text("Got it")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
            }
        }
        .interactiveDismissDisabled()
    }
}

private struct IntroStep: View {
    let n: Int
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(n)")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(.tint, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary)
            }
        }
    }
}

/// A simple drawing of the widget with its press-and-hold menu.
private struct WidgetSketch: View {
    var body: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 26)
                .fill(LinearGradient(colors: [.orange.opacity(0.8), .pink.opacity(0.7), .purple.opacity(0.7)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 260, height: 124)
                .overlay(alignment: .bottom) {
                    HStack(spacing: 10) {
                        ForEach(["trash", "heart", "rectangle.stack.badge.plus", "square.and.arrow.up"], id: \.self) { symbol in
                            Image(systemName: symbol)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 32)
                                .background(.black.opacity(0.35), in: Capsule())
                        }
                    }
                    .padding(.bottom, 12)
                }
            Label("Edit Widget", systemImage: "slider.horizontal.3")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                .shadow(radius: 8, y: 3)
                .offset(x: 18, y: -18)
        }
        .padding(.top, 18)
        .accessibilityHidden(true)
    }
}
