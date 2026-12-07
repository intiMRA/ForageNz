import Foundation

/// Where the identifier was opened from, which decides whether the harvest window reorders the list.
nonisolated enum SuggestionOrdering: Sendable, Equatable {
    case bestMatchFirst
    /// In-season matches first, then out-of-season ones, each kept in score order. A plant can be
    /// found outside its harvest window, so they move down rather than out.
    case inSeasonFirst(ForageMonth)
}

nonisolated struct Suggestion: Sendable, Equatable {
    let species: SpeciesID
    let isDoNotEat: Bool
    let isOutOfSeason: Bool
}

/// What the rules answer for one to three photos of the same thing.
nonisolated struct PhotoSuggestions: Sendable, Equatable {
    nonisolated enum Basis: Sendable, Equatable {
        /// Both models have the species in their top 3.
        case bothModels
        /// Nothing was shared, and BioCLIP 2 cleared the bar for its top guess alone.
        case bioclipAlone
        /// Neither: no confident match.
        case none
    }

    let basis: Basis
    /// Empty means no confident match, including when the models agree on a plant the guide
    /// does not have.
    let matches: [Suggestion]
    /// Do-not-eat and psychoactive entries in either model's top 5 — averaged or in any single
    /// photo — that are not already among `matches`, shown with a warning whatever their score.
    let dangers: [SpeciesID]
}

/// The photo identifier's decision rules: a model's
/// scores are averaged over the photos; a species both models put in their top 3 is a match if
/// the geometric mean of its two scores clears a cut; with nothing shared, BioCLIP 2 answers
/// alone only above a bar set by what its top guess is; the Waikato model never answers alone.
nonisolated struct SuggestionRules: Sendable {
    var thresholds = IdentifierThresholds.standard

    func suggest(
        from photos: [PhotoScores],
        catalogue: IdentifierCatalogue,
        ordering: SuggestionOrdering
    ) -> PhotoSuggestions {
        let bioclip = Self.average(photos.map(\.bioclip))
        let waikato = Self.average(photos.map(\.waikato))

        let (basis, names) = matchedNames(bioclip: bioclip, waikato: waikato, catalogue: catalogue)
        let matchedEntries = Self.uniqueEntries(names, in: catalogue)
        let matches = Self.ordered(matchedEntries, by: ordering).map { entry in
            Suggestion(species: entry.id, isDoNotEat: entry.species.caution == .doNotEat,
                       isOutOfSeason: Self.isOutOfSeason(entry.species, ordering: ordering))
        }

        // Dangers are read from each photo's own lists as well as the averages: a do-not-eat
        // plant that fills one photo of three would otherwise have its score divided by three
        // and could drop out of the averaged top 5 without a warning.
        let limit = thresholds.dangerRankLimit
        let perPhoto: [ScoredName] = photos.flatMap { photo in
            Array(photo.bioclip.stableSorted(descendingBy: \.score).prefix(limit))
                + Array(photo.waikato.stableSorted(descendingBy: \.score).prefix(limit))
        }
        let dangerNames = (Array(bioclip.prefix(limit)) + Array(waikato.prefix(limit)) + perPhoto)
            .stableSorted(descendingBy: \.score)
        let matchedIDs = Set(matchedEntries.map(\.id))
        let dangers = Self.uniqueEntries(dangerNames, in: catalogue)
            .filter { Self.isDanger($0.species.caution) && !matchedIDs.contains($0.id) }
            .map(\.id)

        return PhotoSuggestions(basis: matches.isEmpty ? .none : basis, matches: matches, dangers: dangers)
    }

    private func matchedNames(
        bioclip: [ScoredName],
        waikato: [ScoredName],
        catalogue: IdentifierCatalogue
    ) -> (PhotoSuggestions.Basis, [ScoredName]) {
        let waikatoTop = waikato.prefix(thresholds.sharedRankLimit)
        let shared = bioclip.prefix(thresholds.sharedRankLimit)
            .compactMap { name -> (name: ScoredName, score: Double)? in
                guard let other = waikatoTop.first(where: name.isSameSpecies(as:)) else { return nil }
                return (name, (name.score * other.score).squareRoot())
            }
            .filter { $0.score >= thresholds.sharedMinimumScore }
            .stableSorted(descendingBy: \.score)
        guard shared.isEmpty else { return (.bothModels, shared.map(\.name)) }

        guard let top = bioclip.first, top.score >= fallbackScore(for: top, catalogue: catalogue) else {
            return (.none, [])
        }
        return (.bioclipAlone, Array(bioclip.prefix(thresholds.fallbackRankLimit)))
    }

    /// The guide's own group decides when the guess is an entry, since a model's kingdom can be
    /// wrong (BioCLIP 2 files the fungus *Clavulina rugosa* under Chromista). A name standing for
    /// entries in different groups takes the highest bar among them.
    private func fallbackScore(for name: ScoredName, catalogue: IdentifierCatalogue) -> Double {
        let entryScores = catalogue.entries(for: name).map { entry in
            switch entry.species.group {
            case .fungi: thresholds.mushroomFallbackScore
            case .seaweed: thresholds.seaweedFallbackScore
            case .greens, .herbs, .fruit, .nuts, .useful: thresholds.plantFallbackScore
            }
        }
        if let highest = entryScores.max() { return highest }
        switch name.kingdom {
        case .fungi: return thresholds.mushroomFallbackScore
        case .chromista: return thresholds.seaweedFallbackScore
        case .plantae, .archaeplastida: return thresholds.plantFallbackScore
        }
    }

    /// Shown in the dangers list whatever their score: poisonous species, and psychoactive ones,
    /// whose active compounds are controlled drugs.
    private static func isDanger(_ caution: CautionLevel) -> Bool {
        caution == .doNotEat || caution == .psychoactive
    }

    /// Mean score per name over the photos, highest first. A name missing from a photo's list
    /// counts as 0 there; duplicate rows for one name within a photo are added together.
    private static func average(_ lists: [[ScoredName]]) -> [ScoredName] {
        guard !lists.isEmpty else { return [] }
        var totals: [String: ScoredName] = [:]
        var order: [String] = []
        for name in lists.joined() {
            guard let total = totals[name.name] else {
                totals[name.name] = name
                order.append(name.name)
                continue
            }
            totals[name.name] = ScoredName(
                name: name.name,
                score: total.score + name.score,
                kingdom: total.kingdom,
                taxa: total.taxa + name.taxa.filter { !total.taxa.contains($0) }
            )
        }
        let count = Double(lists.count)
        return order.compactMap { totals[$0] }
            .map {
                ScoredName(
                    name: $0.name,
                    score: $0.score / count,
                    kingdom: $0.kingdom,
                    taxa: $0.taxa
                )
            }
            .stableSorted(descendingBy: \.score)
    }

    private static func uniqueEntries(_ names: [ScoredName], in catalogue: IdentifierCatalogue) -> [IdentifierCatalogue.Entry] {
        var seen = Set<SpeciesID>()
        return names.flatMap(catalogue.entries(for:)).filter { seen.insert($0.id).inserted }
    }

    private static func ordered(_ entries: [IdentifierCatalogue.Entry], by ordering: SuggestionOrdering) -> [IdentifierCatalogue.Entry] {
        let inSeason = entries.filter { !isOutOfSeason($0.species, ordering: ordering) }
        let outOfSeason = entries.filter { isOutOfSeason($0.species, ordering: ordering) }
        return inSeason + outOfSeason
    }

    private static func isOutOfSeason(_ species: ForageSpecies, ordering: SuggestionOrdering) -> Bool {
        guard case .inSeasonFirst(let month) = ordering else { return false }
        return !species.isInSeason(in: month)
    }
}

extension Sequence {
    /// Highest first; equal scores keep their input order, so a model's own ranking breaks ties.
    nonisolated func stableSorted(descendingBy score: (Element) -> Double) -> [Element] {
        enumerated()
            .sorted { score($0.element) != score($1.element) ? score($0.element) > score($1.element) : $0.offset < $1.offset }
            .map(\.element)
    }
}
