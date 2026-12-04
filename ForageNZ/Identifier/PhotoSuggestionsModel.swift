import Foundation

/// One row on the results screen. Carries no edibility: the only caution it shows is a danger
/// badge, so a suggestion never reads as "safe to eat".
nonisolated struct PhotoSuggestionRowModel: Equatable, Identifiable {
    let speciesID: SpeciesID
    let photoFileName: String?
    let commonName: String
    let scientificName: String
    let caution: CautionLevel
    let isOutOfSeason: Bool

    var id: SpeciesID { speciesID }
    var accessibilityIdentifier: String { "photoSuggestion.\(speciesID.rawValue)" }

    /// `Do not eat` and `Psychoactive` are the badges a match must never hide; the others say
    /// something about eating and are left off.
    var dangerBadge: CautionLevel? {
        switch caution {
        case .doNotEat, .psychoactive: caution
        case .straightforward, .careRequired, .notFood: nil
        }
    }
}

/// Two listed species the guide records as lookalikes of each other.
nonisolated struct PhotoSuggestionPair: Equatable, Identifiable {
    let first: String
    let second: String

    var id: String { "\(first)|\(second)" }
}

/// Everything the results screen shows, built from the rules' answer and the catalogue.
nonisolated struct PhotoSuggestionsModel: Equatable {
    let matches: [PhotoSuggestionRowModel]
    let dangers: [PhotoSuggestionRowModel]
    /// A do-not-eat species is among the matches or the dangers.
    let showsPoisonBanner: Bool
    /// A mushroom is anywhere on the screen.
    let showsMushroomWarning: Bool
    let lookalikePairs: [PhotoSuggestionPair]

    var hasConfidentMatch: Bool { !matches.isEmpty }

    static let empty = PhotoSuggestionsModel(
        matches: [], dangers: [], showsPoisonBanner: false, showsMushroomWarning: false, lookalikePairs: []
    )

    init(
        matches: [PhotoSuggestionRowModel],
        dangers: [PhotoSuggestionRowModel],
        showsPoisonBanner: Bool,
        showsMushroomWarning: Bool,
        lookalikePairs: [PhotoSuggestionPair]
    ) {
        self.matches = matches
        self.dangers = dangers
        self.showsPoisonBanner = showsPoisonBanner
        self.showsMushroomWarning = showsMushroomWarning
        self.lookalikePairs = lookalikePairs
    }

    init(_ suggestions: PhotoSuggestions, species: (SpeciesID) -> ForageSpecies?) {
        let matched = suggestions.matches.compactMap { suggestion in
            species(suggestion.species).map { (suggestion, $0) }
        }
        let endangering = suggestions.dangers.compactMap { id in species(id).map { (id, $0) } }
        let listed = matched.map(\.1) + endangering.map(\.1)

        matches = matched.map { suggestion, entry in
            Self.row(suggestion.species, entry, isOutOfSeason: suggestion.isOutOfSeason)
        }
        dangers = endangering.map { id, entry in Self.row(id, entry, isOutOfSeason: false) }
        showsPoisonBanner = listed.contains { $0.caution == .doNotEat }
        showsMushroomWarning = listed.contains { $0.group == .fungi }
        lookalikePairs = Self.pairs(in: listed)
    }

    private static func row(_ id: SpeciesID, _ entry: ForageSpecies, isOutOfSeason: Bool) -> PhotoSuggestionRowModel {
        PhotoSuggestionRowModel(
            speciesID: id,
            photoFileName: entry.photos.first?.fileName,
            commonName: entry.commonName,
            scientificName: entry.scientificName,
            caution: entry.caution,
            isOutOfSeason: isOutOfSeason
        )
    }

    /// Each pair once, in list order, whichever of the two carries the card.
    private static func pairs(in listed: [ForageSpecies]) -> [PhotoSuggestionPair] {
        var pairs: [PhotoSuggestionPair] = []
        for (index, first) in listed.enumerated() {
            for second in listed.dropFirst(index + 1) where first.isLookalike(of: second) || second.isLookalike(of: first) {
                pairs.append(PhotoSuggestionPair(first: first.commonName, second: second.commonName))
            }
        }
        return pairs
    }
}

private extension ForageSpecies {
    nonisolated func isLookalike(of other: ForageSpecies) -> Bool {
        lookalikes.contains { $0.entry.rawValue == other.id }
    }
}
