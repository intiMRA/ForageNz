import Foundation
import Testing

@testable import ForageNZ

private let hemlock = Lookalike(name: "Hemlock", risk: .deadly, howToTell: "Blotched stem.", entry: .hemlock)

private func makeSpecies(caution: CautionLevel = .careRequired, checks: [FieldCheck]) -> ForageSpecies {
    ForageSpecies(
        id: "wild-fennel", commonName: "Wild fennel", scientificName: "Foeniculum vulgare",
        group: .herbs, origin: .pest, caution: caution,
        summary: "Aniseed.", habitat: "Verges.", habitats: [.disturbed],
        identification: "Feathery.", edibleParts: "Fronds.", preparation: "Raw.",
        lookalikes: [hemlock], checks: checks
    )
}

private let fennelChecks = [
    FieldCheck(kind: .safety, text: "Not from a sprayed verge."),
    FieldCheck(kind: .lookalike, text: "Smells of aniseed when crushed.", lookalike: .hemlock),
    FieldCheck(kind: .identify, text: "Thread-like leaves.")
]

@Suite("Before you eat checklist")
@MainActor
struct ChecklistViewModelTests {
    @Test("Checks are grouped in section order, keeping each check's position as its id")
    func groupsBySectionOrder() throws {
        let model = try #require(ChecklistModel(species: makeSpecies(checks: fennelChecks)))
        #expect(model.sections.map(\.kind) == [.identify, .lookalike, .safety])
        #expect(model.sections.map { $0.items.map(\.id) } == [[2], [1], [0]])
        #expect(model.itemCount == 3)
    }

    @Test("A rule-out check carries the lookalike card it names")
    func ruleOutNamesItsLookalike() throws {
        let model = try #require(ChecklistModel(species: makeSpecies(checks: fennelChecks)))
        let ruleOut = try #require(model.sections.first { $0.kind == .lookalike }?.items.first)
        #expect(ruleOut.lookalike == hemlock)
        #expect(model.sections.first?.items.first?.lookalike == nil)
    }

    @Test("No checklist without checks, or on a page nobody eats")
    func noChecklist() {
        #expect(ChecklistModel(species: makeSpecies(checks: [])) == nil)
        #expect(ChecklistModel(species: makeSpecies(caution: .doNotEat, checks: fennelChecks)) == nil)
    }

    @Test("Ticking every check completes the list, and unticking one undoes it")
    func tickingCompletes() throws {
        let viewModel = ChecklistViewModel(model: try #require(ChecklistModel(species: makeSpecies(checks: fennelChecks))))
        #expect(!viewModel.isComplete)

        viewModel.toggle(0)
        viewModel.toggle(1)
        #expect(viewModel.isChecked(1))
        #expect(!viewModel.isComplete)

        viewModel.toggle(2)
        #expect(viewModel.isComplete)

        viewModel.toggle(1)
        #expect(!viewModel.isChecked(1))
        #expect(!viewModel.isComplete)
        #expect(viewModel.checked == [0, 2])
    }

    @Test("A new sheet starts with nothing ticked")
    func newSheetStartsEmpty() throws {
        let model = try #require(ChecklistModel(species: makeSpecies(checks: fennelChecks)))
        let first = ChecklistViewModel(model: model)
        first.toggle(0)
        #expect(ChecklistViewModel(model: model).checked.isEmpty)
    }
}
