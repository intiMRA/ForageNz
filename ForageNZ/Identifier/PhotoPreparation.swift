import CoreGraphics
import Foundation
import ImageIO

/// Readies a photo for a model: EXIF orientation applied, shorter edge scaled to the model's
/// resize, centre square cropped. Only pixels are read; nothing of the photo's metadata goes
/// further.
nonisolated enum PhotoPreparation {
    /// Photos are first decoded at most this long on their longer edge, which keeps a 48 MP
    /// photo's memory small and still leaves the shorter edge of a 4:1 panorama above 416.
    static let decodeLongerEdge = 2048

    static func orientedImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: decodeLongerEdge,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Where the whole image is drawn in a `crop` × `crop` square so its shorter edge is
    /// `shorterEdge` long and it is centred.
    static func drawRect(imageWidth: Int, imageHeight: Int, shorterEdge: Int, crop: Int) -> CGRect {
        let scale = Double(shorterEdge) / Double(min(imageWidth, imageHeight))
        let width = Double(imageWidth) * scale
        let height = Double(imageHeight) * scale
        return CGRect(x: (Double(crop) - width) / 2, y: (Double(crop) - height) / 2, width: width, height: height)
    }

    static func square(_ image: CGImage, shorterEdge: Int, crop: Int) -> CGImage? {
        guard let colourSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: crop, height: crop, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: colourSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: drawRect(imageWidth: image.width, imageHeight: image.height, shorterEdge: shorterEdge, crop: crop))
        return context.makeImage()
    }
}
