import Foundation
import Testing

@testable import ForageNZ

private func makeSpecies(id: String, commonName: String, habitats: [Habitat] = []) -> ForageSpecies {
    ForageSpecies(
        id: id,
        commonName: commonName,
        scientificName: "Testus \(id)",
        group: .greens,
        origin: .introduced,
        caution: .straightforward,
        months: [],
        summary: "A plant.",
        habitat: "Ground.",
        habitats: habitats,
        identification: "Green.",
        edibleParts: "Leaves.",
        preparation: "Boil."
    )
}

@Suite("Field guide view model")
@MainActor
struct BrowseViewModelTests {
    private let species = [
        makeSpecies(id: "dandelion", commonName: "Dandelion", habitats: [.grassland]),
        makeSpecies(id: "kawakawa", commonName: "Kawakawa", habitats: [.forest])
    ]

    private func makeViewModel(
        canRead: Bool = true,
        reading: SpeciesSearch? = nil
    ) -> BrowseViewModel {
        BrowseViewModel(read: { _, _ in reading }, canRead: { canRead })
    }

    /// More turns of the main actor than a stubbed read needs to finish.
    private static let turnsToSettle = 100

    /// Lets the read started by `readPlainWords` finish; it runs on the main actor. Bounded,
    /// so a view model that never finishes fails the test and does not hang the suite.
    private func finishReading(_ viewModel: BrowseViewModel) async {
        for _ in 0..<Self.turnsToSettle where viewModel.isReading {
            await Task.yield()
        }
        #expect(!viewModel.isReading, "the read did not finish")
    }

    /// Gives a cancelled read every chance to deliver an answer it should not.
    private func letCancelledReadRun() async {
        for _ in 0..<Self.turnsToSettle { await Task.yield() }
    }

    private func shownIDs(_ viewModel: BrowseViewModel) -> [String] {
        viewModel.searchAndResults(in: species, index: SpeciesSearch.Index(species), currentMonth: .june)
            .results.map(\.id)
    }

    @Test("Typing filters the catalogue by the words typed")
    func typedSearch() {
        let viewModel = makeViewModel()
        #expect(shownIDs(viewModel) == ["dandelion", "kawakawa"])

        viewModel.filter.query = "kawa"
        #expect(shownIDs(viewModel) == ["kawakawa"])
    }

    @Test("Plain words are offered for a sentence or an empty result, only where the model runs")
    func offersPlainWords() {
        let viewModel = makeViewModel()
        #expect(!viewModel.offersPlainWords(foundNothing: true), "nothing typed")

        viewModel.filter.query = "kawa"
        #expect(!viewModel.offersPlainWords(foundNothing: false), "a short query that found something")
        #expect(viewModel.offersPlainWords(foundNothing: true))

        viewModel.filter.query = "plants that grow on grass"
        #expect(viewModel.offersPlainWords(foundNothing: false))

        let withoutModel = makeViewModel(canRead: false)
        withoutModel.filter.query = "plants that grow on grass"
        #expect(!withoutModel.offersPlainWords(foundNothing: true))
    }

    @Test("A reading replaces the typed search until the query is edited")
    func readingApplies() async {
        let viewModel = makeViewModel(reading: SpeciesSearch(terms: [], habitats: [.grassland]))
        viewModel.filter.query = "plants that grow on grass"
        #expect(shownIDs(viewModel).isEmpty)

        viewModel.readPlainWords(currentMonth: .june)
        #expect(viewModel.isReading)
        await finishReading(viewModel)

        #expect(viewModel.currentReading != nil)
        #expect(viewModel.note == nil)
        #expect(shownIDs(viewModel) == ["dandelion"])
        #expect(!viewModel.offersPlainWords(foundNothing: false), "already read")

        viewModel.filter.query = "plants that grow on grass or sand"
        #expect(viewModel.currentReading == nil)
    }

    @Test("A reading whose words match nothing falls back to its filters alone")
    func readingFallsBackToFilters() async {
        let viewModel = makeViewModel(reading: SpeciesSearch(terms: ["plants"], habitats: [.forest]))
        viewModel.filter.query = "plants in the forest"

        viewModel.readPlainWords(currentMonth: .june)
        await finishReading(viewModel)

        #expect(shownIDs(viewModel) == ["kawakawa"])
    }

    @Test("A query the model cannot read says so and keeps the word matches")
    func unreadableQuery() async {
        let viewModel = makeViewModel(reading: nil)
        viewModel.filter.query = "dandelion please"

        viewModel.readPlainWords(currentMonth: .june)
        await finishReading(viewModel)

        #expect(viewModel.currentReading == nil)
        #expect(viewModel.note != nil)

        viewModel.filter.query = "dandelion"
        #expect(viewModel.note == nil, "the note belongs to the query that was tried")
    }

    @Test("Editing the query while it is being read stops the read and drops its answer")
    func editingStopsTheRead() async {
        let viewModel = makeViewModel(reading: SpeciesSearch(terms: [], habitats: [.grassland]))
        viewModel.filter.query = "plants that grow on grass"
        viewModel.readPlainWords(currentMonth: .june)

        viewModel.filter.query = "kawa"
        viewModel.queryChanged()
        #expect(!viewModel.isReading)
        await letCancelledReadRun()

        #expect(viewModel.currentReading == nil)
        #expect(viewModel.note == nil)
        #expect(shownIDs(viewModel) == ["kawakawa"])
    }
}
