import SwiftUI

struct ListsView: View {
    @Environment(ListsStore.self) private var lists
    @Environment(\.router) private var router
    /// The list a swipe asked to delete, held while the user confirms.
    @State private var pendingDelete: SpeciesListSnapshot?

    var body: some View {
        content
            .navigationTitle("Lists")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    SyncSettingsButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        lists.editorRequest = .create(adding: nil)
                    } label: {
                        Label("New list", systemImage: "plus")
                    }
                    .accessibilityIdentifier("newList")
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch lists.loadState {
        case .idle, .loading:
            ProgressView()
        case .failed(let message):
            ContentUnavailableView {
                Label("Lists unavailable", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try again") {
                    Task { await lists.loadIfNeeded() }
                }
            }
        case .loaded where lists.lists.isEmpty:
            ContentUnavailableView {
                Label("No lists yet", image: "list-add")
            } description: {
                Text("Make a list, then add species to it with the bookmark on any card in the field guide.")
            } actions: {
                Button("New list") {
                    lists.editorRequest = .create(adding: nil)
                }
            }
        case .loaded:
            // A plain List rather than a scroll view: swipe actions only work on List rows.
            // Its own separators, insets and background are off so the rows draw as designed.
            List {
                ForEach(lists.lists) { list in
                    Button {
                        router.push(.list(list.id))
                    } label: {
                        VStack {
                            HStack(spacing: .xSmall) {
                                ListLabel(list: list)
                                Text(list.speciesIDsRaw.count, format: .number)
                                Spacer()
                                Image(.chevronRight)
                                    .accessibilityHidden(true)
                            }
                            Divider()
                        }
                        .frame(minHeight: Layout.minimumTapHeight)
                        .padding(.horizontal, .medium)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityLabel(Text("\(list.name), \(list.speciesIDsRaw.count) species"))
                    .accessibilityIdentifier("list.\(list.name)")
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            pendingDelete = list
                        }
                        Button("Edit") {
                            lists.editorRequest = .edit(list.id)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .confirmationDialog(
                "Delete “\(pendingDelete?.name ?? "")”?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete list", role: .destructive) {
                    if let pendingDelete {
                        Task { await lists.deleteList(pendingDelete.id) }
                    }
                    pendingDelete = nil
                }
            } message: {
                Text("The species stay in the guide.")
            }
        }
    }
}
