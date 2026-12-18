import AppIntents
import SwiftUI
import WidgetKit

// Build step 1 from the plan: a one-button widget that proves the widget itself can change
// the photo library. Tap the button, then check that the photo appears in the "Shuffle test"
// album in Apple's Photos app, and read the line on the widget: it says whether it worked,
// whether iOS asked for permission, and whether the code ran in the widget or the app.

struct TestEntry: TimelineEntry {
    let date: Date
    var assetID: String?
    var image: UIImage?
    var status: String
}

struct TestProvider: TimelineProvider {
    func placeholder(in context: Context) -> TestEntry {
        TestEntry(date: Date(), status: "Tap to test")
    }

    func getSnapshot(in context: Context, completion: @escaping (TestEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TestEntry>) -> Void) {
        completion(Timeline(entries: [makeEntry()], policy: .never))
    }

    private func makeEntry() -> TestEntry {
        guard PhotoLibrary.hasFullAccess else {
            return TestEntry(date: Date(), status: "Open the app and allow full Photos access first")
        }
        let id = ShuffleStore.load().currentID ?? PhotoLibrary.newestPhotoID()
        let image = id.flatMap { ThumbnailCache.image(for: $0) }
        let status = AppGroup.defaults.string(forKey: SharedKeys.testStatus) ?? "Not tested yet"
        return TestEntry(date: Date(), assetID: id, image: image, status: status)
    }
}

struct TestAlbumWidgetView: View {
    let entry: TestEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer()
            Text(entry.status)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(3)
                .padding(4)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 6))
            if let id = entry.assetID {
                Button(intent: TestAddToAlbumIntent(assetID: id)) {
                    Label("Add to test album", systemImage: "rectangle.stack.badge.plus")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(8)
        .containerBackground(for: .widget) {
            PhotoView(image: entry.image)
        }
    }
}

struct TestAlbumWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.test, provider: TestProvider()) { entry in
            TestAlbumWidgetView(entry: entry)
        }
        .configurationDisplayName("Test: add to album")
        .description("Build step 1. Proves the widget can add a photo to an album on its own.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}
