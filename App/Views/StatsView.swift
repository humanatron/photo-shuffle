import SwiftUI

/// Settings > Stats: what you've done with Photo Shuffle.
struct StatsView: View {
    @State private var showSweep = false
    @State private var showReview = false
    @State private var screenshots = 0
    @State private var refresh = UUID()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        showSweep = true
                    } label: {
                        Label("Play Screenshot Sweep", systemImage: "timer")
                    }
                    LabeledContent("Screenshots left", value: screenshots.formatted())
                    LabeledContent("Best score", value: Stats.sweepBest.formatted())
                    LabeledContent("Rounds played", value: Stats.sweepRounds.formatted())
                    if Stats.sweepFastestPerPhoto > 0 {
                        LabeledContent("Fastest pace", value: String(format: "%.1f s per screenshot", Stats.sweepFastestPerPhoto))
                    }
                } header: {
                    Text("Screenshot Sweep")
                }
                Section {
                    Button {
                        showReview = true
                    } label: {
                        Label("Review & empty To delete", systemImage: "trash")
                    }
                }
                Section("All time") {
                    LabeledContent("Photos seen in the widget", value: Stats.photosSeen.formatted())
                    LabeledContent("Photos deleted", value: Stats.photosDeleted.formatted())
                    LabeledContent("Storage cleared", value: Stats.bytesFreed.formatted(.byteCount(style: .file)))
                }
            }
            .id(refresh)
            .navigationTitle("Stats")
            .settingsDoneButton()
            .onAppear { screenshots = PhotoLibrary.screenshotIDs().count }
            .sheet(isPresented: $showReview, onDismiss: { refresh = UUID() }) {
                ToDeleteReviewView()
            }
            .fullScreenCover(isPresented: $showSweep, onDismiss: {
                screenshots = PhotoLibrary.screenshotIDs().count
                refresh = UUID()
            }) {
                ScreenshotSweepView()
            }
        }
    }
}
