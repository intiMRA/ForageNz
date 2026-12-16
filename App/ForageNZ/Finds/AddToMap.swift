import SwiftUI

/// Opens the Map tab with the placement cross up for one species, so saving the find needs
/// only the cross moved to where it grew. `RootView` supplies it; screens shown outside the
/// tabs (previews) get `nil` and offer no button.
struct AddToMapAction {
    let perform: (SpeciesID) -> Void

    func callAsFunction(_ species: SpeciesID) {
        perform(species)
    }
}

extension EnvironmentValues {
    @Entry var addToMap: AddToMapAction?
}

/// The species page's toolbar button that starts a find of this species on the map.
struct AddToMapButton: View {
    let speciesID: SpeciesID

    @Environment(\.addToMap) private var addToMap

    var body: some View {
        if let addToMap {
            Button {
                addToMap(speciesID)
            } label: {
                Label("Add to map", image: "map-plus")
            }
            .accessibilityIdentifier("addToMap.\(speciesID.rawValue)")
        }
    }
}
