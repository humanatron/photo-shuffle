import SwiftUI
import Photos
import WidgetKit

/// Screenshot Sweep: a 60-second speed run through your screenshots.
/// Swipe left (or tap Delete) to bin one, right (or Keep) to keep it. Fast decisions build a combo.
/// When time's up, everything binned is deleted with one confirmation from Apple.
struct ScreenshotSweepView: View {
    @Environment(\.dismiss) private var dismiss

    enum Phase { case ready, playing, results, finished }
    private struct Decision { let id: String; let deleted: Bool; let points: Int; let comboBefore: Int }

    static let roundSeconds = 60

    @State private var phase: Phase = .ready
    @State private var ids: [String] = []
    @State private var index = 0
    @State private var decisions: [Decision] = []
    @State private var score = 0
    @State private var combo = 1
    @State private var lastDecision = Date()
    @State private var timeLeft = Self.roundSeconds
    @State private var drag: CGSize = .zero
    @State private var isDeleting = false
    @State private var freedBytes: Int64 = 0
    @State private var pendingBytes: Int64 = 0
    @State private var newBest = false
    @State private var cancelled = false
    @State private var haptic = 0
    /// The card whose picture has shown up. The clock only runs while you can see the screenshot.
    @State private var readyID: String?
    /// Screenshots taken back out of the delete pile on the review grid.
    @State private var rescued: Set<String> = []
    /// A quick red or green wash after each decision.
    @State private var flash: Color?

    private var binned: [String] { decisions.filter(\.deleted).map(\.id) }
    /// What will actually be deleted: everything binned, minus any rescued on the review grid.
    private var toDelete: [String] { binned.filter { !rescued.contains($0) } }
    private var current: String? { ids.indices.contains(index) ? ids[index] : nil }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                switch phase {
                case .ready: readyView
                case .playing: playingView
                case .results, .finished: resultsView
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .disabled(isDeleting)
                }
            }
            .navigationTitle("Screenshot Sweep")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .sensoryFeedback(.impact(weight: .light), trigger: haptic)
        }
        .onAppear {
            ids = SweepImages.order()
            // Start downloading the first batch while you read the rules.
            SweepImages.prefetch(ids, from: 0)
        }
    }

    // MARK: Ready

    private var readyView: some View {
        VStack(spacing: 24) {
            Image(systemName: "timer")
                .font(.system(size: 60, weight: .semibold))
                .foregroundStyle(.orange)
            Text("\(ids.count.formatted()) screenshots")
                .font(.title.bold())
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 10) {
                rule("shuffle", "Screenshots come in random order")
                rule("arrow.left", "Swipe left to delete: 10 points")
                rule("arrow.right", "Swipe right to keep: 1 point")
                rule("bolt.fill", "Decide within 1.5 seconds to build a combo, up to x5")
                rule("checkmark.shield", "Nothing is deleted until the end, when Apple asks you once")
            }
            .foregroundStyle(.white.opacity(0.85))
            if Stats.sweepBest > 0 {
                Text("Best score: \(Stats.sweepBest.formatted())")
                    .foregroundStyle(.secondary)
            }
            Button {
                start()
            } label: {
                Text("Start \(Self.roundSeconds)-second run")
                    .bold()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .disabled(ids.isEmpty)
        }
        .padding(28)
    }

    private func rule(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).frame(width: 22)
            Text(text)
        }
    }

    // MARK: Playing

    private var playingView: some View {
        VStack(spacing: 14) {
            HStack {
                Label("\(timeLeft)s", systemImage: "timer")
                    .foregroundStyle(timeLeft <= 10 ? .red : .white)
                Spacer()
                if combo > 1 {
                    Text("x\(combo)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(.orange)
                }
                Spacer()
                Text("\(score.formatted()) pts")
            }
            .font(.title3.bold().monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal)

            ZStack {
                if let next = ids.indices.contains(index + 1) ? ids[index + 1] : nil {
                    SweepCard(assetID: next).scaleEffect(0.94).opacity(0.5)
                }
                if let current {
                    SweepCard(assetID: current) { readyID = $0 }
                        .overlay {
                            // The card turns red as you drag left, green as you drag right.
                            let strength = min(abs(drag.width) / 120, 1)
                            let color: Color = drag.width < 0 ? .red : .green
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(color.opacity(0.35 * strength))
                                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(color.opacity(strength), lineWidth: 6))
                                .allowsHitTesting(false)
                        }
                        .overlay { stamp("DELETE", .red, visible: drag.width < -40) }
                        .overlay { stamp("KEEP", .green, visible: drag.width > 40) }
                        .offset(x: drag.width, y: drag.height * 0.2)
                        .rotationEffect(.degrees(Double(drag.width) / 25))
                        .gesture(
                            DragGesture()
                                .onChanged { drag = $0.translation }
                                .onEnded { value in
                                    if value.translation.width < -100 { decide(delete: true) }
                                    else if value.translation.width > 100 { decide(delete: false) }
                                    else { withAnimation(.spring) { drag = .zero } }
                                }
                        )
                        .id(current)
                }
            }
            .frame(maxHeight: .infinity)
            .padding(.horizontal, 34)
            // Always-visible hints: left edge is delete, right edge is keep.
            .overlay(alignment: .leading) { edgeHint("DELETE", "arrow.left", .red, active: drag.width < -40) }
            .overlay(alignment: .trailing) { edgeHint("KEEP", "arrow.right", .green, active: drag.width > 40) }

            HStack(spacing: 16) {
                Button { undo() } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .frame(width: 54, height: 54)
                }
                .buttonStyle(.bordered)
                .disabled(decisions.isEmpty)
                Button { decide(delete: true) } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "trash.fill").font(.title2)
                        Text("Delete").font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(.borderedProminent).tint(.red)
                Button { decide(delete: false) } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "checkmark.circle.fill").font(.title2)
                        Text("Keep").font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(.borderedProminent).tint(.green)
            }
            .padding(.horizontal)

            Text("\(binned.count) to delete · \(index) of \(ids.count)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical)
        .background {
            (flash ?? .clear).opacity(0.25).ignoresSafeArea().animation(.easeOut(duration: 0.25), value: flash)
        }
        .onChange(of: index, initial: true) { _, newIndex in SweepImages.prefetch(ids, from: newIndex) }
        .task {
            while phase == .playing && timeLeft > 0 {
                try? await Task.sleep(for: .seconds(1))
                // Don't count time spent waiting for a screenshot to download from iCloud.
                if phase == .playing && readyID == current { timeLeft -= 1 }
            }
            if phase == .playing { finishRound() }
        }
    }

    private func edgeHint(_ text: String, _ symbol: String, _ color: Color, active: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.headline)
            Text(text)
                .font(.caption.bold())
                .fixedSize()
                .rotationEffect(.degrees(text == "KEEP" ? 90 : -90))
                .frame(width: 20, height: 60)
        }
        .foregroundStyle(color.opacity(active ? 1 : 0.55))
        .frame(width: 30)
        .scaleEffect(active ? 1.2 : 1)
        .animation(.snappy, value: active)
        .allowsHitTesting(false)
    }

    private func stamp(_ text: String, _ color: Color, visible: Bool) -> some View {
        Text(text)
            .font(.system(size: 40, weight: .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 6)
            .background(color, in: RoundedRectangle(cornerRadius: 12))
            .rotationEffect(.degrees(text == "KEEP" ? 10 : -10))
            .opacity(visible ? 1 : 0)
            .allowsHitTesting(false)
    }

    // MARK: Results

    private var resultsView: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text(phase == .finished ? (cancelled ? "Nothing deleted" : "Swept!") : "Time!")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                if newBest {
                    Label("New best score", systemImage: "trophy.fill")
                        .font(.headline)
                        .foregroundStyle(.yellow)
                }
                VStack(spacing: 10) {
                    statRow("Score", score.formatted())
                    statRow("Screenshots looked at", decisions.count.formatted())
                    statRow(phase == .finished ? "Deleted" : "To delete", toDelete.count.formatted())
                    statRow(phase == .finished ? "Storage cleared" : "Storage to clear",
                            (phase == .finished ? freedBytes : pendingBytes).formatted(.byteCount(style: .file)))
                }
                .padding()
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))

                if phase == .results && !binned.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Check before deleting. Tap any screenshot to keep it.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.8))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 6)], spacing: 6) {
                            ForEach(binned, id: \.self) { id in
                                let kept = rescued.contains(id)
                                Button {
                                    if kept { rescued.remove(id) } else { rescued.insert(id) }
                                    recalcPendingBytes()
                                } label: {
                                    AssetThumbnail(assetID: id)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .stroke(kept ? Color.green : Color.red, lineWidth: 3)
                                        }
                                        .overlay(alignment: .topTrailing) {
                                            Image(systemName: kept ? "checkmark.circle.fill" : "trash.circle.fill")
                                                .font(.title3)
                                                .foregroundStyle(.white, kept ? Color.green : Color.red)
                                                .padding(4)
                                        }
                                        .opacity(kept ? 0.6 : 1)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if phase == .results {
                    if toDelete.isEmpty {
                        Button("Done") { saveScore(); phase = .finished }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button {
                            Task { await deleteBinned() }
                        } label: {
                            Group {
                                if isDeleting { ProgressView() } else { Text("Delete \(toDelete.count) screenshots").bold() }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .disabled(isDeleting)
                        Text("Apple asks you to confirm. They stay in Recently Deleted for 30 days.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                } else {
                    HStack {
                        Button("Play again") { restart() }
                            .buttonStyle(.bordered)
                        Button("Done") { dismiss() }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                    }
                }
            }
            .padding(24)
        }
    }

    private func recalcPendingBytes() {
        var bytes: Int64 = 0
        PHAsset.fetchAssets(withLocalIdentifiers: toDelete, options: nil)
            .enumerateObjects { asset, _, _ in bytes += PhotoLibrary.fileSize(asset) }
        pendingBytes = bytes
    }

    private func statRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.white.opacity(0.75))
            Spacer()
            Text(value).bold().monospacedDigit().foregroundStyle(.white)
        }
    }

    // MARK: Game logic

    private func start() {
        ids = SweepImages.order()
        readyID = nil
        index = 0
        decisions = []
        score = 0
        combo = 1
        timeLeft = Self.roundSeconds
        lastDecision = Date()
        newBest = false
        cancelled = false
        rescued = []
        freedBytes = 0
        phase = .playing
    }

    private func restart() {
        phase = .ready
        ids = SweepImages.order()
        SweepImages.prefetch(ids, from: 0)
    }

    private func decide(delete: Bool) {
        guard phase == .playing, let id = current else { return }
        let now = Date()
        let comboBefore = combo
        combo = now.timeIntervalSince(lastDecision) <= 1.5 ? min(combo + 1, 5) : 1
        lastDecision = now
        let points = (delete ? 10 : 1) * combo
        score += points
        decisions.append(Decision(id: id, deleted: delete, points: points, comboBefore: comboBefore))
        haptic += 1
        drag = .zero
        flash = delete ? .red : .green
        Task {
            try? await Task.sleep(for: .milliseconds(180))
            flash = nil
        }
        index += 1
        if index >= ids.count { finishRound() }
    }

    private func undo() {
        guard let last = decisions.popLast() else { return }
        score -= last.points
        combo = last.comboBefore
        index = max(index - 1, 0)
        drag = .zero
    }

    private func finishRound() {
        SweepImages.markSeen(decisions.filter { !$0.deleted }.map(\.id))
        let selected = binned
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: selected, options: nil)
        var bytes: Int64 = 0
        assets.enumerateObjects { asset, _, _ in bytes += PhotoLibrary.fileSize(asset) }
        pendingBytes = bytes
        phase = .results
    }

    private func saveScore() {
        let used = Double(Self.roundSeconds - timeLeft)
        let perPhoto = decisions.isEmpty ? nil : used / Double(decisions.count)
        newBest = Stats.addSweep(score: score, secondsPerPhoto: perPhoto)
    }

    private func deleteBinned() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            SweepImages.markSeen(Array(rescued))
            freedBytes = try await PhotoLibrary.delete(toDelete)
            let gone = Set(toDelete)
            ShuffleStore.update { state in gone.forEach { state.remove(id: $0) } }
            WidgetCenter.shared.reloadAllTimelines()
            saveScore()
            cancelled = false
        } catch {
            // Tapping Don't Allow: the score doesn't count, and nothing changes.
            cancelled = true
        }
        phase = .finished
    }
}

/// Loads game pictures quickly: a fast preview first, then the sharp version,
/// and fetches the next few ahead of time.
enum SweepImages {
    static let manager = PHCachingImageManager()
    static let size = CGSize(width: 900, height: 1800)

    static var options: PHImageRequestOptions {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        return options
    }

    private static var cachedIDs: [String] = []
    private static var shuffled: [String] = []

    /// Screenshots in a random order that stays the same while the app is open (so preloading
    /// matches what you see). Ones you already sorted move to the back, so each round starts fresh.
    static func order() -> [String] {
        let current = PhotoLibrary.screenshotIDs()
        let existing = Set(current)
        var list = shuffled.filter { existing.contains($0) }
        let known = Set(list)
        var new = current.filter { !known.contains($0) }
        new.shuffle()
        list.insert(contentsOf: new, at: 0)
        shuffled = list
        return list
    }

    /// Moves screenshots you've already decided on to the back of the line.
    static func markSeen(_ ids: [String]) {
        let seen = Set(ids)
        shuffled = shuffled.filter { !seen.contains($0) } + shuffled.filter { seen.contains($0) }
    }

    static func prefetch(_ ids: [String], from index: Int) {
        let upcoming = Array(ids.dropFirst(index).prefix(25))
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: upcoming, options: nil)
        var list: [PHAsset] = []
        assets.enumerateObjects { asset, _, _ in list.append(asset) }
        manager.startCachingImages(for: list, targetSize: size, contentMode: .aspectFit, options: options)
        cachedIDs = upcoming
    }
}

/// One screenshot in the game.
private struct SweepCard: View {
    let assetID: String
    var onReady: ((String) -> Void)? = nil
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.06))
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .padding(6)
            } else {
                ProgressView().tint(.white)
            }
        }
        .onAppear(perform: load)
        .onChange(of: assetID) { _, _ in load() }
    }

    private func load() {
        image = nil
        guard let asset = PhotoLibrary.asset(assetID) else { return }
        let id = assetID
        SweepImages.manager.requestImage(for: asset, targetSize: SweepImages.size, contentMode: .aspectFit,
                                         options: SweepImages.options) { picture, _ in
            guard let picture else { return }
            DispatchQueue.main.async {
                guard id == assetID else { return }
                image = picture
                onReady?(id)
            }
        }
    }
}
