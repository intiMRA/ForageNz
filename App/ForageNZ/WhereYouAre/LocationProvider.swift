import CoreLocation
import Foundation

/// A single fix, in degrees. Keeps CoreLocation out of the store and the tests.
nonisolated struct Coordinate: Sendable, Equatable {
    let latitude: Double
    let longitude: Double
}

nonisolated enum LocationError: Error, Sendable, Equatable {
    case denied
    case restricted
    case unavailable

    var userMessage: String {
        switch self {
        case .denied:
            String(localized: "Location is turned off for ForageNZ. Turn it on in Settings to check where you are.")
        case .restricted:
            String(localized: "Location is restricted on this device.")
        case .unavailable:
            String(localized: "Could not get a location fix. Under heavy bush this can take a few tries.")
        }
    }
}

protocol LocationProvider: Sendable {
    func currentCoordinate() async throws(LocationError) -> Coordinate
}

/// One fix, then stop. The app has no reason to track anyone — it answers a question the
/// user asked, and location never leaves the device.
///
/// A fix is only taken once it is accurate to `maximumUncertaintyMetres`: the land map reads
/// about 300 m cells, and the first fix CoreLocation hands back can be kilometres out, which
/// would answer for the wrong place. With no good fix within `timeout` it gives up rather than
/// spinning, which under heavy bush is the honest answer. The clock starts once permission is
/// settled: on first use the stream itself puts up the permission prompt, and the time someone
/// takes to answer it is not time spent looking for a fix.
struct DeviceLocationProvider: LocationProvider {
    static let maximumUncertaintyMetres: CLLocationAccuracy = 100
    static let timeout: Duration = .seconds(20)

    func currentCoordinate() async throws(LocationError) -> Coordinate {
        let (permissionSettled, settle) = AsyncStream.makeStream(of: Void.self)
        do {
            return try await withThrowingTaskGroup(of: Coordinate.self) { group in
                group.addTask { try await Self.firstAccurateFix(onPermissionSettled: { settle.yield(); settle.finish() }) }
                group.addTask {
                    for await _ in permissionSettled { break }
                    try await Task.sleep(for: Self.timeout)
                    throw LocationError.unavailable
                }
                defer { group.cancelAll() }
                guard let coordinate = try await group.next() else { throw LocationError.unavailable }
                return coordinate
            }
        } catch let error as LocationError {
            throw error
        } catch {
            throw .unavailable
        }
    }

    private static func firstAccurateFix(onPermissionSettled: @Sendable () -> Void) async throws -> Coordinate {
        for try await update in CLLocationUpdate.liveUpdates() {
            if update.authorizationDenied || update.authorizationDeniedGlobally {
                throw LocationError.denied
            }
            if update.authorizationRestricted {
                throw LocationError.restricted
            }
            if !update.authorizationRequestInProgress {
                onPermissionSettled()
            }
            if let location = update.location,
               location.horizontalAccuracy >= 0,
               location.horizontalAccuracy <= maximumUncertaintyMetres {
                return Coordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
            }
        }
        throw LocationError.unavailable
    }
}
