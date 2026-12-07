import DesignLibrary
import SwiftUI

/// Picks a species: for a new find, or to add to a list.
struct SpeciesPickerView: View {
    var title: LocalizedStringResource = "What did you find?"
    /// Species not offered, such as those already in the list being added to.
    var excluding: Set<SpeciesID> = []
    let onPick: (SpeciesID) -> Void

    @Environment(SpeciesStore.self) private var store
    @Environment(\.speciesModels) private var models
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""

    private var results: [ForageSpecies] {
        SpeciesFilter(query: query)
            .apply(to: store.species, currentMonth: store.currentMonth, index: store.searchIndex)
            .filter { species in species.typedID.map { !excluding.contains($0) } ?? true }
    }

    var body: some View {
        NavigationStack {
            List(results) { species in
                if let id = species.typedID, let model = models.createListingRowModel(id: id) {
                    Button {
                        onPick(id)
                        dismiss()
                    } label: {
                        HStack(spacing: .small) {
                            model.group.image.icon(size: .standard, color: .primary)
                            VStack(alignment: .leading) {
                                Text(model.commonName)
                                    .foregroundStyle(.primary)
                                Text(model.scientificName)
                                    .font(.caption)
                                    .italic()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("pickSpecies.\(id.rawValue)")
                }
            }
            .overlay {
                if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search names, months or habitats"
            )
            .navigationTitle(Text(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
