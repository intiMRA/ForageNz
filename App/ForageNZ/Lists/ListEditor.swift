import SwiftUI

extension View {
    /// Hosts the one editor for creating and editing lists, driven by
    /// `ListsStore.editorRequest`. Installed once, on the root view.
    func listEditor() -> some View {
        modifier(ListEditorHost())
    }
}

private struct ListEditorHost: ViewModifier {
    @Environment(ListsStore.self) private var lists

    func body(content: Content) -> some View {
        @Bindable var lists = lists
        content
            .sheet(item: $lists.editorRequest) { request in
                ListEditor(request: request, editing: editedList(request))
            }
            .alert(
                "Couldn’t update your lists",
                isPresented: Binding(
                    get: { lists.errorMessage != nil },
                    set: { if !$0 { lists.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(lists.errorMessage ?? "")
            }
    }

    private func editedList(_ request: ListsStore.EditorRequest) -> SpeciesListSnapshot? {
        guard case .edit(let id) = request else { return nil }
        return lists.list(id: id)
    }
}

private struct ListEditor: View {
    let request: ListsStore.EditorRequest

    @Environment(ListsStore.self) private var lists
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var symbolName: String?
    @State private var isSaving = false
    /// Why the last save was refused, shown in the sheet so the name typed is not lost.
    @State private var failure: String?

    init(request: ListsStore.EditorRequest, editing list: SpeciesListSnapshot?) {
        self.request = request
        _name = State(initialValue: list?.name ?? "")
        _symbolName = State(initialValue: list?.symbolName)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: .xxSmall) {
                    HStack {
                        // Drawn here rather than with `.roundedBorder`, whose border keeps the
                        // system field's fixed height and ignores the minimum height.
                        TextField("Name", text: $name)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, .small)
                            .frame(minHeight: Layout.minimumTapHeight)
                            .background(.background, in: Layout.rowCardShape)
                            .overlay(Layout.rowCardShape.stroke(.separator))
                            .accessibilityIdentifier("listName")
                        Spacer()
                        NavigationLink {
                            ListSymbolPicker(selection: $symbolName)
                        } label: {
                            HStack(spacing: .xSmall) {
                                if let symbolName {
                                    Image(systemName: symbolName)
                                        .icon(size: .standard, color: .primary)
                                    Button {
                                        self.symbolName = nil
                                    }
                                    label: {
                                        Image(systemName: "minus.circle")
                                            .icon(size: .small, color: .cautionDanger)
                                            .frame(width: Layout.minimumTapHeight, height: Layout.minimumTapHeight)
                                            .contentShape(.rect)
                                    }
                                    .accessibilityLabel(Text("Remove icon"))
                                    .accessibilityIdentifier("removeListIcon")
                                }
                                else {
                                    Image(systemName: "plus")
                                        .icon(size: .small, color: .primary)
                                    Text("Icon")
                                        .bold()
                                }
                            }
                        }
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("chooseListIcon")
                    }

                    if let failure {
                        Text(failure)
                            .font(.footnote)
                            .foregroundStyle(.cautionDanger)
                            .accessibilityIdentifier("listEditorError")
                    }
                }
                .padding(.horizontal, .medium)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(isSaving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("saveList")
                }
            }
        }
    }

    private var title: LocalizedStringKey {
        if case .edit = request { "Edit list" } else { "New list" }
    }

    /// Closes only once the list is saved. A refused name (blank, or taken) keeps the sheet
    /// open with what was typed and says why, instead of closing and losing it.
    private func save() {
        let (entered, symbol) = (name, symbolName)
        isSaving = true
        failure = nil
        Task {
            let saved: Bool
            switch request {
            case .create(let species):
                saved = await lists.createList(named: entered, symbolName: symbol, adding: species) != nil
            case .edit(let id):
                saved = await lists.updateList(id, name: entered, symbolName: symbol)
            }
            isSaving = false
            if saved {
                dismiss()
            } else {
                failure = lists.errorMessage ?? String(localized: "The list could not be saved. Try again.")
                lists.errorMessage = nil
            }
        }
    }
}
