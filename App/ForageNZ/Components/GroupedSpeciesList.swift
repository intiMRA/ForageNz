import DesignLibrary
import SwiftUI

/// Species under a heading per app group, in `ForageGroup` order — the Field guide's layout,
/// shared with a list's page.
struct GroupedSpeciesList<Row: View>: View {
    let species: [ForageSpecies]
    @ViewBuilder let row: (ForageSpecies) -> Row

    var body: some View {
        let grouped = Dictionary(grouping: species, by: \.group)
        ForEach(ForageGroup.allCases) { group in
            if let items = grouped[group], !items.isEmpty {
                Section {
                    ForEach(items) { item in
                        row(item)
                    }
                } header: {
                    Text(group.displayName)
                        .bold()
                        .font(.headline)
                        .padding(.vertical, .xSmall)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
    }
}

extension GroupedSpeciesList where Row == SpeciesRowButton {
    init(species: [ForageSpecies]) {
        self.init(species: species) { SpeciesRowButton(species: $0) }
    }
}
