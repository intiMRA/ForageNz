import SwiftUI

/// Ellipses around the marked parts of a photo, drawn over it and never into its pixels. Laid
/// over the whole image, so it is placed and cropped with it.
struct PhotoMarkOverlay: View {
    let regions: [UnitRect]
    /// How far the image under it is magnified; the line keeps its width on screen.
    var zoom: CGFloat = 1

    private static let lineWidth: CGFloat = 3
    /// Shows either side of the line, so it reads on pale petals as well as dark leaves.
    private static let haloWidth: CGFloat = 1.5
    private static let haloOpacity = 0.6

    var body: some View {
        MarkShape(regions: regions)
            .stroke(.black.opacity(Self.haloOpacity), lineWidth: (Self.lineWidth + 2 * Self.haloWidth) / zoom)
            .overlay {
                MarkShape(regions: regions)
                    .stroke(.white, lineWidth: Self.lineWidth / zoom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct MarkShape: Shape {
    let regions: [UnitRect]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for region in regions {
            path.addEllipse(in: CGRect(
                x: rect.minX + region.x * rect.width,
                y: rect.minY + region.y * rect.height,
                width: region.width * rect.width,
                height: region.height * rect.height
            ))
        }
        return path
    }
}
