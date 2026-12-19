import SwiftUI
import Photos
import CoreImage
import ImageIO
import WidgetKit

/// A simple crop and rotate editor. Saves back into the Photos library as an edit,
/// so Photos can always revert it to the original.
struct CropRotateView: View {
    let assetID: String
    let onFinish: (Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var original: UIImage?
    @State private var quarterTurns = 0          // clockwise turns of 90°
    @State private var crop = CGRect(x: 0, y: 0, width: 1, height: 1)   // 0...1, top-left origin, after rotation
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var preview: UIImage? { original.map { $0.rotatedQuarterTurns(quarterTurns) } }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ZStack {
                    Color.black
                    if let preview {
                        let fitted = fittedSize(preview.size, in: CGSize(width: geo.size.width - 32, height: geo.size.height - 32))
                        ZStack {
                            Image(uiImage: preview).resizable()
                            CropOverlay(rect: $crop, size: fitted)
                        }
                        .frame(width: fitted.width, height: fitted.height)
                    } else {
                        ProgressView().tint(.white)
                    }
                }
            }
            .ignoresSafeArea(edges: .horizontal)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { onFinish(false); dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save") { Task { await save() } }
                            .bold()
                            .disabled(original == nil || (quarterTurns % 4 == 0 && crop == CGRect(x: 0, y: 0, width: 1, height: 1)))
                    }
                }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        quarterTurns = (quarterTurns + 3) % 4
                        crop = CGRect(x: 0, y: 0, width: 1, height: 1)
                    } label: {
                        Label("Rotate left", systemImage: "rotate.left")
                    }
                    Spacer()
                    Button("Reset") {
                        quarterTurns = 0
                        crop = CGRect(x: 0, y: 0, width: 1, height: 1)
                    }
                    Spacer()
                    Button {
                        quarterTurns = (quarterTurns + 1) % 4
                        crop = CGRect(x: 0, y: 0, width: 1, height: 1)
                    } label: {
                        Label("Rotate right", systemImage: "rotate.right")
                    }
                }
            }
            .toolbarBackground(.visible, for: .bottomBar)
            .navigationTitle("Crop & rotate")
            .navigationBarTitleDisplayMode(.inline)
            .alert("Couldn't save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .task {
                original = await AssetImageLoader.image(for: assetID, targetSize: CGSize(width: 1600, height: 1600))
            }
        }
    }

    private func fittedSize(_ image: CGSize, in box: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, box.width > 0, box.height > 0 else { return .zero }
        let scale = min(box.width / image.width, box.height / image.height)
        return CGSize(width: image.width * scale, height: image.height * scale)
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await PhotoEditor.apply(assetID: assetID, quarterTurns: quarterTurns, crop: crop)
            WidgetCenter.shared.reloadAllTimelines()
            onFinish(true)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// The crop box: drag a corner to resize, drag inside to move.
struct CropOverlay: View {
    @Binding var rect: CGRect
    let size: CGSize

    @State private var startRect: CGRect?
    private let minSide: CGFloat = 0.1

    private enum Corner: CaseIterable { case topLeft, topRight, bottomLeft, bottomRight }

    var body: some View {
        let box = CGRect(x: rect.minX * size.width, y: rect.minY * size.height,
                         width: rect.width * size.width, height: rect.height * size.height)
        ZStack(alignment: .topLeading) {
            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addRect(box)
            }
            .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
            .allowsHitTesting(false)

            Rectangle()
                .fill(Color.white.opacity(0.001))
                .overlay(Rectangle().stroke(Color.white, lineWidth: 2))
                .frame(width: box.width, height: box.height)
                .offset(x: box.minX, y: box.minY)
                .gesture(moveGesture)

            ForEach(Corner.allCases, id: \.self) { corner in
                Circle()
                    .fill(Color.white)
                    .frame(width: 22, height: 22)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .position(point(for: corner, in: box))
                    .gesture(resizeGesture(corner))
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func point(for corner: Corner, in box: CGRect) -> CGPoint {
        switch corner {
        case .topLeft: return CGPoint(x: box.minX, y: box.minY)
        case .topRight: return CGPoint(x: box.maxX, y: box.minY)
        case .bottomLeft: return CGPoint(x: box.minX, y: box.maxY)
        case .bottomRight: return CGPoint(x: box.maxX, y: box.maxY)
        }
    }

    private var moveGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                let start = startRect ?? rect
                if startRect == nil { startRect = rect }
                let dx = value.translation.width / max(size.width, 1)
                let dy = value.translation.height / max(size.height, 1)
                let x = min(max(start.minX + dx, 0), 1 - start.width)
                let y = min(max(start.minY + dy, 0), 1 - start.height)
                rect = CGRect(x: x, y: y, width: start.width, height: start.height)
            }
            .onEnded { _ in startRect = nil }
    }

    private func resizeGesture(_ corner: Corner) -> some Gesture {
        DragGesture()
            .onChanged { value in
                let start = startRect ?? rect
                if startRect == nil { startRect = rect }
                let dx = value.translation.width / max(size.width, 1)
                let dy = value.translation.height / max(size.height, 1)
                var minX = start.minX, minY = start.minY, maxX = start.maxX, maxY = start.maxY
                switch corner {
                case .topLeft:
                    minX = min(max(start.minX + dx, 0), maxX - minSide)
                    minY = min(max(start.minY + dy, 0), maxY - minSide)
                case .topRight:
                    maxX = max(min(start.maxX + dx, 1), minX + minSide)
                    minY = min(max(start.minY + dy, 0), maxY - minSide)
                case .bottomLeft:
                    minX = min(max(start.minX + dx, 0), maxX - minSide)
                    maxY = max(min(start.maxY + dy, 1), minY + minSide)
                case .bottomRight:
                    maxX = max(min(start.maxX + dx, 1), minX + minSide)
                    maxY = max(min(start.maxY + dy, 1), minY + minSide)
                }
                rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
            }
            .onEnded { _ in startRect = nil }
    }
}

extension UIImage {
    /// The image turned clockwise by 90° steps.
    func rotatedQuarterTurns(_ turns: Int) -> UIImage {
        let t = ((turns % 4) + 4) % 4
        guard t != 0 else { return self }
        let newSize = t % 2 == 1 ? CGSize(width: size.height, height: size.width) : size
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: newSize, format: format).image { context in
            let cg = context.cgContext
            cg.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            cg.rotate(by: CGFloat(t) * .pi / 2)
            draw(in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        }
    }
}

/// Writes a crop/rotate edit into the Photos library.
enum PhotoEditor {
    enum EditError: LocalizedError {
        case noInput, render
        var errorDescription: String? {
            switch self {
            case .noInput: return "Couldn't open the photo for editing."
            case .render: return "Couldn't make the edited photo."
            }
        }
    }

    static func apply(assetID: String, quarterTurns: Int, crop: CGRect) async throws {
        guard let asset = PhotoLibrary.asset(assetID) else { throw PhotoLibraryError.photoMissing }
        let options = PHContentEditingInputRequestOptions()
        options.isNetworkAccessAllowed = true
        options.canHandleAdjustmentData = { _ in false }
        let input: PHContentEditingInput = try await withCheckedThrowingContinuation { continuation in
            asset.requestContentEditingInput(with: options) { input, _ in
                if let input { continuation.resume(returning: input) } else { continuation.resume(throwing: EditError.noInput) }
            }
        }
        guard let url = input.fullSizeImageURL, var image = CIImage(contentsOf: url) else { throw EditError.noInput }
        image = image.oriented(forExifOrientation: input.fullSizeImageOrientation)

        let turns = ((quarterTurns % 4) + 4) % 4
        switch turns {
        case 1: image = image.oriented(.right)
        case 2: image = image.oriented(.down)
        case 3: image = image.oriented(.left)
        default: break
        }

        // Crop: the box uses a top-left origin; Core Image uses bottom-left.
        let e = image.extent
        let cropRect = CGRect(x: e.minX + crop.minX * e.width,
                              y: e.minY + (1 - crop.maxY) * e.height,
                              width: crop.width * e.width,
                              height: crop.height * e.height).integral
        image = image.cropped(to: cropRect)
        image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))

        let output = PHContentEditingOutput(contentEditingInput: input)
        let settings: [String: Double] = ["turns": Double(turns), "x": crop.minX, "y": crop.minY, "w": crop.width, "h": crop.height]
        let data = try JSONEncoder().encode(settings)
        output.adjustmentData = PHAdjustmentData(formatIdentifier: "com.humanatron.photoshuffle.croprotate", formatVersion: "1.0", data: data)

        let context = CIContext()
        let colorSpace = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        do {
            try context.writeJPEGRepresentation(of: image, to: output.renderedContentURL, colorSpace: colorSpace,
                                                options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.92])
        } catch {
            throw EditError.render
        }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest(for: asset).contentEditingOutput = output
        }
    }
}
