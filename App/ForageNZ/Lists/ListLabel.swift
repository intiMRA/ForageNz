import SwiftUI
import DesignLibrary

/// A list's name, with its icon when the user picked one.
struct ListLabel: View {
    let list: SpeciesListSnapshot

    var body: some View {
        if let symbolName = list.symbolName {
            HStack(spacing: .xxSmall) {
                Image(systemName: symbolName)
                    .icon(size: .small, color: .primary)
                Text(list.name)
            }
        } else {
            Text(list.name)
        }
    }
}
