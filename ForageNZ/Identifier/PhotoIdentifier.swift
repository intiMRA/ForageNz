import CoreML
import Foundation

protocol PhotoIdentifier: Sendable {
    func scores(for photo: Data) async throws(IdentifierInferenceError) -> PhotoScores
}

protocol PhotoIdentifierLoader: Sendable {
    func load(_ models: InstalledIdentifierModels) async throws(IdentifierInferenceError) -> any PhotoIdentifier
}

nonisolated struct CoreMLPhotoIdentifierLoader: PhotoIdentifierLoader {
    func load(_ models: InstalledIdentifierModels) async throws(IdentifierInferenceError) -> any PhotoIdentifier {
        let settings = models.release
        let bioclipClasses = try Self.classes(at: models.bioclipClasses)
        let waikatoClasses = try Self.classes(at: models.waikatoClasses)
        let names = try Self.nameRows(at: models.bioclipNames, classCount: bioclipClasses.count,
                                      embeddingSize: settings.bioclip.embeddingSize)
        return CoreMLPhotoIdentifier(
            bioclip: try await Self.model(at: models.bioclipModel, computeUnits: .cpuOnly),
            waikato: try await Self.model(at: models.waikatoModel, computeUnits: .all),
            names: names,
            bioclipClasses: bioclipClasses,
            waikatoClasses: waikatoClasses,
            settings: settings
        )
    }

    private static func classes(at url: URL) throws(IdentifierInferenceError) -> [IdentifierClass] {
        do {
            return try JSONDecoder().decode([IdentifierClass].self, from: Data(contentsOf: url))
        } catch {
            throw .filesUnreadable(name: url.lastPathComponent, description: String(describing: error))
        }
    }

    private static func nameRows(at url: URL, classCount: Int, embeddingSize: Int) throws(IdentifierInferenceError) -> [Float] {
        let data: Data
        do {
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch {
            throw .filesUnreadable(name: url.lastPathComponent, description: String(describing: error))
        }
        guard let rows = IdentifierScoring.nameRows(from: data, classCount: classCount, embeddingSize: embeddingSize) else {
            throw .filesUnreadable(name: url.lastPathComponent, description: "\(data.count) bytes for \(classCount) classes")
        }
        return rows
    }

    /// BioCLIP 2 runs on the CPU: Metal cannot compile its 8-bit weights with Float32 compute
    /// (an assertion that aborts the app), and Float16 compute gives an all-zero embedding in the
    /// simulator. `BIOCLIP_COMPUTE_UNITS` in `Tools/convert_identifier_models.py` checks it the same way.
    private static func model(at url: URL, computeUnits: MLComputeUnits) async throws(IdentifierInferenceError) -> MLModel {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = computeUnits
        do {
            return try await MLModel.load(contentsOf: url, configuration: configuration)
        } catch {
            throw .modelUnloadable(name: url.lastPathComponent, description: String(describing: error))
        }
    }
}

/// Runs both models on one photo, on its own actor (`MLModel` is not `Sendable`, and keeping the
/// models here keeps prediction off the main actor). BioCLIP 2 gives an image embedding that is
/// scored against the name rows here (in Float32: close names collapse in Float16); the Waikato
/// model gives logits already divided by its temperature.
actor CoreMLPhotoIdentifier: PhotoIdentifier {
    private static let imageInput = "image"
    private static let embeddingOutput = "embedding"
    private static let logitsOutput = "logits"

    private let bioclip: MLModel
    private let waikato: MLModel
    private let names: [Float]
    private let bioclipClasses: [IdentifierClass]
    private let waikatoClasses: [IdentifierClass]
    private let settings: IdentifierModelRelease

    init(
        bioclip: MLModel,
        waikato: MLModel,
        names: [Float],
        bioclipClasses: [IdentifierClass],
        waikatoClasses: [IdentifierClass],
        settings: IdentifierModelRelease
    ) {
        self.bioclip = bioclip
        self.waikato = waikato
        self.names = names
        self.bioclipClasses = bioclipClasses
        self.waikatoClasses = waikatoClasses
        self.settings = settings
    }

    func scores(for photo: Data) async throws(IdentifierInferenceError) -> PhotoScores {
        guard let image = PhotoPreparation.orientedImage(from: photo) else { throw .unreadablePhoto }

        let embedding = try output(Self.embeddingOutput, of: bioclip, for: image,
                                         shorterEdge: settings.bioclip.resizeShorterEdge, crop: settings.bioclip.cropSize)
        guard embedding.count == settings.bioclip.embeddingSize else {
            throw .predictionFailed(description: "embedding has \(embedding.count) values")
        }
        let bioclipLogits = IdentifierScoring.bioclipLogits(embedding: embedding, names: names, scale: settings.bioclip.logitScale)

        guard !Task.isCancelled else { throw .cancelled }
        let waikatoLogits = try output(Self.logitsOutput, of: waikato, for: image,
                                             shorterEdge: settings.waikato.resizeShorterEdge, crop: settings.waikato.cropSize)
        guard waikatoLogits.count == waikatoClasses.count else {
            throw .predictionFailed(description: "Waikato gave \(waikatoLogits.count) logits for \(waikatoClasses.count) classes")
        }

        return PhotoScores(
            bioclip: IdentifierScoring.topNames(probabilities: IdentifierScoring.softmax(bioclipLogits), classes: bioclipClasses),
            waikato: IdentifierScoring.topNames(probabilities: IdentifierScoring.softmax(waikatoLogits), classes: waikatoClasses)
        )
    }

    private func output(
        _ name: String,
        of model: MLModel,
        for image: CGImage,
        shorterEdge: Int,
        crop: Int
    ) throws(IdentifierInferenceError) -> [Float] {
        let input = try Self.input(image, for: model, shorterEdge: shorterEdge, crop: crop)
        let prediction: any MLFeatureProvider
        do {
            prediction = try model.prediction(from: input)
        } catch {
            throw .predictionFailed(description: String(describing: error))
        }
        guard let values = prediction.featureValue(for: name)?.multiArrayValue else {
            throw .predictionFailed(description: "no \(name) output")
        }
        return MLShapedArray<Float>(converting: values).scalars
    }

    private static func input(_ image: CGImage, for model: MLModel, shorterEdge: Int, crop: Int) throws(IdentifierInferenceError) -> any MLFeatureProvider {
        guard let square = PhotoPreparation.square(image, shorterEdge: shorterEdge, crop: crop),
              let constraint = model.modelDescription.inputDescriptionsByName[imageInput]?.imageConstraint
        else { throw .unreadablePhoto }
        do {
            return try MLDictionaryFeatureProvider(dictionary: [
                imageInput: MLFeatureValue(cgImage: square, constraint: constraint, options: nil),
            ])
        } catch {
            throw .predictionFailed(description: String(describing: error))
        }
    }
}
