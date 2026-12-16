import SwiftUI

// MARK: - Models

/// Everything a list row shows. A value, so it can be built and checked without a view.
nonisolated struct ListingRowModel: Equatable {
    let speciesID: SpeciesID
    let photoFileName: String?
    let commonName: String
    let scientificName: String
    let summary: String
    let caution: CautionLevel
    /// The group itself, not an icon name: the row picks the drawing, and a `ForageGroup`
    /// keeps this model `Equatable` where a SwiftUI `Image` would not.
    let group: ForageGroup
    let seasonDescription: String
    /// Empty for an entry nobody has classified — the row then shows no habitat line at all,
    /// rather than an empty space where one belongs.
    let habitats: [Habitat]
    /// The entry is an unfinished draft, on screen only because the debug drawer asked for it.
    /// Always `false` in a build the user has, where drafts never leave `SpeciesStore`.
    ///
    /// Not `ForageSpecies.isVerified`, which asks the narrower question of whether the entry
    /// cites any source. Every draft does; none of them is finished.
    let isUnverified: Bool
}

/// One "can be confused with" card, including where tapping it goes.
nonisolated struct LookalikeCardModel: Equatable, Identifiable {
    let destination: SpeciesID
    let name: String
    let scientificName: String?
    let photoFileName: String?
    let risk: LookalikeRisk
    let howToTell: String

    var id: String { "\(destination.rawValue)|\(name)" }
    /// Stable hook for UI tests: `lookalike.hemlock`.
    var accessibilityIdentifier: String { "lookalike.\(destination.rawValue)" }

    /// The mapping needs no catalogue, so it lives on the model and every factory shares it —
    /// except the photo, which belongs to the entry the card opens and so has to be resolved
    /// by whoever holds the catalogue. A factory without one passes `nil` and the card draws
    /// its placeholder.
    init(_ lookalike: Lookalike, photoFileName: String? = nil) {
        self.destination = lookalike.entry
        self.name = lookalike.name
        self.scientificName = lookalike.scientificName
        self.photoFileName = photoFileName
        self.risk = lookalike.risk
        self.howToTell = lookalike.howToTell
    }
}

/// One "Grows with" card: a living partner and the page it opens.
///
/// Unlike a lookalike card, the name, scientific name and caution come from the partner's own
/// entry, because an association records only the link and its note.
nonisolated struct AssociationCardModel: Equatable, Identifiable {
    let destination: SpeciesID
    let kind: AssociationKind
    let name: String
    let scientificName: String?
    let photoFileName: String?
    let note: String
    /// The partner's caution, so a poisonous partner (death cap under an oak) carries its
    /// badge on the card.
    let caution: CautionLevel

    var id: String { "\(destination.rawValue)|\(kind.rawValue)" }
    /// Stable hook for UI tests: `association.silver-birch`.
    var accessibilityIdentifier: String { "association.\(destination.rawValue)" }
}

/// The detail page: the entry itself plus its lookalike and partner cards already resolved to
/// destinations.
nonisolated struct InfoPageModel: Equatable {
    let species: ForageSpecies
    let lookalikeCards: [LookalikeCardModel]
    let associationCards: [AssociationCardModel]

    /// How many partner cards the page's strip carries before the rest move to a sheet —
    /// a strip past ten is swiped through, not read.
    static let associationStripLimit = 10

    var associationStripCards: [AssociationCardModel] {
        Array(associationCards.prefix(Self.associationStripLimit))
    }

    /// True when the strip cannot carry every partner, so the page offers the full list.
    var hasMoreAssociations: Bool {
        associationCards.count > Self.associationStripLimit
    }

    var checklist: ChecklistModel? { ChecklistModel(species: species) }
}

/// One find on the map. The pin draws the species' group; the card under the map opens its page.
nonisolated struct FindPinModel: Equatable, Identifiable {
    let id: FindSnapshot.ID
    let coordinate: Coordinate
    let foundAt: Date
    /// `nil` once the species has left the guide: the pin still shows, and opens nothing.
    let speciesID: SpeciesID?
    let commonName: String?
    /// The species' first photo, for the list card; `nil` with the species gone or unphotographed.
    let photoFileName: String?
    let group: ForageGroup?
    /// Colours the pin as the species' card is coloured; `nil` with the species gone.
    let caution: CautionLevel?
}

// MARK: - Factory

/// The only way a `SpeciesID` becomes something on screen.
///
/// Screens ask the factory for a model and construct the view themselves — the factory knows
/// the catalogue, the views know layout, and neither knows the other. Keyed by `SpeciesID`, a
/// compile-time value generated from the catalogue, so a species the catalogue lacks cannot be
/// asked for. A protocol so previews and tests inject a stub without a catalogue.
@MainActor
protocol SpeciesModelFactory {
    /// `nil` for a draft, which the app never lists, or if the enum and the catalogue have
    /// drifted, which the tests do not let ship.
    func createInfoPageModel(id: SpeciesID) -> InfoPageModel?
    func createListingRowModel(id: SpeciesID) -> ListingRowModel?
    /// Takes the `Lookalike` rather than a bare id: the card's text — how to tell them apart —
    /// belongs to the relationship between two species, not to the one it opens.
    func createLookalikeCardModel(_ lookalike: Lookalike) -> LookalikeCardModel
    /// Takes the `Association` for the same reason: its note belongs to the partnership. `nil`
    /// when the partner has no page in the app — a draft — since the card would open nothing.
    func createAssociationCardModel(_ association: Association) -> AssociationCardModel?
    func createFindPinModel(_ find: FindSnapshot) -> FindPinModel
    func createPhotoSuggestionsModel(_ suggestions: PhotoSuggestions) -> PhotoSuggestionsModel
}

struct CatalogueSpeciesModelFactory: SpeciesModelFactory {
    let store: SpeciesStore

    func createInfoPageModel(id: SpeciesID) -> InfoPageModel? {
        guard let species = store.species(for: id) else { return nil }
        return InfoPageModel(
            species: species,
            lookalikeCards: species.lookalikes.map(createLookalikeCardModel),
            associationCards: species.associations.compactMap(createAssociationCardModel)
        )
    }

    func createListingRowModel(id: SpeciesID) -> ListingRowModel? {
        guard let species = store.species(for: id) else { return nil }
        return ListingRowModel(
            speciesID: id,
            photoFileName: species.photos.first?.fileName,
            commonName: species.commonName,
            scientificName: species.scientificName,
            summary: species.summary.text,
            caution: species.caution,
            group: species.group,
            seasonDescription: species.seasonDescription,
            habitats: species.habitats,
            isUnverified: species.draft
        )
    }

    func createLookalikeCardModel(_ lookalike: Lookalike) -> LookalikeCardModel {
        LookalikeCardModel(
            lookalike,
            photoFileName: store.species(for: lookalike.entry)?.photos.first?.fileName
        )
    }

    func createAssociationCardModel(_ association: Association) -> AssociationCardModel? {
        guard let partner = store.species(for: association.entry) else { return nil }
        return AssociationCardModel(
            destination: association.entry,
            kind: association.kind,
            name: partner.commonName,
            scientificName: partner.scientificName,
            photoFileName: partner.photos.first?.fileName,
            note: association.note,
            caution: partner.caution
        )
    }

    func createFindPinModel(_ find: FindSnapshot) -> FindPinModel {
        let species = find.speciesID.flatMap(store.species(for:))
        return FindPinModel(
            id: find.id,
            coordinate: find.coordinate,
            foundAt: find.foundAt,
            speciesID: species == nil ? nil : find.speciesID,
            commonName: species?.commonName,
            photoFileName: species?.photos.first?.fileName,
            group: species?.group,
            caution: species?.caution
        )
    }

    func createPhotoSuggestionsModel(_ suggestions: PhotoSuggestions) -> PhotoSuggestionsModel {
        PhotoSuggestionsModel(suggestions, species: store.species(for:))
    }
}

/// What a view gets if nothing injected a factory: nothing, loudly. A default that quietly
/// produced real content would hide a wiring mistake.
struct UnconfiguredSpeciesModelFactory: SpeciesModelFactory {
    func createInfoPageModel(id: SpeciesID) -> InfoPageModel? { nil }
    func createListingRowModel(id: SpeciesID) -> ListingRowModel? { nil }
    func createLookalikeCardModel(_ lookalike: Lookalike) -> LookalikeCardModel {
        LookalikeCardModel(lookalike)
    }
    func createAssociationCardModel(_ association: Association) -> AssociationCardModel? { nil }
    func createFindPinModel(_ find: FindSnapshot) -> FindPinModel {
        FindPinModel(id: find.id, coordinate: find.coordinate, foundAt: find.foundAt, speciesID: nil, commonName: nil, photoFileName: nil, group: nil, caution: nil)
    }
    func createPhotoSuggestionsModel(_ suggestions: PhotoSuggestions) -> PhotoSuggestionsModel { .empty }
}

extension EnvironmentValues {
    @Entry var speciesModels: any SpeciesModelFactory = UnconfiguredSpeciesModelFactory()
}
