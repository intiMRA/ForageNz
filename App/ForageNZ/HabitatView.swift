//
//  HabitatView.swift
//  ForageNZ
//
//  Created by Inti Albuquerque on 25/09/2026.
//

import Foundation
import SwiftUI
import DesignLibrary

/// The classification icons for one entry's habitats, and optionally their names.
///
/// It draws no title of its own. Each caller owns its heading, because the two disagree about
/// what a heading is — the species row wants "Habitat:" in the same footnote style as its
/// "Group:" and "Season:" siblings, the detail page wants a `SectionHeader` matching its
/// other sections. Keeping the title here meant the detail page could not draw one for an
/// entry with no classified habitats, since this view renders nothing at all in that case.
struct HabitatView: View {
    /// A three-column grid, or every icon on one row.
    enum Arrangement {
        case grid
        case singleRow
    }

    let habitats: [Habitat]
    let layoutDirection: LayoutDirection
    var includeName: Bool = false
    var arrangement: Arrangement = .grid

    private var names: String {
        habitats.map { String(localized: $0.displayName) }.joined(separator: .commaSeparator)
    }

    var body: some View {
        if !habitats.isEmpty {
            VStack(alignment: .leading, spacing: .xxxSmall) {
                arrangedIcons
                    .environment(\.layoutDirection, layoutDirection)
                    // The drawings carry the meaning, so VoiceOver reads their names — once, as
                    // a list — unless the names are written out below anyway.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(names))
                    .accessibilityHidden(includeName)

                if includeName {
                    Text(names)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private var arrangedIcons: some View {
        switch arrangement {
        case .grid:
            grid
        case .singleRow:
            HStack {
                icons
            }
            .fixedSize()
        }
    }

    private var grid: some View {
        LazyVGrid(columns: [
            .init(.fixed(IconSize.standard.value())),
            .init(.fixed(IconSize.standard.value())),
            .init(.fixed(IconSize.standard.value()))], alignment: .trailing) {
                icons
            }
            .fixedSize()
    }

    private var icons: some View {
        ForEach(habitats) { habitat in
            habitat.image
                .icon(size: .standard, color: .primary)
        }
    }
}
