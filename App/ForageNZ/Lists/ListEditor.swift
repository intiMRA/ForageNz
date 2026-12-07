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
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("saveList")
                }
            }
        }
    }

    private var title: LocalizedStringKey {
        if case .edit = request { "Edit list" } else { "New list" }
    }

    private func save() {
        let (entered, symbol) = (name, symbolName)
        dismiss()
        Task {
            switch request {
            case .create(let species):
                await lists.createList(named: entered, symbolName: symbol, adding: species)
            case .edit(let id):
                await lists.updateList(id, name: entered, symbolName: symbol)
            }
        }
    }
}
