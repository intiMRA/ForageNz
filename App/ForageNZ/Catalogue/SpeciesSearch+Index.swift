import Foundation
import OSLog

extension SpeciesSearch {
    /// A word or phrase to look for in `FoldedText`, as typed and in the singular, so "spices"
    /// finds an entry that says "spice". An empty one is nowhere.
    struct SearchWord {
        /// Whether it is something people make (`Vocabulary.dishes`).
        let isDish: Bool
        private let starts: [String]
        private let end: String?

        init(_ word: String) {
            let singular = Vocabulary.singular(word)
            isDish = Vocabulary.dishes.contains(singular)
            guard !word.isEmpty else {
                starts = []
                end = nil
                return
            }
            // The singular also finds the plural, unless its ending changed ("berry", "berries").
            starts = (word.hasPrefix(singular) ? [singular] : [singular, word]).map { .space + $0 }
            end = singular + .space
        }

        /// At the start of a word — "bush lawyer" in "bush lawyer tataramoa", but "ash" not in
        /// "wash".
        func startsWord(in text: String) -> Bool {
            starts.contains(where: text.contains)
        }

        /// At the end of a word, where a compound name keeps what it is — "berry" in
        /// "blackberry". `text` is in the singular.
        func endsWord(in text: String) -> Bool {
            end.map(text.contains) ?? false
        }
    }

    /// An entry's text as search reads it. Folding walks every character, so each entry is
    /// folded once, ahead of time. Each text has a space at both ends, so every word in it starts
    /// and ends at one (`SearchWord`).
    struct FoldedText: Sendable {
        let names: String
        /// `names` with each word made singular where it reads as a plural ("snowberries" →
        /// "snowberry"), so a query finds a plural name.
        let singularNames: String
        let summary: String
        /// The identification and habitat prose, which rank below the summary.
        let prose: String
        /// The titles of the entry's recipes, food and not.
        let recipeTitles: String

        init(_ entry: ForageSpecies) {
            let names = SpeciesSearch.fold(entry.searchableNames)
            let recipes = entry.recipes + entry.uses.flatMap(\.recipes)
            self.names = Self.spaced(names)
            singularNames = Self.spaced(
                names.split(separator: .space).map { Vocabulary.singular(String($0)) }.joined(separator: .space)
            )
            summary = Self.spaced(SpeciesSearch.fold(entry.summary.text))
            prose = Self.spaced(SpeciesSearch.fold(entry.identification.text + .space + entry.habitat.text))
            recipeTitles = Self.spaced(SpeciesSearch.fold(recipes.map(\.title).joined(separator: .space)))
        }

        private static func spaced(_ text: String) -> String {
            .space + text + .space
        }
    }

    /// The catalogue's text folded ahead of time, by entry id, and the semantic search that
    /// ranks by meaning when it has loaded. Built once when the catalogue loads
    /// (`SpeciesStore.searchIndex`).
    struct Index: Sendable {
        private static let logger = Logger(subsystem: Logging.subsystem, category: "search")

        private let texts: [String: FoldedText]
        private let semantic: SemanticSearch?

        static let empty = Index(texts: [:], semantic: nil)

        init(_ species: [ForageSpecies]) {
            texts = Dictionary(species.map { ($0.id, FoldedText($0)) }, uniquingKeysWith: { first, _ in first })
            semantic = nil
        }

        private init(texts: [String: FoldedText], semantic: SemanticSearch?) {
            self.texts = texts
            self.semantic = semantic
        }

        /// The same text, ranked by meaning as well.
        func with(_ semantic: SemanticSearch) -> Index {
            Index(texts: texts, semantic: semantic)
        }

        /// The same text without ranking by meaning, for a filter that should show only what the
        /// words match, never entries merely close to them (the finds map).
        var wordsOnly: Index {
            Index(texts: texts, semantic: nil)
        }

        /// Each entry's closeness in meaning to `query`, by id; none without semantic search,
        /// or if the query could not be encoded, when search ranks by words alone.
        func similarities(to query: String) -> [String: Float] {
            guard let semantic, !query.isEmpty else { return [:] }
            do {
                return try semantic.similarities(to: query)
            } catch {
                Self.logger.error("Semantic ranking unavailable for a query: \(String(describing: error), privacy: .public)")
                return [:]
            }
        }

        func text(for entry: ForageSpecies) -> FoldedText {
            texts[entry.id] ?? FoldedText(entry)
        }
    }
}
