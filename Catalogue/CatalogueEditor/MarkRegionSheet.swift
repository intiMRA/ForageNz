import AppKit
import DesignLibrary
import SwiftUI

/// Draws the ellipse around a part on a larger copy of the photo.
struct MarkRegionSheet: View {
    let photoURL: URL
    let part: String
    /// Hands back the ellipse, or `nil` for the whole photo.
    let onDone: (UnitRect?) -> Void

    @State private var region: UnitRect?
    @State private var drag: RegionDrag?
    @Environment(\.dismiss) private var dismiss

    init(photoURL: URL, part: String, region: UnitRect?, onDone: @escaping (UnitRect?) -> Void) {
        self.photoURL = photoURL
        self.part = part
        self.onDone = onDone
        _region = State(initialValue: region)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: .medium) {
            Text(part.isEmpty ? "Circle the part" : "Circle: \(part)")
                .font(.headline)
            Text("Drag to draw. Drag a corner to resize, or the inside to move.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let image = NSImage(contentsOf: photoURL) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .overlay { canvas }
                    .frame(maxWidth: .infinity)
            } else {
                ContentUnavailableView("The photo could not be read", systemImage: "photo")
            }

            HStack {
                Button("Use the whole photo") { region = nil }
                    .disabled(region == nil)
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Done") {
                    onDone(region)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.all, .large)
        .frame(width: EditorLayout.markSheetSize.width, height: EditorLayout.markSheetSize.height)
    }

    private var canvas: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                Color.clear.contentShape(.rect)
                if let region {
                    PhotoMarkOverlay(regions: [region])
                    ForEach(region.corners, id: \.self) { corner in
                        Circle()
                            .fill(.white)
                            .stroke(.black)
                            .frame(width: EditorLayout.markHandleSize, height: EditorLayout.markHandleSize)
                            .position(
                                x: corner.position.x * geometry.size.width,
                                y: corner.position.y * geometry.size.height
                            )
                    }
                }
            }
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        let started = drag ?? RegionDrag(
                            startingAt: position(value.startLocation, in: geometry.size),
                            on: region
                        )
                        drag = started
                        region = started.region(at: position(value.location, in: geometry.size))
                    }
                    .onEnded { _ in drag = nil }
            )
        }
    }

    private func position(_ point: CGPoint, in size: CGSize) -> UnitPosition {
        UnitPosition(x: point.x / size.width, y: point.y / size.height)
    }
}
