import Foundation

/// Finds the guide entries a model's name stands for: by scientific name first, then by the
/// iNaturalist taxon on an entry's photo link, which catches a model naming a synonym. The
/// models name species, so a name can stand for several subspecies entries (Corsican and
/// Austrian pine); all of them are returned.
/// Drafts are left out whatever the debug drawer shows: half-written safety text must not be
/// where a photo guess sends someone.
nonisolated struct IdentifierCatalogue: Sendable {
    nonisolated struct Entry: Sendable {
        let id: SpeciesID
        let species: ForageSpecies
    }

    private let byName: [String: [Entry]]
    private let byTaxon: [Int: [Entry]]

    init(species: [ForageSpecies]) {
        let finished = species.filter { !$0.draft }.compactMap { species in
            SpeciesID(rawValue: species.id).map { Entry(id: $0, species: species) }
        }
        byName = Dictionary(grouping: finished) { $0.species.scientificName.foldedSpeciesName }
        byTaxon = Dictionary(grouping: finished.compactMap { entry in
            entry.species.iNaturalistTaxon.map { ($0, entry) }
        },
                             by: \.0)
        .mapValues {
            $0.map(\.1)
        }
    }

    func entries(for name: ScoredName) -> [Entry] {
        if let named = byName[name.name] { return named }
        var seen = Set<SpeciesID>()
        return name.taxa.flatMap { byTaxon[$0] ?? [] }.filter { seen.insert($0.id).inserted }
    }
}

private let iNaturalistHost = "inaturalist"

private extension ForageSpecies {
    nonisolated var iNaturalistTaxon: Int? {
        guard let url = moreImagesURL, url.host()?.contains(iNaturalistHost) == true else { return nil }
        return Int(url.lastPathComponent)
    }
}
