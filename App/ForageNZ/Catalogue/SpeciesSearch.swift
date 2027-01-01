import Foundation

/// What a typed query asks for: the words to look for in an entry's text, and any words that
/// name one of the guide's own facets — a group, an origin, a habitat, a month, a non-food use.
///
/// "fungi march" narrows to fungi in season in March; "kanuka" finds kānuka; "native fruit"
/// finds native and endemic fruit, "watercress stream" finds watercress among wetland entries.
/// The facet words are the guide's own labels (see `Vocabulary`, which a test holds to the
/// labels), plus synonyms (docs/plans/ai-search.md, tables A and D).
///
/// A word that names a facet can also be part of a species name — "bush" in bush lawyer. So an
/// entry whose names contain the whole query is always a result, whatever the facets say.
nonisolated struct SpeciesSearch: Equatable {
    /// The whole query, folded. Empty means the query asks for nothing and everything matches.
    let phrase: String
    /// Folded words left after the facet words and filler words are taken out. Each must
    /// appear somewhere in an entry's text.
    let terms: [String]
    private(set) var groups: Set<ForageGroup> = []
    private(set) var origins: Set<ForageOrigin> = []
    private(set) var habitats: Set<Habitat> = []
    private(set) var months: Set<ForageMonth> = []
    private(set) var uses: Set<UseKind> = []

    /// Whether any word in the query named a facet — what the screen reports back.
    var recognisesFacets: Bool {
        !groups.isEmpty || !origins.isEmpty || !habitats.isEmpty || !months.isEmpty || !uses.isEmpty
    }

    /// `currentMonth` is what "in season" means; it is read only if the query says it.
    init(_ query: String, currentMonth: @autoclosure () -> ForageMonth) {
        phrase = Self.fold(query)
        let words = phrase.split(separator: .space).map(String.init)
        var terms: [String] = []
        var facets: [Facet] = []
        var index = 0
        while index < words.count {
            // Two words before one, so "in season" is not read as the filler "in" plus "season".
            if index + 1 < words.count, let facet = Vocabulary.facet(for: words[index] + .space + words[index + 1]) {
                facets.append(facet)
                index += 2
                continue
            }
            let word = words[index]
            if let facet = Vocabulary.facet(for: word) {
                facets.append(facet)
            } else if !Vocabulary.filler.contains(word) {
                terms.append(word)
            }
            index += 1
        }
        self.terms = terms

        for facet in facets {
            switch facet {
            case .group(let group): groups.insert(group)
            case .origins(let named): origins.formUnion(named)
            case .habitat(let habitat): habitats.insert(habitat)
            case .months(let named): months.formUnion(named)
            case .currentMonth: months.insert(currentMonth())
            case .use(let use): uses.insert(use)
            }
        }
    }

    /// A search put together from parts rather than read from typed words — what the
    /// on-device model's reading of a plain-language query becomes (`PlainWordsSearch`).
    /// `terms` are folded here, so a caller can pass words as the user typed them.
    init(
        terms: [String],
        groups: Set<ForageGroup> = [],
        origins: Set<ForageOrigin> = [],
        habitats: Set<Habitat> = [],
        months: Set<ForageMonth> = [],
        uses: Set<UseKind> = []
    ) {
        phrase = ""
        self.terms = terms.map(Self.fold).filter { !$0.isEmpty }
        self.groups = groups
        self.origins = origins
        self.habitats = habitats
        self.months = months
        self.uses = uses
    }

    /// The same filters with no words to match.
    var withoutTerms: SpeciesSearch {
        SpeciesSearch(terms: [], groups: groups, origins: origins, habitats: habitats, months: months, uses: uses)
    }

    /// Whether the search asks for anything at all; one that does not matches everything.
    var isEmpty: Bool { phrase.isEmpty && terms.isEmpty && !recognisesFacets }

    /// Whether the results come ranked by how well they answer the words typed. A search of
    /// filters alone keeps the order given.
    var ranksByWords: Bool { !phrase.isEmpty || !terms.isEmpty }

    /// Below this cosine similarity an entry no word matched is not shown. Measured on the
    /// catalogue: entries a query is about score 0.45–0.65, most of the rest under 0.4.
    static let relatedSimilarity: Float = 0.45
    /// Nor is one further than this below the closest entry: inside a group every entry is
    /// close to the group's word ("oyster mushroom" scores every fungus near 0.5), so only
    /// the ones nearly as close as the best are worth showing.
    static let relatedMargin: Float = 0.1
    /// At most this many entries no word matched follow the word matches.
    static let maximumRelated = 20

    /// An entry that answers the query, with what ranks it among the others.
    private struct Candidate {
        let entry: ForageSpecies
        /// Its place in the order given, which settles ties.
        let offset: Int
        /// How well its words match; 0 for an entry only close in meaning.
        let score: Int
        let similarity: Float

        func ranksBefore(_ other: Candidate) -> Bool {
            if score != other.score { return score > other.score }
            if similarity != other.similarity { return similarity > other.similarity }
            return offset < other.offset
        }
    }

    /// The entries that answer the query, best match first. The word matches come first, by
    /// `score`, then by closeness in meaning (`SemanticSearch`), then in the order given. Then,
    /// still within the facets, the entries no word matched but whose meaning is close: at
    /// least `relatedSimilarity`, and within `relatedMargin` of the closest entry shown.
    /// `index` holds the entries' text already folded; an entry it lacks is folded here.
    func results(from species: [ForageSpecies], index: Index = .empty) -> [ForageSpecies] {
        guard !isEmpty else { return species }
        let similarities = index.similarities(to: meaning)
        let phrase = SearchWord(phrase)
        let words = terms.map(SearchWord.init)
        var matched: [Candidate] = []
        var related: [Candidate] = []
        var closest: Float = -1
        for (offset, entry) in species.enumerated() {
            let similarity = similarities[entry.id]
            if let score = score(entry, index.text(for: entry), phrase: phrase, words: words) {
                matched.append(Candidate(entry: entry, offset: offset, score: score, similarity: similarity ?? -1))
                closest = max(closest, similarity ?? -1)
            } else if let similarity, similarity >= Self.relatedSimilarity, matchesFacets(entry) {
                related.append(Candidate(entry: entry, offset: offset, score: 0, similarity: similarity))
                closest = max(closest, similarity)
            }
        }
        let cutOff = closest - Self.relatedMargin
        related.removeAll { $0.similarity < cutOff }
        matched.sort { $0.ranksBefore($1) }
        related.sort { $0.ranksBefore($1) }
        return matched.map(\.entry) + related.prefix(Self.maximumRelated).map(\.entry)
    }

    /// What the query means, for `SemanticSearch` to compare with each entry: the words as
    /// typed, facet words included ("berry" ranks the fruit by how berry-like they are), or,
    /// for a search put together from parts, its words.
    private var meaning: String {
        phrase.isEmpty ? terms.joined(separator: .space) : phrase
    }

    /// What a match adds to an entry's score: the whole query first, then each word.
    private enum Rank {
        static let queryStartsName = 100
        static let queryEndsName = 50
        static let name = 4
        static let summary = 3
        static let recipeTitle = 3
        static let prose = 2
        static let nameEnd = 1
    }

    /// How well an entry answers the query, or `nil` if it does not. The whole query naming the
    /// entry comes first: at the start of a word in a name ("bush lawyer"), then at the end of
    /// one ("berry" in blackberry). Such an entry is a result even if other words are missing.
    /// Otherwise the facets must fit and every word must be found.
    private func score(_ entry: ForageSpecies, _ text: FoldedText, phrase: SearchWord, words: [SearchWord]) -> Int? {
        let startsName = phrase.startsWord(in: text.names)
        guard startsName || matchesFacets(entry) else { return nil }
        let endsName = !startsName && phrase.endsWord(in: text.singularNames)

        var total = startsName ? Rank.queryStartsName : endsName ? Rank.queryEndsName : 0
        for word in words {
            if let score = Self.score(word, in: text) {
                total += score
            } else if !startsName && !endsName {
                return nil
            }
        }
        return total
    }

    /// Names outrank the summary and, for a dish such as "jam", the recipe titles, which outrank
    /// the identification and habitat prose, all matched at the start of a word. A word that
    /// ends a name ("cress" in watercress) ranks last. Nothing else is matched mid-word, so "ash" does not find every
    /// entry that says "wash", nor "rope" every European plant.
    private static func score(_ word: SearchWord, in text: FoldedText) -> Int? {
        if word.startsWord(in: text.names) { return Rank.name }
        if word.startsWord(in: text.summary) { return Rank.summary }
        if word.isDish, word.startsWord(in: text.recipeTitles) { return Rank.recipeTitle }
        if word.startsWord(in: text.prose) { return Rank.prose }
        if word.endsWord(in: text.singularNames) { return Rank.nameEnd }
        return nil
    }

    private func matchesFacets(_ entry: ForageSpecies) -> Bool {
        if !groups.isEmpty, !groups.contains(entry.group) { return false }
        if !origins.isEmpty, !origins.contains(entry.origin) { return false }
        if !habitats.isEmpty, habitats.isDisjoint(with: entry.habitats) { return false }
        if !months.isEmpty, !months.contains(where: entry.isInSeason(in:)) { return false }
        if !uses.isEmpty, !entry.uses.contains(where: { uses.contains($0.kind) }) { return false }
        return true
    }

    // MARK: - Folding

    /// Lowercased, without macrons or other marks, with punctuation as spaces and runs of
    /// space collapsed — so "Tūtae-kākā" and "tutae kaka" fold to the same words.
    static func fold(_ text: String) -> String {
        let plain = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_NZ"))
        let spaced = plain.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : .space }
        return String(spaced).split(separator: .space).joined(separator: .space)
    }
}

extension ForageSpecies {
    /// The three names, for search to rank above the rest of the text.
    nonisolated var searchableNames: String {
        [commonName, maoriName, scientificName].compactMap(\.self).joined(separator: .space)
    }
}
