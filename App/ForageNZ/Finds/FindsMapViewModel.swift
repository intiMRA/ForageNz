//
//  FindsMapViewModel.swift
//  ForageNZ
//
//  Created by Inti Albuquerque on 08/12/2026.
//
import Foundation
import MapKit
import SwiftUI

/// What the finds map is showing: where the camera is, which find is selected, and whether
/// the user is placing a new find or reading the list. The finds themselves live in
/// `FindsStore`; the view passes what the store returns back in here.
@MainActor
@Observable
final class FindsMapViewModel {
    nonisolated enum FindsMapDefaults {
        static let newZealandLatitude = -41.0
        static let newZealandLongitude = 173.5
        /// Degrees: enough for both main islands on a phone screen.
        static let newZealandSpan = 14.0
        /// Degrees: a few hundred metres, close enough to place a find by eye.
        static let placementSpan = 0.01
        /// Degrees: wider than this and the cross covers kilometres, so placing zooms in first.
        static let widestPlacementSpan = 0.05
    }

    var position = MapCameraPosition.region(.newZealand)
    /// The middle of the map, where the placement cross sits and a new find is saved.
    var centre = Coordinate(CLLocationCoordinate2D.newZealandCentre)
    /// How many degrees of latitude the map shows, so placing knows whether to zoom in.
    var latitudeSpan = FindsMapDefaults.newZealandSpan
    var selectedFindID: FindSnapshot.ID?
    var showsSpeciesPicker = false
    /// The search field and filter menu, shared by the map and the list.
    var filter = SpeciesFilter()
    private(set) var isPlacing = false
    /// The species chosen before the cross went up, from a species page's "Add to map": the
    /// placement then saves it straight away instead of asking which species it was.
    private(set) var placingSpecies: SpeciesID?
    private(set) var showsList = false
    /// The camera frames the finds once, the first time they load, and is the user's after that.
    private var hasFittedFinds = false

    func loadingStateHasChanged() {
        guard !hasFittedFinds else { return }
        hasFittedFinds = true
        position = .automatic
    }

    func positionHasChanged(coordinate: Coordinate) {
        position = .region(MKCoordinateRegion(around: coordinate))
    }

    func cameraHasChanged(region: MKCoordinateRegion) {
        centre = Coordinate(region.center)
        latitudeSpan = region.span.latitudeDelta
    }

    /// Puts the cross up. A map zoomed out to the country would save the find wherever its
    /// middle happens to be (Cook Strait), so it zooms in on that middle first: the user then
    /// sees exactly where the cross is and moves the map, or taps My location.
    func startPlacing(_ species: SpeciesID? = nil) {
        showsList = false
        selectedFindID = nil
        isPlacing = true
        placingSpecies = species
        if latitudeSpan > FindsMapDefaults.widestPlacementSpan {
            positionHasChanged(coordinate: centre)
            latitudeSpan = FindsMapDefaults.placementSpan
        }
    }

    func cancelPlacing() {
        isPlacing = false
        placingSpecies = nil
    }

    /// Placing happens on the map; leaving it ends the placement, or "+" would stay greyed
    /// out over a list with no cross to place.
    func toggleList() {
        showsList.toggle()
        cancelPlacing()
    }

    func save(find: FindSnapshot) {
        cancelPlacing()
        selectedFindID = find.id
    }

    /// Whether the search or a filter is narrowing the finds. Not while placing: the search
    /// bar is hidden then, so narrowing would hide finds with nothing on screen to say why.
    var isFiltering: Bool { !isPlacing && (filter.narrowsByFacet || !filter.query.isEmpty) }

    /// The finds whose species match the search and filters. A find whose species has left the
    /// guide has nothing to match, so it shows only while nothing is narrowing.
    func visiblePins(
        _ pins: [FindPinModel],
        species: [ForageSpecies],
        index: SpeciesSearch.Index,
        currentMonth: ForageMonth
    ) -> [FindPinModel] {
        guard isFiltering else { return pins }
        let matching = Set(filter.apply(to: species, currentMonth: currentMonth, index: index).compactMap(\.typedID))
        return pins.filter { pin in pin.speciesID.map(matching.contains) ?? false }
    }
    
    func hasSelected(coordinate: Coordinate) {
        toggleList()
        positionHasChanged(coordinate: coordinate)
    }
}

private extension CLLocationCoordinate2D {
    static var newZealandCentre: CLLocationCoordinate2D {
        CLLocationCoordinate2D(
            latitude: FindsMapViewModel.FindsMapDefaults.newZealandLatitude,
            longitude: FindsMapViewModel.FindsMapDefaults.newZealandLongitude
        )
    }
}

private extension MKCoordinateRegion {
    static var newZealand: MKCoordinateRegion {
        MKCoordinateRegion(
            center: .newZealandCentre,
            span: MKCoordinateSpan(
                latitudeDelta: FindsMapViewModel.FindsMapDefaults.newZealandSpan,
                longitudeDelta: FindsMapViewModel.FindsMapDefaults.newZealandSpan
            )
        )
    }

    init(around coordinate: Coordinate) {
        self.init(
            center: CLLocationCoordinate2D(coordinate),
            span: MKCoordinateSpan(
                latitudeDelta: FindsMapViewModel.FindsMapDefaults.placementSpan,
                longitudeDelta: FindsMapViewModel.FindsMapDefaults.placementSpan
            )
        )
    }
}

extension CLLocationCoordinate2D {
    init(_ coordinate: Coordinate) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}

extension Coordinate {
    init(_ coordinate: CLLocationCoordinate2D) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}
