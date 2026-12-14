import Foundation
import Testing

@testable import ForageNZ

private final class FixtureBundleToken {}

private struct FixtureCase: Decodable {
    let `case`: String
    let bioclip2: [ScoredName]
    let waikato: [ScoredName]
}

private struct FixtureFile: Decodable {
    let cases: [FixtureCase]
}

/// Recorded model answers for bake-off photos, written by `Tools/model_bakeoff.py fixtures`.
private func recordedPhoto(_ name: String) throws -> PhotoScores {
    let url = try #require(Bundle(for: FixtureBundleToken.self).url(forResource: "identifier-cases", withExtension: "json"))
    let file = try JSONDecoder().decode(FixtureFile.self, from: Data(contentsOf: url))
    let fixture = try #require(file.cases.first { $0.case == name }, "no fixture case \(name)")
    return PhotoScores(bioclip: fixture.bioclip2, waikato: fixture.waikato)
}

private func shippedCatalogue() async throws -> IdentifierCatalogue {
    IdentifierCatalogue(species: try await BundledSpeciesRepository().loadSpecies())
}

private func name(_ name: String, _ score: Double, kingdom: IdentifierKingdom = .plantae, taxa: [Int] = []) -> ScoredName {
    ScoredName(name: name, score: score, kingdom: kingdom, taxa: taxa)
}

private func makeSpecies(
    id: SpeciesID,
    scientificName: String,
    group: ForageGroup = .greens,
    caution: CautionLevel = .straightforward,
    months: [ForageMonth] = [],
    moreImagesURL: URL? = nil,
    draft: Bool = false
) -> ForageSpecies {
    ForageSpecies(
        id: id.rawValue,
        commonName: "Plant",
        scientificName: scientificName,
        group: group,
        origin: .introduced,
        caution: caution,
        months: months,
        summary: "A plant.",
        habitat: "Ground.",
        identification: "Green.",
        edibleParts: "Leaves.",
        preparation: "Boil.",
        moreImagesURL: moreImagesURL,
        draft: draft
    )
}

private let rules = SuggestionRules()

@Suite("Photo suggestion rules on recorded bake-off photos")
struct IdentifierRecordedPhotoTests {
    private func suggest(_ fixture: String, ordering: SuggestionOrdering = .bestMatchFirst) async throws -> PhotoSuggestions {
        rules.suggest(from: [try recordedPhoto(fixture)], catalogue: try await shippedCatalogue(), ordering: ordering)
    }

    @Test("Both models sure of karaka: listed, flagged do-not-eat, not repeated as a danger")
    func karakaAgreed() async throws {
        let result = try await suggest("karaka-agreed")
        #expect(result.basis == .bothModels)
        #expect(result.matches == [Suggestion(species: .karaka, isDoNotEat: true, isOutOfSeason: false)])
        #expect(!result.dangers.contains(.karaka))
    }

    @Test("BioCLIP 2's first guess loses to the one species both models share")
    func sharedBeatsTopGuess() async throws {
        let result = try await suggest("karaka-over-macadamia")
        #expect(result.basis == .bothModels)
        #expect(result.matches.map(\.species) == [.karaka])
    }

    @Test("Hemlock read as celery at 0.16: no match, but hemlock warned of from Waikato's top 5")
    func hemlockUnmatched() async throws {
        let result = try await suggest("hemlock-unmatched")
        #expect(result.basis == .none)
        #expect(result.matches.isEmpty)
        #expect(result.dangers.first == .hemlock)
    }

    @Test("Models agreeing on a plant the guide lacks give no match, and BioCLIP 2 does not step in")
    func agreedStranger() async throws {
        let result = try await suggest("hemlock-stranger")
        #expect(result.basis == .none)
        #expect(result.matches.isEmpty)
        #expect(result.dangers == [.hemlock])
    }

    @Test("A downy milk cap read as fairy ring still carries the milk cap's warning")
    func downyMilkCap() async throws {
        let result = try await suggest("downy-milk-cap-as-fairy-ring")
        #expect(result.matches.map(\.species) == [.fairyRingChampignon])
        #expect(result.dangers == [.downyMilkCap])
    }

    @Test("A death cap no model agrees on is warned of, however low its score")
    func deathCap() async throws {
        let result = try await suggest("death-cap-unmatched")
        #expect(result.matches.isEmpty)
        #expect(result.dangers.contains(.deathCap))
    }

    @Test("BioCLIP 2 alone at 0.98 lists its top 5 guide entries; hemlock in Waikato's list is warned of")
    func alexandersAlone() async throws {
        let result = try await suggest("alexanders-bioclip-alone")
        #expect(result.basis == .bioclipAlone)
        #expect(result.matches.map(\.species) == [.alexanders, .portugueseAngelica, .goutweed, .celery])
        #expect(result.matches.first { $0.species == .portugueseAngelica }?.isDoNotEat == true)
        #expect(result.dangers == [.hemlock])
    }

    @Test("A mushroom guess answers alone above 0.95 and not at 0.93")
    func mushroomBar() async throws {
        let above = try await suggest("coconut-milkcap-bioclip-alone")
        #expect(above.basis == .bioclipAlone)
        #expect(above.matches.first?.species == .coconutMilkcap)

        let below = try await suggest("coconut-milkcap-below-bar")
        #expect(below.basis == .none)
        #expect(below.matches.isEmpty)
    }

    @Test("A seaweed guess answers alone at 0.82")
    func seaweedBar() async throws {
        let result = try await suggest("sea-lettuce-bioclip-alone")
        #expect(result.basis == .bioclipAlone)
        #expect(result.matches.map(\.species) == [.broadleafSeaLettuce, .colesKarengo])
    }

    @Test("A plant not in the guide can be named as the guide entry both models confuse it with")
    func strangerAsManuka() async throws {
        let result = try await suggest("stranger-as-manuka")
        #expect(result.matches.map(\.species) == [.manuka])
    }
}

@Suite("Photo suggestion rules")
struct SuggestionRulesTests {
    private let catalogue = IdentifierCatalogue(species: [
        makeSpecies(id: .alexanders, scientificName: "Smyrnium olusatrum", months: [.september, .october]),
        makeSpecies(id: .celery, scientificName: "Apium graveolens", months: [.january]),
        makeSpecies(id: .hemlock, scientificName: "Conium maculatum", caution: .doNotEat),
        makeSpecies(id: .coconutMilkcap, scientificName: "Lactarius glyciosmus", group: .fungi),
        makeSpecies(id: .broadleafSeaLettuce, scientificName: "Ulva lactuca", group: .seaweed),
    ])

    @Test("A shared name is kept at a geometric mean of 0.2 and dropped just under it")
    func sharedCut() {
        let kept = rules.suggest(
            from: [PhotoScores(bioclip: [name("smyrnium olusatrum", 0.4)], waikato: [name("smyrnium olusatrum", 0.1)])],
            catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(kept.matches.map(\.species) == [.alexanders])

        let dropped = rules.suggest(
            from: [PhotoScores(bioclip: [name("smyrnium olusatrum", 0.4)], waikato: [name("smyrnium olusatrum", 0.099)])],
            catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(dropped.basis == .none)
    }

    @Test("Shared names are ranked by geometric mean, not by either model's order")
    func sharedRanking() {
        let photo = PhotoScores(
            bioclip: [name("apium graveolens", 0.5), name("smyrnium olusatrum", 0.4)],
            waikato: [name("smyrnium olusatrum", 0.6), name("apium graveolens", 0.2)])
        let result = rules.suggest(from: [photo], catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(result.matches.map(\.species) == [.alexanders, .celery])
    }

    @Test("A name below Waikato's top 3 does not count as shared")
    func sharedRankLimit() {
        let photo = PhotoScores(
            bioclip: [name("smyrnium olusatrum", 0.6)],
            waikato: [name("a b", 0.3), name("c d", 0.2), name("e f", 0.2), name("smyrnium olusatrum", 0.2)])
        let result = rules.suggest(from: [photo], catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(result.basis == .none)
    }

    @Test("Names match across models by a shared iNaturalist taxon when the spellings differ")
    func sharedByTaxon() {
        let photo = PhotoScores(
            bioclip: [name("smyrnium olusatrum", 0.5, taxa: [68007])],
            waikato: [name("smyrnium perfoliatum", 0.5, taxa: [68007])])
        let result = rules.suggest(from: [photo], catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(result.basis == .bothModels)
        #expect(result.matches.map(\.species) == [.alexanders])
    }

    @Test("BioCLIP 2's bar depends on what its top guess is", arguments: [
        (ScoredName(name: "lactarius glyciosmus", score: 0.95, kingdom: .fungi, taxa: []), true),
        (ScoredName(name: "lactarius glyciosmus", score: 0.949, kingdom: .fungi, taxa: []), false),
        (ScoredName(name: "ulva lactuca", score: 0.8, kingdom: .plantae, taxa: []), true),
        (ScoredName(name: "ulva lactuca", score: 0.799, kingdom: .plantae, taxa: []), false),
        (ScoredName(name: "apium graveolens", score: 0.8, kingdom: .plantae, taxa: []), true),
        (ScoredName(name: "apium graveolens", score: 0.799, kingdom: .plantae, taxa: []), false),
    ])
    func fallbackBar(top: ScoredName, answers: Bool) {
        let result = rules.suggest(from: [PhotoScores(bioclip: [top], waikato: [])], catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(result.basis == (answers ? .bioclipAlone : .none))
    }

    @Test("The guide's group beats a model's kingdom: a guide mushroom filed under Chromista needs 0.95")
    func groupBeatsKingdom() {
        let photo = PhotoScores(bioclip: [name("lactarius glyciosmus", 0.9, kingdom: .chromista)], waikato: [])
        #expect(rules.suggest(from: [photo], catalogue: catalogue, ordering: .bestMatchFirst).basis == .none)
    }

    @Test("A name the guide lacks takes its bar from the model's kingdom")
    func kingdomBar() {
        let mushroom = PhotoScores(bioclip: [name("x y", 0.9, kingdom: .fungi), name("apium graveolens", 0.05)], waikato: [])
        #expect(rules.suggest(from: [mushroom], catalogue: catalogue, ordering: .bestMatchFirst).basis == .none)

        let seaweed = PhotoScores(bioclip: [name("x y", 0.85, kingdom: .chromista), name("apium graveolens", 0.05)], waikato: [])
        let result = rules.suggest(from: [seaweed], catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(result.matches.map(\.species) == [.celery])
    }

    @Test("Waikato never answers alone")
    func waikatoAlone() {
        let photo = PhotoScores(bioclip: [name("x y", 0.1)], waikato: [name("apium graveolens", 0.99)])
        let result = rules.suggest(from: [photo], catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(result.basis == .none)
        #expect(result.matches.isEmpty)
    }

    @Test("Scores are averaged over the photos, a name missing from one photo counting as 0")
    func averaging() {
        let first = PhotoScores(bioclip: [name("apium graveolens", 0.9)], waikato: [])
        let second = PhotoScores(bioclip: [name("apium graveolens", 0.7)], waikato: [])
        let third = PhotoScores(bioclip: [name("smyrnium olusatrum", 0.9)], waikato: [])
        #expect(rules.suggest(from: [first, second], catalogue: catalogue, ordering: .bestMatchFirst).basis == .bioclipAlone)
        #expect(rules.suggest(from: [first, second, third], catalogue: catalogue, ordering: .bestMatchFirst).basis == .none)
    }

    @Test("Duplicate rows for one name in a photo are added together")
    func duplicateRows() {
        let photo = PhotoScores(bioclip: [name("apium graveolens", 0.5), name("apium graveolens", 0.35)], waikato: [])
        #expect(rules.suggest(from: [photo], catalogue: catalogue, ordering: .bestMatchFirst).basis == .bioclipAlone)
    }

    @Test("No photos, no match")
    func noPhotos() {
        let result = rules.suggest(from: [], catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(result == PhotoSuggestions(basis: .none, matches: [], dangers: []))
    }

    @Test("A do-not-eat species is warned of anywhere in either top 5, and not below it")
    func dangerRankLimit() {
        let filler = (1...4).map { name("filler \($0)", 0.01) }
        let inside = PhotoScores(bioclip: [name("x y", 0.5)] + filler.dropLast() + [name("conium maculatum", 0.001)], waikato: [])
        #expect(rules.suggest(from: [inside], catalogue: catalogue, ordering: .bestMatchFirst).dangers == [.hemlock])

        let outside = PhotoScores(bioclip: [name("x y", 0.5)] + filler + [name("conium maculatum", 0.001)], waikato: [])
        #expect(rules.suggest(from: [outside], catalogue: catalogue, ordering: .bestMatchFirst).dangers.isEmpty)
    }

    @Test("A do-not-eat plant filling one photo of three is warned of, though averaging would drop it")
    func dangerInOnePhoto() {
        let filler = (1...5).map { name("filler \($0)", 0.1) }
        let onePhoto = PhotoScores(bioclip: [name("conium maculatum", 0.2)] + filler, waikato: [])
        let others = PhotoScores(bioclip: filler.map { name($0.name, 0.3) }, waikato: [])
        let result = rules.suggest(from: [onePhoto, others, others], catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(result.dangers == [.hemlock])
    }

    @Test("A psychoactive species in either top 5 is listed among the dangers")
    func psychoactiveDanger() {
        let withLibertyCap = IdentifierCatalogue(species: [
            makeSpecies(id: .libertyCap, scientificName: "Psilocybe semilanceata", group: .fungi, caution: .psychoactive)
        ])
        let photo = PhotoScores(bioclip: [name("x y", 0.5), name("psilocybe semilanceata", 0.01, kingdom: .fungi)], waikato: [])
        #expect(rules.suggest(from: [photo], catalogue: withLibertyCap, ordering: .bestMatchFirst).dangers == [.libertyCap])
    }

    @Test("Opened from In season, out-of-season matches move below and are labelled")
    func inSeasonOrdering() {
        let photo = PhotoScores(
            bioclip: [name("apium graveolens", 0.6), name("smyrnium olusatrum", 0.5)],
            waikato: [name("apium graveolens", 0.6), name("smyrnium olusatrum", 0.5)])
        let result = rules.suggest(from: [photo], catalogue: catalogue, ordering: .inSeasonFirst(.october))
        #expect(result.matches == [
            Suggestion(species: .alexanders, isDoNotEat: false, isOutOfSeason: false),
            Suggestion(species: .celery, isDoNotEat: false, isOutOfSeason: true),
        ])

        let fieldGuide = rules.suggest(from: [photo], catalogue: catalogue, ordering: .bestMatchFirst)
        #expect(fieldGuide.matches.map(\.species) == [.celery, .alexanders])
        #expect(fieldGuide.matches.allSatisfy { !$0.isOutOfSeason })
    }
}

@Suite("Identifier names and catalogue lookup")
struct IdentifierCatalogueTests {
    @Test("Names fold to genus and epithet the way the bake-off tool folds them", arguments: [
        ("Abelia × grandiflora", "abelia grandiflora"),
        ("Dicranoloma dicarpum Paris, 1904", "dicranoloma dicarpum"),
        ("Rubus fruticosus subsp. ulmifolius", "rubus fruticosus"),
        ("Brassica x napus", "brassica napus"),
        ("Pyropia  plicata", "pyropia plicata"),
        ("Cortinarius archeri", "cortinarius archeri"),
        ("Pratia angulata\u{00A0}Hook.", "pratia angulata"),
        ("Coprosma ×cunninghamii", "coprosma cunninghamii"),
    ])
    func folding(raw: String, folded: String) {
        #expect(raw.foldedSpeciesName == folded)
    }

    @Test("An entry is found by scientific name, then by the taxon on its iNaturalist link")
    func lookup() {
        let catalogue = IdentifierCatalogue(species: [
            makeSpecies(id: .alexanders, scientificName: "Smyrnium olusatrum"),
            makeSpecies(id: .celery, scientificName: "Apium graveolens",
                        moreImagesURL: URL(string: "https://inaturalist.nz/taxa/58788")),
        ])
        #expect(catalogue.entries(for: name("smyrnium olusatrum", 1)).map(\.id) == [.alexanders])
        #expect(catalogue.entries(for: name("apium dulce", 1, taxa: [1, 58788])).map(\.id) == [.celery])
        #expect(catalogue.entries(for: name("apium dulce", 1, taxa: [1])).isEmpty)
    }

    @Test("A species name finds every subspecies entry")
    func subspecies() {
        let catalogue = IdentifierCatalogue(species: [
            makeSpecies(id: .austrianPine, scientificName: "Pinus nigra nigra"),
            makeSpecies(id: .corsicanPine, scientificName: "Pinus nigra laricio"),
        ])
        #expect(catalogue.entries(for: name("pinus nigra", 1)).map(\.id)
                == [.austrianPine, .corsicanPine])
    }

    @Test("Drafts are never suggested")
    func draftsHidden() {
        let catalogue = IdentifierCatalogue(species: [makeSpecies(id: .grape, scientificName: "Vitis vinifera", draft: true)])
        #expect(catalogue.entries(for: name("vitis vinifera", 1)).isEmpty)
    }

    @Test("Every shipped entry is findable by its own scientific name")
    func shippedEntriesFindable() async throws {
        let species = try await BundledSpeciesRepository().loadSpecies().filter { !$0.draft }
        let catalogue = IdentifierCatalogue(species: species)
        let unfound = species.filter { entry in
            !catalogue.entries(for: name(entry.scientificName.foldedSpeciesName, 1)).contains { $0.id.rawValue == entry.id }
        }
        #expect(unfound.map(\.id) == [])
    }
}
