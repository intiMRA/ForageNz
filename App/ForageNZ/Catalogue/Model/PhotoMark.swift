import Foundation

/// Says that a photo shows a part the page names: one of the edible parts, or the part gathered
/// for one of the entry's uses.
///
/// A mark points at food more loudly than any sentence, so it only repeats what the page already
/// says, and only one a person has confirmed (`reviewed`) reaches the app.
public nonisolated struct PhotoMark: Codable, Sendable, Hashable {
    /// The text the part comes from.
    public let scope: Scope
    /// The part shown, in the words of that text, with its qualifier after `qualifierSeparator`
    /// where it has one: "Root — cooked".
    public let part: String
    /// The ellipse around the part, or `nil` when the whole photo shows it.
    public let region: UnitRect?
    /// `false` for a proposal nobody has confirmed in the editor. Never `true` in anything a
    /// script writes.
    public let reviewed: Bool

    /// Sets a part apart from the qualifier its text gives it.
    public static let qualifierSeparator = " — "

    public init(scope: Scope, part: String, region: UnitRect? = nil, reviewed: Bool = false) {
        self.scope = scope
        self.part = part
        self.region = region
        self.reviewed = reviewed
    }

    /// Food (`edibleParts`), or one of the entry's uses. Written as one word: `food`, or the
    /// use's own raw value.
    public enum Scope: RawRepresentable, Codable, Sendable, Hashable {
        case food
        case use(UseKind)

        private static let foodRawValue = "food"

        public init?(rawValue: String) {
            if rawValue == Self.foodRawValue {
                self = .food
            } else if let kind = UseKind(rawValue: rawValue) {
                self = .use(kind)
            } else {
                return nil
            }
        }

        public var rawValue: String {
            switch self {
            case .food: Self.foodRawValue
            case .use(let kind): kind.rawValue
            }
        }
    }
}

/// A rectangle in unit image coordinates: 0 to 1 on both axes, from the top left.
public nonisolated struct UnitRect: Codable, Sendable, Hashable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}
