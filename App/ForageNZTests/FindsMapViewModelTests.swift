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
}
