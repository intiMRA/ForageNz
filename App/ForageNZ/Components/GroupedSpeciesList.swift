import DesignLibrary
import SwiftUI

/// Species under a heading per app group — the Field guide's layout, shared with a list's page.
/// The groups come in `ForageGroup` order, or, for search results, in the order of their best
/// match, so the closest match heads the list whatever its group.
struct GroupedSpeciesList<Row: View>: View {
    let species: [ForageSpecies]
    /// Whether `species` is ranked best match first, as search results are.
    var isRanked = false
    @ViewBuilder let row: (ForageSpecies) -> Row

    var body: some View {
        let grouped = Dictionary(grouping: species, by: \.group)
        ForEach(Self.groupOrder(of: species, isRanked: isRanked)) { group in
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

extension GroupedSpeciesList {
    /// The groups in the order their headings appear.
    nonisolated static func groupOrder(of species: [ForageSpecies], isRanked: Bool) -> [ForageGroup] {
        guard isRanked else { return ForageGroup.allCases }
        var seen: Set<ForageGroup> = []
        return species.map(\.group).filter { seen.insert($0).inserted }
    }
}

extension GroupedSpeciesList where Row == SpeciesRowButton {
    init(species: [ForageSpecies], isRanked: Bool = false) {
        self.init(species: species, isRanked: isRanked) { SpeciesRowButton(species: $0) }
    }
}
