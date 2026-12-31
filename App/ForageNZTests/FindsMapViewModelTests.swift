import Foundation
import MapKit
import SwiftUI
import Testing

@testable import ForageNZ

@Suite("Finds map view model")
@MainActor
struct FindsMapViewModelTests {
    private let wellington = Coordinate(latitude: -41.29, longitude: 174.78)

    @Test("The camera frames the finds once, then stays where the user put it")
    func fitsFindsOnce() {
        let viewModel = FindsMapViewModel()

        viewModel.loadingStateHasChanged()
        #expect(viewModel.position == .automatic)

        viewModel.positionHasChanged(coordinate: wellington)
        viewModel.loadingStateHasChanged()
        #expect(viewModel.position.region?.center.latitude == wellington.latitude)
        #expect(viewModel.position.region?.center.longitude == wellington.longitude)
    }

    @Test("Adding a find leaves the list, clears the selection and shows the cross")
    func startPlacing() {
        let viewModel = FindsMapViewModel()
        viewModel.toggleList()
        viewModel.selectedFindID = UUID()

        viewModel.startPlacing()

        #expect(viewModel.isPlacing)
        #expect(!viewModel.showsList)
        #expect(viewModel.selectedFindID == nil)
    }

    @Test("Placing on a map zoomed out to the country zooms in on its middle first")
    func placingZoomsIn() {
        let viewModel = FindsMapViewModel()
        viewModel.cameraHasChanged(region: MKCoordinateRegion(
            center: CLLocationCoordinate2D(wellington),
            span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 10)
        ))

        viewModel.startPlacing()

        #expect(viewModel.position.region?.center.latitude == wellington.latitude)
        #expect(viewModel.position.region?.span.latitudeDelta == FindsMapViewModel.FindsMapDefaults.placementSpan)
    }

    @Test("Placing on a map already zoomed in leaves the camera alone")
    func placingKeepsZoom() {
        let viewModel = FindsMapViewModel()
        viewModel.position = .automatic
        viewModel.cameraHasChanged(region: MKCoordinateRegion(
            center: CLLocationCoordinate2D(wellington),
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
        ))

        viewModel.startPlacing()

        #expect(viewModel.position == .automatic)
    }

    @Test("Switching to the list ends a placement, and cancelling ends it on the map")
    func leavingPlacement() {
        let viewModel = FindsMapViewModel()

        viewModel.startPlacing()
        viewModel.toggleList()
        #expect(viewModel.showsList)
        #expect(!viewModel.isPlacing)

        viewModel.startPlacing()
        viewModel.cancelPlacing()
        #expect(!viewModel.isPlacing)
        #expect(!viewModel.showsList)
    }

    @Test("A saved find ends the placement and is selected")
    func savedFindIsSelected() {
        let viewModel = FindsMapViewModel()
        let find = FindSnapshot(id: UUID(), speciesIDRaw: "dandelion", coordinate: wellington, foundAt: .now)
        viewModel.startPlacing()

        viewModel.save(find: find)

        #expect(!viewModel.isPlacing)
        #expect(viewModel.selectedFindID == find.id)
    }

    @Test("Placing a species chosen on its page remembers it until the placement ends")
    func placingAChosenSpecies() {
        let viewModel = FindsMapViewModel()

        viewModel.startPlacing(.dandelion)
        #expect(viewModel.isPlacing)
        #expect(viewModel.placingSpecies == .dandelion)

        viewModel.cancelPlacing()
        #expect(viewModel.placingSpecies == nil)

        viewModel.startPlacing(.dandelion)
        viewModel.save(find: FindSnapshot(id: UUID(), speciesIDRaw: "dandelion", coordinate: wellington, foundAt: .now))
        #expect(viewModel.placingSpecies == nil)
    }

    @Test("The search and filters narrow the finds; a find whose species is gone shows only unfiltered")
    func filtersFinds() {
        let viewModel = FindsMapViewModel()
        let species = [
            ForageSpecies(
                id: "wild-fennel", commonName: "Wild fennel", scientificName: "Foeniculum vulgare",
                group: .herbs, origin: .pest, caution: .careRequired,
                summary: "Aniseed.", habitat: "Verges.", identification: "Feathery.",
                edibleParts: "Fronds.", preparation: "Raw."
            ),
            ForageSpecies(
                id: "dandelion", commonName: "Dandelion", scientificName: "Taraxacum officinale",
                group: .greens, origin: .introduced, caution: .straightforward,
                summary: "Weed.", habitat: "Lawns.", identification: "Toothed.",
                edibleParts: "Leaves.", preparation: "Raw."
            )
        ]
        let fennel = pin(.wildFennel)
        let dandelion = pin(.dandelion)
        let gone = pin(nil)
        let pins = [fennel, dandelion, gone]
        func visible() -> [FindPinModel.ID] {
            viewModel.visiblePins(pins, species: species, index: .empty, currentMonth: .january).map(\.id)
        }

        #expect(visible() == pins.map(\.id))

        viewModel.filter.query = "fennel"
        #expect(visible() == [fennel.id])

        viewModel.filter.query = ""
        viewModel.filter.group = .greens
        #expect(visible() == [dandelion.id])

        viewModel.startPlacing()
        #expect(visible() == pins.map(\.id), "Placing hides the search bar, so it shows every find")
    }

    private func pin(_ species: SpeciesID?) -> FindPinModel {
        FindPinModel(
            id: UUID(), coordinate: wellington, foundAt: .now, speciesID: species,
            commonName: nil, photoFileName: nil, group: nil, caution: nil
        )
    }
}
