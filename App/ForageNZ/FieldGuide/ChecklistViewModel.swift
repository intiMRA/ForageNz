import Foundation
import Observation

/// The "Before you eat" checklist of one species, grouped into the sections the sheet shows.
nonisolated struct ChecklistModel: Equatable {
    struct Item: Equatable, Identifiable {
        /// The check's position in the entry's `checks`.
        let id: Int
        let text: String
        /// The lookalike a rule-out check is about, so its row can name it.
        let lookalike: Lookalike?
    }

    struct Section: Equatable, Identifiable {
        let kind: FieldCheckKind
        let items: [Item]

        var id: FieldCheckKind { kind }
    }

    let speciesName: String
    let sections: [Section]

    var itemCount: Int { sections.reduce(0) { $0 + $1.items.count } }

    /// `nil` for an entry with no checks, and for one nobody eats: a checklist that ends in
    /// "you've checked everything" has no place on a do-not-eat page.
    init?(species: ForageSpecies) {
        guard species.caution.isHarvestable, !species.checks.isEmpty else { return nil }
        let items = species.checks.enumerated().map { index, check in
            var lookalike: Lookalike?
            if case .ruleOut(let entry, _) = check {
                lookalike = species.lookalikes.first { $0.entry == entry }
            }
            return (kind: check.kind, item: Item(id: index, text: check.text.text, lookalike: lookalike))
        }
        speciesName = species.commonName
        sections = FieldCheckKind.allCases.compactMap { kind in
            let inKind = items.filter { $0.kind == kind }.map(\.item)
            return inKind.isEmpty ? nil : Section(kind: kind, items: inKind)
        }
    }
}

/// What has been ticked so far. Owned by the open sheet, so ticks never outlive it: a list
/// ticked last week must not carry over to a different plant.
@MainActor
@Observable
final class ChecklistViewModel {
    let model: ChecklistModel
    private(set) var checked: Set<ChecklistModel.Item.ID> = []

    init(model: ChecklistModel) {
        self.model = model
    }

    var isComplete: Bool { checked.count == model.itemCount }

    func isChecked(_ id: ChecklistModel.Item.ID) -> Bool {
        checked.contains(id)
    }

    func toggle(_ id: ChecklistModel.Item.ID) {
        if checked.remove(id) == nil {
            checked.insert(id)
        }
    }
}
