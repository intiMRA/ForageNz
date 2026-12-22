import Foundation

/// A position on a photo in unit coordinates, from the top left.
public nonisolated struct UnitPosition: Sendable, Hashable {
    public let x: Double
    public let y: Double

    /// Positions outside the photo are pulled to its edge, since a drag can run off it.
    public init(x: Double, y: Double) {
        self.x = min(max(x, 0), 1)
        self.y = min(max(y, 0), 1)
    }

    func distance(to other: UnitPosition) -> Double {
        hypot(x - other.x, y - other.y)
    }
}

/// What a drag over a photo does to the ellipse on it, decided by where the drag starts.
public nonisolated enum RegionDrag: Sendable, Hashable {
    /// Draws a new ellipse, or resizes the current one, from the corner that stays put.
    case stretch(from: UnitPosition)
    /// Moves the current ellipse, held this far from its top left corner.
    case move(UnitRect, holdX: Double, holdY: Double)

    /// How near a corner a drag must start to take hold of it, as a share of the photo.
    private static let cornerReach = 0.04

    public init(startingAt start: UnitPosition, on region: UnitRect?) {
        guard let region else {
            self = .stretch(from: start)
            return
        }
        if let corner = region.corners.first(where: { $0.position.distance(to: start) < Self.cornerReach }) {
            self = .stretch(from: corner.opposite)
        } else if region.contains(start) {
            self = .move(region, holdX: start.x - region.x, holdY: start.y - region.y)
        } else {
            self = .stretch(from: start)
        }
    }

    /// The ellipse once the drag has reached `position`.
    public func region(at position: UnitPosition) -> UnitRect {
        switch self {
        case .stretch(let anchor):
            UnitRect(between: anchor, and: position)
        case .move(let region, let holdX, let holdY):
            UnitRect(
                x: min(max(position.x - holdX, 0), 1 - region.width).roundedForStorage,
                y: min(max(position.y - holdY, 0), 1 - region.height).roundedForStorage,
                width: region.width,
                height: region.height
            )
        }
    }
}

public extension UnitRect {
    /// One corner, and the one that stays put while it is dragged.
    struct Corner: Sendable, Hashable {
        public let position: UnitPosition
        let opposite: UnitPosition
    }

    init(between first: UnitPosition, and second: UnitPosition) {
        let left = min(first.x, second.x).roundedForStorage
        let top = min(first.y, second.y).roundedForStorage
        self.init(
            x: left,
            y: top,
            width: (max(first.x, second.x).roundedForStorage - left).roundedForStorage,
            height: (max(first.y, second.y).roundedForStorage - top).roundedForStorage
        )
    }

    var corners: [Corner] {
        let topLeft = UnitPosition(x: x, y: y)
        let topRight = UnitPosition(x: x + width, y: y)
        let bottomLeft = UnitPosition(x: x, y: y + height)
        let bottomRight = UnitPosition(x: x + width, y: y + height)
        return [
            Corner(position: topLeft, opposite: bottomRight),
            Corner(position: topRight, opposite: bottomLeft),
            Corner(position: bottomLeft, opposite: topRight),
            Corner(position: bottomRight, opposite: topLeft),
        ]
    }

    func contains(_ position: UnitPosition) -> Bool {
        position.x >= x && position.x <= x + width && position.y >= y && position.y <= y + height
    }
}

private extension Double {
    /// Three decimals place an ellipse to within a pixel of a catalogue photo, and keep the JSON
    /// readable.
    var roundedForStorage: Double { (self * 1000).rounded() / 1000 }
}
