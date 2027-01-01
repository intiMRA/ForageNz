import CryptoKit
import Dependencies
import Foundation
import Synchronization
import SwiftUI
import Testing

@testable import ForageNZ

/// Encodes from a fixed table: each text a unit vector chosen by the test.
struct StubSentenceEncoder: SentenceEncoder {
    let embeddings: [String: [Float]]

    func embedding(for text: String) throws(SemanticSearchError) -> [Float] {
        guard let embedding = embeddings[text] else { throw .encodingFailed(description: "no stub for \(text)") }
        return embedding
    }
}

struct StubSemanticSearchRepository: SemanticSearchRepository {
    let semantic: SemanticSearch

    func loadSemanticSearch() async throws(SemanticSearchError) -> SemanticSearch { semantic }
}

private struct StubSpeciesRepository: SpeciesRepository {
    let species: [ForageSpecies]

    func loadSpecies() async throws(SpeciesRepositoryError) -> [ForageSpecies] { species }
}

struct UnavailableSemanticSearchRepository: SemanticSearchRepository {
    func loadSemanticSearch() async throws(SemanticSearchError) -> SemanticSearch {
        throw .resourceMissing(name: "TextEncoder.mlmodelc")
    }
}

/// Cancelled on its first load, as a `.task` torn down mid-load would be; loads after that.
final class CancelledOnceSemanticSearchRepository: SemanticSearchRepository, Sendable {
    private let semantic: SemanticSearch
    private let calls = Mutex(0)

    init(semantic: SemanticSearch) { self.semantic = semantic }

    var callCount: Int { calls.withLock { $0 } }

    func loadSemanticSearch() async throws(SemanticSearchError) -> SemanticSearch {
        let call = calls.withLock { count in
            count += 1
            return count
        }
        if call == 1 { throw .cancelled }
        return semantic
    }
}

/// A unit vector `similarity` away from the stub query vector `[1, 0]`.
private func vector(similarity: Float) -> [Float] {
    [similarity, (1 - similarity * similarity).squareRoot()]
}

private let queryVector: [Float] = [1, 0]

private func makeSpecies(
    id: String,
    commonName: String,
    group: ForageGroup = .fruit,
    summary: SourcedText = "A plant."
) -> ForageSpecies {
    ForageSpecies(
        id: id,
        commonName: commonName,
        scientificName: "Testus \(id)",
        group: group,
        origin: .introduced,
        caution: .straightforward,
        months: [],
        summary: summary,
        habitat: "Ground.",
        habitats: [],
        identification: "Green.",
        edibleParts: "Fruit.",
        preparation: "Eat."
    )
}

/// The ids `query` returns, ranked with stub similarities to the query (by entry id).
private func ids(_ query: String, in species: [ForageSpecies], similarities: [String: Float]) -> [String] {
    let semantic = SemanticSearch(
        vectors: similarities.mapValues(vector(similarity:)),
        encoder: StubSentenceEncoder(embeddings: [SpeciesSearch.fold(query): queryVector])
    )
    return SpeciesFilter(query: query)
        .apply(to: species, currentMonth: .june, index: SpeciesSearch.Index(species).with(semantic))
        .map(\.id)
}

/// `search-vectors.json`: the text hash each shipped vector was encoded from.
private struct ShippedVectorsIndex: Decodable {
    struct Entry: Decodable {
        let id: String
        let textSHA256: String
    }

    let entries: [Entry]
}

@Suite("Semantic search")
struct SemanticSearchTests {
    // MARK: - Ranking

    @Test("The whole query inside a name comes first, ties broken by closeness in meaning")
    func exactThenSimilarity() {
        let species = [
            makeSpecies(id: "apple", commonName: "Apple"),
            makeSpecies(id: "gooseberry", commonName: "Gooseberry"),
            makeSpecies(id: "fig", commonName: "Fig"),
            makeSpecies(id: "blackberry", commonName: "Blackberry"),
            makeSpecies(id: "kawakawa", commonName: "Kawakawa", group: .herbs)
        ]
        let similarities: [String: Float] = ["apple": 0.2, "gooseberry": 0.5, "fig": 0.3, "blackberry": 0.6, "kawakawa": 0.9]

        #expect(ids("berry", in: species, similarities: similarities) == ["blackberry", "gooseberry", "fig", "apple"])
    }

    @Test("A plural query finds a singular name, and a singular query a plural one")
    func pluralInsideName() {
        let species = [
            makeSpecies(id: "apple", commonName: "Apple"),
            makeSpecies(id: "blackberry", commonName: "Blackberry"),
            makeSpecies(id: "snowberries", commonName: "Snowberries")
        ]

        #expect(SpeciesFilter(query: "berries").apply(to: species, currentMonth: .june).map(\.id) == ["blackberry", "snowberries", "apple"])
        #expect(SpeciesFilter(query: "berry").apply(to: species, currentMonth: .june).map(\.id) == ["blackberry", "snowberries", "apple"])
        #expect(SpeciesFilter(query: "blackberries").apply(to: species, currentMonth: .june).map(\.id) == ["blackberry"])
    }

    @Test("An entry no word matches is shown after the matches when its meaning is close enough")
    func relatedEntries() {
        let species = [
            makeSpecies(id: "sorrel", commonName: "Sorrel", group: .greens, summary: "Tart leaves."),
            makeSpecies(id: "rhubarb", commonName: "Rhubarb", group: .greens),
            makeSpecies(id: "dock", commonName: "Dock", group: .greens),
            makeSpecies(id: "oxalis", commonName: "Oxalis", group: .greens)
        ]
        let floor = SpeciesSearch.relatedSimilarity
        let similarities: [String: Float] = [
            "sorrel": 0.1,
            "rhubarb": floor - 0.01,
            "dock": floor,
            "oxalis": floor + 0.05
        ]

        #expect(ids("tart", in: species, similarities: similarities) == ["sorrel", "oxalis", "dock"])
    }

    @Test("An entry far below the closest one is not shown, however close it is in itself")
    func relatedEntriesNearTheClosest() {
        let species = [
            makeSpecies(id: "oyster", commonName: "Oyster mushroom", group: .fungi),
            makeSpecies(id: "bolete", commonName: "Bolete", group: .fungi),
            makeSpecies(id: "inkcap", commonName: "Inkcap", group: .fungi)
        ]
        let closest: Float = 0.7
        let similarities: [String: Float] = [
            "oyster": closest,
            "bolete": closest - SpeciesSearch.relatedMargin + 0.005,
            "inkcap": closest - SpeciesSearch.relatedMargin - 0.01
        ]

        #expect(ids("oyster mushroom", in: species, similarities: similarities) == ["oyster", "bolete"])
    }

    @Test("A close entry outside the facets the query names is not shown")
    func relatedEntriesKeepTheFacets() {
        let species = [
            makeSpecies(id: "plum", commonName: "Plum"),
            makeSpecies(id: "sorrel", commonName: "Sorrel", group: .greens)
        ]

        #expect(ids("tart fruit", in: species, similarities: ["plum": 0.5, "sorrel": 0.9]) == ["plum"])
    }

    @Test("At most the cap of related entries follow the matches")
    func relatedEntriesCapped() {
        let species = (0..<(SpeciesSearch.maximumRelated + 5)).map { makeSpecies(id: "s\($0)", commonName: "Plant \($0)") }
        let similarities = Dictionary(uniqueKeysWithValues: species.map { ($0.id, Float(0.9)) })

        #expect(ids("tart", in: species, similarities: similarities).count == SpeciesSearch.maximumRelated)
    }

    @Test("A words-only index leaves out the entries only close in meaning")
    func wordsOnlyIndex() {
        let species = [
            makeSpecies(id: "blackberry", commonName: "Blackberry"),
            makeSpecies(id: "gooseberry", commonName: "Gooseberry")
        ]
        let semantic = SemanticSearch(
            vectors: ["blackberry": vector(similarity: 0.9), "gooseberry": vector(similarity: 0.9)],
            encoder: StubSentenceEncoder(embeddings: ["blackberry": queryVector])
        )
        let index = SpeciesSearch.Index(species).with(semantic)

        #expect(SpeciesFilter(query: "blackberry").apply(to: species, index: index).map(\.id) == ["blackberry", "gooseberry"])
        #expect(SpeciesFilter(query: "blackberry").apply(to: species, index: index.wordsOnly).map(\.id) == ["blackberry"])
    }

    @Test("A query the encoder cannot read is ranked by words alone")
    func encoderFailureFallsBackToWords() {
        let species = [
            makeSpecies(id: "apple", commonName: "Apple"),
            makeSpecies(id: "blackberry", commonName: "Blackberry")
        ]
        let semantic = SemanticSearch(
            vectors: ["apple": vector(similarity: 0.9)],
            encoder: StubSentenceEncoder(embeddings: [:])
        )
        let index = SpeciesSearch.Index(species).with(semantic)

        #expect(index.similarities(to: "berry").isEmpty)
        #expect(SpeciesFilter(query: "berry").apply(to: species, index: index).map(\.id) == ["blackberry", "apple"])
    }

    @Test("The store adds ranking by meaning once the catalogue has loaded")
    @MainActor
    func storeLoadsSemanticSearch() async {
        let species = [makeSpecies(id: "apple", commonName: "Apple")]
        let semantic = SemanticSearch(
            vectors: ["apple": vector(similarity: 0.5)],
            encoder: StubSentenceEncoder(embeddings: ["apple": queryVector])
        )
        let store = withDependencies {
            $0.speciesRepository = StubSpeciesRepository(species: species)
            $0.semanticSearchRepository = StubSemanticSearchRepository(semantic: semantic)
        } operation: {
            SpeciesStore()
        }

        await store.loadIfNeeded()

        #expect(store.loadState == .loaded)
        #expect(store.searchIndex.similarities(to: "apple") == ["apple": 0.5])
    }

    @Test("A semantic load cut short by cancellation is tried again on the next load")
    @MainActor
    func cancelledSemanticLoadRetries() async {
        let species = [makeSpecies(id: "apple", commonName: "Apple")]
        let repository = CancelledOnceSemanticSearchRepository(semantic: SemanticSearch(
            vectors: ["apple": vector(similarity: 0.5)],
            encoder: StubSentenceEncoder(embeddings: ["apple": queryVector])
        ))
        let store = withDependencies {
            $0.speciesRepository = StubSpeciesRepository(species: species)
            $0.semanticSearchRepository = repository
        } operation: {
            SpeciesStore()
        }

        await store.loadIfNeeded()
        #expect(store.searchIndex.similarities(to: "apple").isEmpty)

        await store.loadIfNeeded()
        #expect(store.searchIndex.similarities(to: "apple") == ["apple": 0.5])

        await store.loadIfNeeded()
        #expect(repository.callCount == 2)
    }

    @Test("A failed semantic load is not tried again")
    @MainActor
    func failedSemanticLoadIsFinal() async {
        let store = withDependencies {
            $0.speciesRepository = StubSpeciesRepository(species: [makeSpecies(id: "apple", commonName: "Apple")])
            $0.semanticSearchRepository = UnavailableSemanticSearchRepository()
        } operation: {
            SpeciesStore()
        }

        await store.loadIfNeeded()
        await store.loadIfNeeded()

        #expect(store.loadState == .loaded)
        #expect(store.searchIndex.similarities(to: "apple").isEmpty)
    }

    // MARK: - Bundled repository faults

    @Test("A bundle without the vocabulary reports it missing")
    func repositoryMissingResource() async throws {
        let bundle = try temporaryBundle(files: [:])
        defer { try? FileManager.default.removeItem(at: bundle.bundleURL) }

        await #expect(throws: SemanticSearchError.resourceMissing(name: "vocab.txt")) {
            try await BundledSemanticSearchRepository(bundle: bundle).loadSemanticSearch()
        }
    }

    @Test("A vocabulary without the special tokens is refused before the model loads")
    func repositoryBadVocabulary() async throws {
        let bundle = try temporaryBundle(files: ["vocab.txt": "apple\nberry\n"])
        defer { try? FileManager.default.removeItem(at: bundle.bundleURL) }

        await #expect(throws: SemanticSearchError.vocabularyUnreadable) {
            try await BundledSemanticSearchRepository(bundle: bundle).loadSemanticSearch()
        }
    }

    // MARK: - Tokenizer

    @Test(
        "The tokenizer gives the model's own token ids",
        arguments: [
            ("Tūtae-kākā blackberries!", [101, 10722, 2696, 2063, 1011, 10556, 2912, 2304, 20968, 999, 102, 0]),
            ("Kawakawa (Piper excelsum) $5+tea", [101, 10556, 4213, 13069, 1006, 11939, 24970, 17421, 1007, 1002, 1019, 102]),
            ("berry", [101, 10498, 102, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
            ("中x", [101, 1746, 1060, 102, 0, 0, 0, 0, 0, 0, 0, 0])
        ] as [(String, [Int32])]
    )
    func tokenizer(text: String, expected: [Int32]) throws {
        let url = try #require(Bundle.main.url(forResource: "vocab", withExtension: "txt"))
        let tokenizer = try WordPieceTokenizer(vocabulary: String(contentsOf: url, encoding: .utf8))

        let tokens = tokenizer.tokens(for: text, lengths: [expected.count])

        #expect(tokens.ids == expected)
        #expect(tokens.attentionMask == expected.map { $0 == 0 ? 0 : 1 })
    }

    // MARK: - Shipped files

    @Test("The shipped vectors were encoded from every entry's current text")
    func shippedVectorsAreCurrent() async throws {
        let catalogue = try await BundledSpeciesRepository().loadSpecies()
        let url = try #require(Bundle.main.url(forResource: "search-vectors", withExtension: "json"))
        let shipped = try JSONDecoder().decode(ShippedVectorsIndex.self, from: Data(contentsOf: url))
        let hashes = Dictionary(uniqueKeysWithValues: shipped.entries.map { ($0.id, $0.textSHA256) })

        #expect(Set(hashes.keys) == Set(catalogue.map(\.id)), "run Tools/convert_search_model.py vectors")
        for entry in catalogue {
            let digest = SHA256.hash(data: Data(SemanticSearch.text(for: entry).utf8))
            let hex = digest.map { String(format: "%02x", $0) }.joined()
            #expect(hashes[entry.id] == hex, "\(entry.id): stale vector, run Tools/convert_search_model.py vectors")
        }
    }

    @Test("The phone's tokenizer and model reproduce the shipped vectors")
    func encoderMatchesShippedVectors() async throws {
        let semantic = try await BundledSemanticSearchRepository().loadSemanticSearch()
        let catalogue = try await BundledSpeciesRepository().loadSpecies()
        // Every entry takes ~45 s in the simulator. One in twenty covers each input length, and
        // the Māori names among them the accent folding.
        let sample = catalogue.enumerated().filter { $0.offset.isMultiple(of: 20) }.map(\.element)
        #expect(sample.contains { $0.searchableNames.contains("ā") })

        for entry in sample {
            let similarity = try semantic.similarities(to: SemanticSearch.text(for: entry))[entry.id]
            #expect((similarity ?? 0) > 0.99, "\(entry.id): \(similarity ?? 0)")
        }
    }

    @Test("For 'berry', berry names come first, then fruit that bears berries before fruit that does not")
    func berryRanking() async throws {
        let semantic = try await BundledSemanticSearchRepository().loadSemanticSearch()
        let catalogue = try await BundledSpeciesRepository().loadSpecies().filter { !$0.draft }
        let index = SpeciesSearch.Index(catalogue).with(semantic)

        let results = SpeciesFilter(query: "berry").apply(to: catalogue, index: index)
        let namesBerry = { (entry: ForageSpecies) in SpeciesSearch.fold(entry.searchableNames).contains("berr") }
        let named = results.prefix(while: namesBerry)
        let rest = Array(results.dropFirst(named.count))

        #expect(named.count == catalogue.count { $0.group == .fruit && namesBerry($0) })
        #expect(!rest.contains(where: namesBerry))
        let mentionsBerries = rest.indices.filter { SpeciesSearch.fold(rest[$0].summary.text).contains("berr") }
        let others = rest.indices.filter { !mentionsBerries.contains($0) }
        let meanRank = { (ranks: [Int]) in Double(ranks.reduce(0, +)) / Double(max(ranks.count, 1)) }
        #expect(!mentionsBerries.isEmpty)
        #expect(meanRank(mentionsBerries) < meanRank(others))
    }

    @Test("Ranked results put their best match's group first; unranked ones keep the guide's group order")
    func groupOrder() {
        let species = [
            makeSpecies(id: "chestnut", commonName: "Chestnut", group: .nuts),
            makeSpecies(id: "pine", commonName: "Pine", group: .greens),
            makeSpecies(id: "walnut", commonName: "Walnut", group: .nuts),
        ]
        #expect(GroupedSpeciesList<EmptyView>.groupOrder(of: species, isRanked: true) == [.nuts, .greens])
        #expect(GroupedSpeciesList<EmptyView>.groupOrder(of: species, isRanked: false) == ForageGroup.allCases)
        #expect(SpeciesSearch("chestnut", currentMonth: .june).ranksByWords)
        #expect(!SpeciesSearch(terms: [], groups: [.nuts], origins: [], habitats: [], months: []).ranksByWords)
    }

    @Test("For 'chestnut', both chestnuts come first, and their group heads the grouped list")
    func chestnutRanking() async throws {
        let semantic = try await BundledSemanticSearchRepository().loadSemanticSearch()
        let catalogue = try await BundledSpeciesRepository().loadSpecies().filter { !$0.draft }
        let index = SpeciesSearch.Index(catalogue).with(semantic)

        let results = SpeciesFilter(query: "chestnut").apply(to: catalogue, index: index)
        #expect(Set(results.prefix(2).map(\.id)) == ["horse-chestnut", "sweet-chestnut"])
        #expect(GroupedSpeciesList<EmptyView>.groupOrder(of: results, isRanked: true).first == .nuts)
    }
}

/// A directory bundle holding only `files`, for the repository's fault paths.
private func temporaryBundle(files: [String: String]) throws -> Bundle {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for (name, contents) in files {
        try contents.write(to: directory.appending(path: name), atomically: true, encoding: .utf8)
    }
    return try #require(Bundle(url: directory))
}
