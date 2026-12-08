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
    }

    var position = MapCameraPosition.region(.newZealand)
    /// The middle of the map, where the placement cross sits and a new find is saved.
    var centre = Coordinate(CLLocationCoordinate2D.newZealandCentre)
    var selectedFindID: FindSnapshot.ID?
    var showsSpeciesPicker = false
    private(set) var isPlacing = false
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

    func startPlacing() {
        showsList = false
        selectedFindID = nil
        isPlacing = true
    }

    func cancelPlacing() {
        isPlacing = false
    }

    /// Placing happens on the map; leaving it ends the placement, or "+" would stay greyed
    /// out over a list with no cross to place.
    func toggleList() {
        showsList.toggle()
        isPlacing = false
    }

    func save(find: FindSnapshot) {
        isPlacing = false
        selectedFindID = find.id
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
