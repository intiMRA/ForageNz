import Foundation

/// How close in meaning a query is to each entry: the cosine similarity between the query's
/// embedding and the entry's, both unit length, so a dot product. `SpeciesSearch` ranks by it
/// after the word matches, and lets it bring in entries no word matched.
///
/// The entries' vectors are computed ahead of time from `text(for:)` and shipped
/// (`Tools/convert_search_model.py vectors`); only the query is encoded on the phone.
nonisolated struct SemanticSearch: Sendable {
    private let vectors: [String: [Float]]
    private let encoder: any SentenceEncoder

    init(vectors: [String: [Float]], encoder: any SentenceEncoder) {
        self.vectors = vectors
        self.encoder = encoder
    }

    /// What an entry's vector is encoded from. The Python tools build the same string; the
    /// shipped file records a hash of it, which `SemanticSearchTests` checks.
    static func text(for entry: ForageSpecies) -> String {
        entry.searchableNames + .sentenceSeparator + entry.summary.text
    }

    /// Each entry's similarity to `query`, by id. An entry with no shipped vector has none.
    func similarities(to query: String) throws(SemanticSearchError) -> [String: Float] {
        let queryVector = try encoder.embedding(for: query)
        return vectors.mapValues { vector in
            zip(vector, queryVector).reduce(0) { $0 + $1.0 * $1.1 }
        }
    }
}

/// Encodes text as a unit-length vector, the same way the shipped entry vectors were encoded.
protocol SentenceEncoder: Sendable {
    func embedding(for text: String) throws(SemanticSearchError) -> [Float]
}

/// Loads what semantic search needs: the encoder and the entries' vectors.
protocol SemanticSearchRepository: Sendable {
    func loadSemanticSearch() async throws(SemanticSearchError) -> SemanticSearch
}

nonisolated enum SemanticSearchError: Error, Sendable, Equatable {
    case resourceMissing(name: String)
    case vocabularyUnreadable
    case vectorsUnreadable(description: String)
    case modelUnavailable(description: String)
    case encodingFailed(description: String)
    /// The load was cancelled before it finished; it may be tried again.
    case cancelled
}
