import DesignLibrary
import SwiftUI

/// One list's species, laid out and filtered like the field guide.
struct ListDetailView: View {
    let listID: SpeciesListSnapshot.ID

    @Environment(ListsStore.self) private var lists
    @Environment(SpeciesStore.self) private var store

    @State private var filter = SpeciesFilter()
    @State private var showsSpeciesPicker = false

    var body: some View {
        if let list = lists.list(id: listID) {
            content(for: list)
        } else {
            ContentUnavailableView("List deleted", image: "list-add")
        }
    }

    private func content(for list: SpeciesListSnapshot) -> some View {
        let members = store.members(of: list)
        let search = filter.search(currentMonth: store.currentMonth)
        let results = filter.apply(to: members.species, using: search, index: store.searchIndex)
        // A List rather than a scroll view: swipe actions only work on List rows. Its separators
        // and background are off so the rows draw as the field guide's do.
        return List {
            Group {
                OriginGuidance(origin: filter.origin)
                SearchUnderstoodLine(search: search)
                GroupedSpeciesList(species: results, isRanked: search.ranksByWords) { species in
                    SpeciesRowButton(species: species)
                        .swipeActions {
                            Button("Remove", systemImage: "trash", role: .destructive) {
                                Task { await lists.remove(speciesIDRaw: species.id, fromList: list.id) }
                            }
                            .accessibilityIdentifier("removeFromList")
                        }
                }

                if list.speciesIDsRaw.isEmpty {
                    ContentUnavailableView(
                        "Nothing in this list",
                        image: "list-add",
                        description: Text("Add species with the + button, or with the bookmark on any card in the field guide.")
                    )
                } else if results.isEmpty, !members.species.isEmpty {
                    SpeciesFilterEmptyState(query: filter.query)
                }

                if !members.missingIDsRaw.isEmpty {
                    missingSection(members.missingIDsRaw, in: list)
                }
            }
            .listRowInsets(Layout.cardListRowInsets)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .navigationTitle(list.name)
        .sheet(isPresented: $showsSpeciesPicker) {
            SpeciesPickerView(title: "Add to \(list.name)", excluding: Set(members.species.compactMap(\.typedID))) { species in
                Task { await lists.add(species, toList: list.id) }
            }
        }
        .searchable(
            text: $filter.query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search this list"
        )
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsSpeciesPicker = true
                } label: {
                    Label("Add species", systemImage: "plus")
                }
                .accessibilityIdentifier("addSpeciesToList")
            }
            ToolbarItem(placement: .topBarTrailing) {
                SpeciesFilterMenu(filter: $filter)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    lists.editorRequest = .edit(list.id)
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .accessibilityIdentifier("editList")
            }
        }
    }

    /// A removed entry's id as words ("wild-fennel" → "Wild fennel"): its name went with it.
    static func readableName(_ idRaw: String) -> String {
        let words = idRaw.replacingOccurrences(of: String.hyphen, with: String.space)
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// Entries the guide no longer has. Shown so the user can take them out; never removed
    /// behind their back.
    private func missingSection(_ idsRaw: [String], in list: SpeciesListSnapshot) -> some View {
        VStack(alignment: .leading, spacing: .xSmall) {
            Text("No longer in the guide")
                .bold()
                .font(.headline)
                .padding(.vertical, .xSmall)
            ForEach(idsRaw, id: \.self) { idRaw in
                HStack {
                    Text(Self.readableName(idRaw))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Remove", role: .destructive) {
                        Task { await lists.remove(speciesIDRaw: idRaw, fromList: list.id) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
