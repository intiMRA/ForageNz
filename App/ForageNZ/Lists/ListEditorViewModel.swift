import Foundation
import Observation

/// What the list editor holds while it is open: the name and icon being typed, and why the
/// last save was refused. Saving goes through `ListsStore`.
@MainActor
@Observable
final class ListEditorViewModel {
    let request: ListsStore.EditorRequest
    var name: String
    var symbolName: String?
    private(set) var isSaving = false
    /// Why the last save was refused, shown in the sheet so the name typed is not lost.
    private(set) var failure: String?

    init(request: ListsStore.EditorRequest, editing list: SpeciesListSnapshot?) {
        self.request = request
        name = list?.name ?? ""
        symbolName = list?.symbolName
    }

    var isEditing: Bool {
        if case .edit = request { true } else { false }
    }

    var canSave: Bool {
        !isSaving && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Claims the save before any waiting starts, so a second tap is refused while the first
    /// is still on its way to the store. `false` when a save is already under way.
    func beginSaving() -> Bool {
        guard canSave else { return false }
        isSaving = true
        return true
    }

    /// Whether the list was saved, so the sheet closes only then. A refused name (blank, or
    /// taken) keeps the sheet open with what was typed and says why.
    func save(to lists: ListsStore) async -> Bool {
        isSaving = true
        failure = nil
        defer { isSaving = false }
        let saved: Bool
        switch request {
        case .create(let species):
            saved = await lists.createList(named: name, symbolName: symbolName, adding: species) != nil
        case .edit(let id):
            saved = await lists.updateList(id, name: name, symbolName: symbolName)
        }
        if !saved {
            failure = lists.errorMessage ?? String(localized: "The list could not be saved. Try again.")
            lists.errorMessage = nil
        }
        return saved
    }
}
