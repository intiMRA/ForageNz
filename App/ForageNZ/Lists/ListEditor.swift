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
    @Environment(ListsStore.self) private var lists
    @Environment(\.dismiss) private var dismiss

    @State private var viewModel: ListEditorViewModel

    init(request: ListsStore.EditorRequest, editing list: SpeciesListSnapshot?) {
        _viewModel = State(initialValue: ListEditorViewModel(request: request, editing: list))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: .xxSmall) {
                    HStack {
                        // Drawn here rather than with `.roundedBorder`, whose border keeps the
                        // system field's fixed height and ignores the minimum height.
                        TextField("Name", text: $viewModel.name)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, .small)
                            .frame(minHeight: Layout.minimumTapHeight)
                            .background(.background, in: Layout.rowCardShape)
                            .overlay(Layout.rowCardShape.stroke(.separator))
                            .accessibilityIdentifier("listName")
                        Spacer()
                        NavigationLink {
                            ListSymbolPicker(selection: $viewModel.symbolName)
                        } label: {
                            HStack(spacing: .xSmall) {
                                if let symbolName = viewModel.symbolName {
                                    Image(systemName: symbolName)
                                        .icon(size: .standard, color: .primary)
                                    Button {
                                        viewModel.symbolName = nil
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

                    if let failure = viewModel.failure {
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
                        guard viewModel.beginSaving() else { return }
                        Task {
                            if await viewModel.save(to: lists) { dismiss() }
                        }
                    }
                    .disabled(!viewModel.canSave)
                    .accessibilityIdentifier("saveList")
                }
            }
        }
    }

    private var title: LocalizedStringKey {
        viewModel.isEditing ? "Edit list" : "New list"
    }
}
