import Foundation

/// The kingdom a model's class list files a name under. It picks the bar a lone BioCLIP 2 guess
/// must clear when the guide has no entry to say what the guess is.
nonisolated enum IdentifierKingdom: String, Codable, Sendable {
    case plantae = "Plantae"
    case fungi = "Fungi"
    /// Brown algae, and the protists the Waikato list carries beside them.
    case chromista = "Chromista"
    /// BioCLIP 2's taxonomy files a few land plants here.
    case archaeplastida = "Archaeplastida"
}

nonisolated struct ScoredName: Codable, Sendable, Equatable {
    /// Genus and epithet in the form `foldedSpeciesName` gives.
    let name: String
    let score: Double
    let kingdom: IdentifierKingdom
    /// The iNaturalist taxa the name stands for, synonyms included.
    let taxa: [Int]

    func isSameSpecies(as other: ScoredName) -> Bool {
        name == other.name || !Set(taxa).isDisjoint(with: other.taxa)
    }
}

nonisolated struct PhotoScores: Sendable, Equatable {
    let bioclip: [ScoredName]
    let waikato: [ScoredName]
}

extension String {
    /// Genus and epithet, lower case, ASCII only, without a hybrid sign, rank word or author:
    /// the key a catalogue name and a model's name are compared on. Matches `fold` in
    /// `Tools/model_bakeoff.py`, which wrote the models' class lists.
    nonisolated var foldedSpeciesName: String {
        let ascii = String(String.UnicodeScalarView(decomposedStringWithCompatibilityMapping.unicodeScalars.filter(\.isASCII)))
        let words = ascii.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .filter { !Self.ignoredNameWords.contains($0) }
        return words.prefix(2).joined(separator: .space)
    }

    private nonisolated static let ignoredNameWords: Set<Substring> = ["x", "subsp.", "var."]
}
