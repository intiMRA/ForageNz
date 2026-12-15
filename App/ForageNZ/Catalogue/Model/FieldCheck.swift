import Foundation

/// One thing to confirm with the plant in hand before eating it: a line of the species page's
/// "Before you eat" checklist.
///
/// A check restates a sentence the entry already sources, so `text` carries that sentence's
/// credits. It is never a new claim.
public nonisolated struct FieldCheck: Codable, Sendable, Hashable {
    public let kind: FieldCheckKind
    public let text: SourcedText
    /// For a `.lookalike` check, the lookalike card it rules out. Typed like `Lookalike.entry`,
    /// so an unknown id fails to decode.
    public let lookalike: SpeciesID?

    public init(kind: FieldCheckKind, text: SourcedText, lookalike: SpeciesID? = nil) {
        self.kind = kind
        self.text = text
        self.lookalike = lookalike
    }
}

/// The checklist's sections, in the order the page shows them.
public nonisolated enum FieldCheckKind: String, Codable, Sendable, Hashable, CaseIterable {
    /// A feature of the species itself.
    case identify
    /// A difference that rules out one of the entry's lookalikes.
    case lookalike
    /// A condition the find or its preparation must meet.
    case safety

    public var displayName: LocalizedStringResource {
        switch self {
        case .identify: "Identify it"
        case .lookalike: "Rule out its lookalikes"
        case .safety: "Safety"
        }
    }
}
