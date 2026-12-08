import Dependencies
import Foundation
import Testing

@testable import ForageNZ

@Suite("List editor view model")
@MainActor
struct ListEditorViewModelTests {
    private func makeStore() -> ListsStore {
        withDependencies { $0.speciesListsRepository = InMemoryUserDataRepository() } operation: { ListsStore() }
    }

    @Test("A new list starts blank and cannot be saved until it has a name")
    func blankNameCannotBeSaved() {
        let viewModel = ListEditorViewModel(request: .create(adding: nil), editing: nil)
        #expect(!viewModel.isEditing)
        #expect(!viewModel.canSave)

        viewModel.name = "   "
        #expect(!viewModel.canSave)

        viewModel.name = "Wanted"
        #expect(viewModel.canSave)
    }

    @Test("A second tap on Save is refused while the first is under way")
    func secondTapIsRefused() {
        let viewModel = ListEditorViewModel(request: .create(adding: nil), editing: nil)
        viewModel.name = "Wanted"

        #expect(viewModel.beginSaving())
        #expect(viewModel.isSaving)
        #expect(!viewModel.canSave)
        #expect(!viewModel.beginSaving())
    }

    @Test("Editing starts from the list's name and icon")
    func editingStartsFromTheList() {
        let list = SpeciesListSnapshot(id: UUID(), name: "Wanted", createdAt: .now, speciesIDsRaw: [], symbolName: "leaf")
        let viewModel = ListEditorViewModel(request: .edit(list.id), editing: list)

        #expect(viewModel.isEditing)
        #expect(viewModel.name == "Wanted")
        #expect(viewModel.symbolName == "leaf")
    }

    @Test("Saving a new list creates it with the name and icon typed")
    func savingCreatesTheList() async {
        let store = makeStore()
        let viewModel = ListEditorViewModel(request: .create(adding: nil), editing: nil)
        viewModel.name = "Wanted"
        viewModel.symbolName = "leaf"

        let saved = await viewModel.save(to: store)

        #expect(saved)
        #expect(viewModel.failure == nil)
        #expect(!viewModel.isSaving)
        #expect(store.lists.map(\.name) == ["Wanted"])
        #expect(store.lists.first?.symbolName == "leaf")
    }

    @Test("A taken name is refused with the reason, and what was typed is kept")
    func takenNameIsRefused() async {
        let store = makeStore()
        await store.createList(named: "Wanted")
        let viewModel = ListEditorViewModel(request: .create(adding: nil), editing: nil)
        viewModel.name = "wanted"

        let saved = await viewModel.save(to: store)

        #expect(!saved)
        #expect(viewModel.failure == UserDataError.duplicateListName.userMessage)
        #expect(viewModel.name == "wanted")
        #expect(viewModel.canSave)
        // The sheet shows the reason itself, so the screen behind it must not show it again.
        #expect(store.errorMessage == nil)
        #expect(store.lists.count == 1)
    }

    @Test("Saving an edit renames the list")
    func savingAnEditRenames() async throws {
        let store = makeStore()
        let list = try #require(await store.createList(named: "Wanted"))
        let viewModel = ListEditorViewModel(request: .edit(list.id), editing: list)
        viewModel.name = "Found"

        let saved = await viewModel.save(to: store)

        #expect(saved)
        #expect(store.lists.map(\.name) == ["Found"])
    }
}
