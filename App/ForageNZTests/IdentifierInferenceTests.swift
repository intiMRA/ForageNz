import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import ForageNZ

private func plantClass(_ folded: String, taxa: [Int] = [], kingdom: IdentifierKingdom = .plantae) -> IdentifierClass {
    IdentifierClass(name: folded, folded: folded, kingdom: kingdom, taxa: taxa)
}

@Suite("Identifier scoring")
struct IdentifierScoringTests {
    @Test func bioclipLogitsAreTheScaledDotProductWithEachNameRow() {
        let logits = IdentifierScoring.bioclipLogits(embedding: [1, 2], names: [1, 0, 0, 1, 3, 4], scale: 10)
        #expect(logits == [10, 20, 110])
    }

    @Test func softmaxSumsToOneAndKeepsOrder() {
        let probabilities = IdentifierScoring.softmax([1000, 999, -5])
        #expect(abs(probabilities.reduce(0, +) - 1) < 1e-12)
        #expect(probabilities[0] > probabilities[1] && probabilities[1] > probabilities[2])
    }

    @Test func rowsWithTheSameFoldedNameAreMergedAndRanked() {
        let classes = [plantClass("a b", taxa: [1]), plantClass("c d"), plantClass("a b", taxa: [2]), plantClass("e f")]
        let names = IdentifierScoring.topNames(probabilities: [0.3, 0.4, 0.2, 0.1], classes: classes)

        #expect(names.map(\.name) == ["a b", "c d", "e f"])
        #expect(abs(names[0].score - 0.5) < 1e-12)
        #expect(names[0].taxa == [1, 2])
    }

    @Test func onlyTheTopRowsAreMergedAndFiveNamesKept() {
        let rows = IdentifierScoring.rowsMerged + 1
        var classes = (0..<rows).map { plantClass("n\($0) x") }
        classes[rows - 1] = plantClass("n0 x")
        let probabilities = (0..<rows).map { Double(rows - $0) }
        let names = IdentifierScoring.topNames(probabilities: probabilities, classes: classes)

        #expect(names.count == IdentifierScoring.namesKept)
        #expect(names[0].score == Double(rows), "a row below the top 25 must not add to a merged name")
    }

    @Test func nameRowsReadLittleEndianFloat16AndRejectAWrongSize() throws {
        let values: [Float16] = [1, -2, 0.5, 3]
        let data = values.withUnsafeBytes { Data($0) }

        #expect(IdentifierScoring.nameRows(from: data, classCount: 2, embeddingSize: 2) == [1, -2, 0.5, 3])
        #expect(IdentifierScoring.nameRows(from: data, classCount: 3, embeddingSize: 2) == nil)
    }
}

@Suite("Photo preparation")
struct PhotoPreparationTests {
    @Test func landscapeIsScaledToItsShorterEdgeAndCentred() {
        let rect = PhotoPreparation.drawRect(imageWidth: 800, imageHeight: 400, shorterEdge: 416, crop: 384)
        #expect(rect == CGRect(x: -224, y: -16, width: 832, height: 416))
    }

    @Test func portraitIsScaledToItsShorterEdgeAndCentred() {
        let rect = PhotoPreparation.drawRect(imageWidth: 300, imageHeight: 600, shorterEdge: 224, crop: 224)
        #expect(rect == CGRect(x: 0, y: -112, width: 224, height: 448))
    }

    @Test func exifOrientationIsAppliedBeforeCropping() throws {
        let photo = try orientedJPEG(width: 40, height: 20, orientation: 6)
        let image = try #require(PhotoPreparation.orientedImage(from: photo))
        #expect(image.width == 20 && image.height == 40)

        let square = try #require(PhotoPreparation.square(image, shorterEdge: 10, crop: 10))
        #expect(square.width == 10 && square.height == 10)
    }

    @Test func somethingThatIsNotAPhotoIsRejected() {
        #expect(PhotoPreparation.orientedImage(from: Data("not a photo".utf8)) == nil)
    }

    /// A solid JPEG whose EXIF says "rotate 90° clockwise to display" (orientation 6).
    private func orientedJPEG(width: Int, height: Int, orientation: Int) throws -> Data {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(red: 0.2, green: 0.6, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}

/// Runs the downloaded models on bake-off photos and compares with the Mac's Core ML answers
/// (`Tools/convert_identifier_models.py phone-cases`). The files are not in the repo, so this
/// runs only when the simulator is pointed at the build folder:
/// `TEST_RUNNER_IDENTIFIER_BUILD_DIR=<repo>/.identifier-build xcodebuild test …`.
@Suite("Identifier on recorded photos", .enabled(if: ProcessInfo.processInfo.environment["IDENTIFIER_BUILD_DIR"] != nil))
struct IdentifierPhoneCaseTests {
    private struct PhoneCase: Decodable {
        let photo: String
        let bioclip2: [String]
        let waikato: [String]
    }

    private struct PhoneCases: Decodable {
        let cases: [PhoneCase]
    }

    @Test func theAppAgreesWithTheMacOnTopAnswers() async throws {
        let build = URL(filePath: try #require(ProcessInfo.processInfo.environment["IDENTIFIER_BUILD_DIR"]))
        let release = try IdentifierModelRelease.bundled()
        let folder = FileManager.default.temporaryDirectory.appending(path: "identifier-phone-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let installed = try await installFromBuildFolder(build, release: release, into: folder)
        let identifier = try await CoreMLPhotoIdentifierLoader().load(installed)
        let cases = try JSONDecoder().decode(PhoneCases.self, from: Data(contentsOf: build.appending(path: "phone-cases.json"))).cases

        var sameBioclip = 0
        var sameWaikato = 0
        for phoneCase in cases {
            let scores = try await identifier.scores(for: Data(contentsOf: URL(filePath: phoneCase.photo)))
            sameBioclip += scores.bioclip.first?.name == phoneCase.bioclip2.first ? 1 : 0
            sameWaikato += scores.waikato.first?.name == phoneCase.waikato.first ? 1 : 0
        }
        #expect(Double(sameBioclip) >= 0.9 * Double(cases.count), "BioCLIP 2 same top-1 \(sameBioclip)/\(cases.count)")
        #expect(Double(sameWaikato) >= 0.9 * Double(cases.count), "Waikato same top-1 \(sameWaikato)/\(cases.count)")
    }

    /// The real install path with the files served from the build folder instead of GitHub.
    private func installFromBuildFolder(_ build: URL, release: IdentifierModelRelease, into folder: URL) async throws -> InstalledIdentifierModels {
        let byAsset = Dictionary(uniqueKeysWithValues: release.files.map { ($0.asset, build.appending(path: $0.path)) })
        let store = LiveIdentifierModelStore(
            loadRelease: { () throws(IdentifierModelError) in release },
            folder: { () throws(IdentifierModelError) in folder },
            downloader: CopyingDownloader(sources: byAsset)
        )
        return try await store.install { _ in }
    }
}

private struct CopyingDownloader: ModelFileDownloader {
    let sources: [String: URL]

    func download(
        _ asset: String,
        from url: URL,
        to destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws(IdentifierModelError) {
        guard let source = sources[asset] else { throw .downloadFailed(asset: asset, description: "not in the build folder") }
        do {
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: source, to: destination)
        } catch {
            throw .storage(description: String(describing: error))
        }
    }
}

