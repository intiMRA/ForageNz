import CoreML
import Foundation
import Synchronization

/// Reads the search model, its vocabulary and the entries' vectors from the app bundle
/// (`Catalogue/SearchModel/`, written by `Tools/convert_search_model.py`).
actor BundledSemanticSearchRepository: SemanticSearchRepository {
    private struct Resource {
        static let model = Resource(name: "TextEncoder", fileExtension: "mlmodelc")
        static let vocabulary = Resource(name: "vocab", fileExtension: "txt")
        static let vectors = Resource(name: "search-vectors", fileExtension: "f16")
        static let vectorsIndex = Resource(name: "search-vectors", fileExtension: "json")

        let name: String
        let fileExtension: String
    }

    private struct VectorsIndex: Decodable {
        struct Entry: Decodable {
            let id: String
        }

        let dimension: Int
        let entries: [Entry]
    }

    /// The shipped vectors by entry id, with their length.
    private struct EntryVectors {
        let dimension: Int
        let byID: [String: [Float]]
    }

    private let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    func loadSemanticSearch() async throws(SemanticSearchError) -> SemanticSearch {
        let vocabularyURL = try url(Resource.vocabulary)
        let vocabulary: String
        do {
            vocabulary = try String(contentsOf: vocabularyURL, encoding: .utf8)
        } catch {
            throw .vocabularyUnreadable
        }
        let tokenizer = try WordPieceTokenizer(vocabulary: vocabulary)
        let model = try await Self.model(at: url(Resource.model))
        let encoder = CoreMLSentenceEncoder(model: model, tokenizer: tokenizer)
        let vectors = try entryVectors()
        let probe = try encoder.embedding(for: "")
        guard probe.count == vectors.dimension else {
            throw .vectorsUnreadable(description: "rows of \(vectors.dimension) for a model that encodes \(probe.count)")
        }
        return SemanticSearch(vectors: vectors.byID, encoder: encoder)
    }

    private func entryVectors() throws(SemanticSearchError) -> EntryVectors {
        let indexURL = try url(Resource.vectorsIndex)
        let vectorsURL = try url(Resource.vectors)
        let index: VectorsIndex
        let data: Data
        do {
            index = try JSONDecoder().decode(VectorsIndex.self, from: Data(contentsOf: indexURL))
            data = try Data(contentsOf: vectorsURL)
        } catch {
            throw .vectorsUnreadable(description: String(describing: error))
        }
        let rowBytes = index.dimension * MemoryLayout<Float16>.size
        guard data.count == index.entries.count * rowBytes else {
            throw .vectorsUnreadable(description: "\(data.count) bytes for \(index.entries.count) rows of \(index.dimension)")
        }
        // Little-endian pairs of bytes. `RawSpan.load` would read them too, but needs Xcode 27.
        let values = stride(from: data.startIndex, to: data.endIndex, by: MemoryLayout<Float16>.size).map { low in
            Float(Float16(bitPattern: UInt16(data[low]) | UInt16(data[low + 1]) << UInt8.bitWidth))
        }
        let vectors = Dictionary(
            index.entries.enumerated().map { row, entry in
                (entry.id, Array(values[row * index.dimension..<(row + 1) * index.dimension]))
            },
            uniquingKeysWith: { first, _ in first }
        )
        return EntryVectors(dimension: index.dimension, byID: vectors)
    }

    private func url(_ resource: Resource) throws(SemanticSearchError) -> URL {
        guard let url = bundle.url(forResource: resource.name, withExtension: resource.fileExtension) else {
            throw .resourceMissing(name: "\(resource.name).\(resource.fileExtension)")
        }
        return url
    }

    private static func model(at url: URL) async throws(SemanticSearchError) -> MLModel {
        do {
            return try await MLModel.load(contentsOf: url, configuration: MLModelConfiguration())
        } catch is CancellationError {
            throw .cancelled
        } catch {
            throw .modelUnavailable(description: String(describing: error))
        }
    }
}

/// Runs `TextEncoder.mlpackage` synchronously, so search can rank as it filters. `MLModel` is
/// not `Sendable`; the mutex owns it, with the last query's vector, which every redraw of the
/// same query asks for again.
nonisolated final class CoreMLSentenceEncoder: SentenceEncoder {
    private struct State {
        let model: MLModel
        var lastText: String?
        var lastEmbedding: [Float] = []
        /// The last query that failed to encode, so redraws of it neither retry nor log again.
        var failed: FailedQuery?
    }

    private struct FailedQuery {
        let text: String
        let error: SemanticSearchError
    }

    /// The model's input and output names, as `Tools/convert_search_model.py` converts it.
    private enum Feature {
        static let inputIDs = "input_ids"
        static let attentionMask = "attention_mask"
        static let embedding = "embedding"
    }

    /// The input lengths the model was converted with (`SEQUENCE_LENGTHS` in the tools), in
    /// ascending order. A query fits the shortest, which keeps a keystroke cheap.
    private static let sequenceLengths = [16, 32, 64, 128]

    private let state: Mutex<State>
    private let tokenizer: WordPieceTokenizer

    init(model: sending MLModel, tokenizer: WordPieceTokenizer) {
        state = Mutex(State(model: model))
        self.tokenizer = tokenizer
    }

    func embedding(for text: String) throws(SemanticSearchError) -> [Float] {
        try state.withLock { state throws(SemanticSearchError) in
            if state.lastText == text { return state.lastEmbedding }
            if let failed = state.failed, failed.text == text { throw failed.error }
            let tokens = tokenizer.tokens(for: text, lengths: Self.sequenceLengths)
            let embedding: [Float]
            do throws(SemanticSearchError) {
                embedding = try Self.predict(tokens, with: state.model)
            } catch {
                state.failed = FailedQuery(text: text, error: error)
                throw error
            }
            state.lastText = text
            state.lastEmbedding = embedding
            return embedding
        }
    }

    private static func predict(_ tokens: WordPieceTokenizer.Tokens, with model: MLModel) throws(SemanticSearchError) -> [Float] {
        let output: MLFeatureProvider
        do {
            let shape = [1, tokens.ids.count]
            let input = try MLDictionaryFeatureProvider(dictionary: [
                Feature.inputIDs: MLMultiArray(MLShapedArray(scalars: tokens.ids, shape: shape)),
                Feature.attentionMask: MLMultiArray(MLShapedArray(scalars: tokens.attentionMask, shape: shape))
            ])
            output = try model.prediction(from: input)
        } catch {
            throw .encodingFailed(description: String(describing: error))
        }
        guard let embedding = output.featureValue(for: Feature.embedding)?.shapedArrayValue(of: Float.self) else {
            throw .encodingFailed(description: "no embedding output")
        }
        return embedding.scalars
    }
}
