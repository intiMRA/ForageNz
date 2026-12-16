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
            ScrollView {
                LazyVStack(spacing: .xSmall) {
                    ForEach(results) { species in
                        if let id = species.typedID {
                            Button {
                                onPick(id)
                                dismiss()
                            } label: {
                                card(species)
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("pickSpecies.\(id.rawValue)")
                        }
                    }
                }
                .padding(.horizontal, .medium)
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
    
    private func card(_ species: ForageSpecies) -> some View {
        SpeciesCard(background: species.caution.rowBackground) {
            SpeciesThumbnail(fileName: species.photos.first?.fileName)
            VStack(alignment: .leading, spacing: .empty) {
                Text(species.commonName)
                    .font(.headline)
                Text(species.scientificName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, .xxSmall)
            
            Spacer()
            
            if !species.caution.isHarvestable {
                Badge(
                    image: species.caution.badgeIcon,
                    title: species.caution.displayName,
                    size: .small,
                    color: species.caution.tintColor,
                    forgroundColor: species.caution.badgeForeground,
                    fontWeight: .regular
                )
            }
        }
    }
}
