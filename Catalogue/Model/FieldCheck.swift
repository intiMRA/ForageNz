import Foundation

/// One thing to confirm with the plant in hand before eating it: a line of the species page's
/// "Before you eat" checklist.
///
/// A check restates a sentence the entry already sources, so its text carries that sentence's
/// credits. It is never a new claim. Only a rule-out check names a lookalike, so a check that
/// names the wrong thing cannot be written.
public nonisolated enum FieldCheck: Sendable, Hashable {
    /// A feature of the species itself.
    case identify(SourcedText)
    /// A difference that rules out one of the entry's lookalike cards, named by its entry id.
    case ruleOut(lookalike: String, SourcedText)
    /// A condition the find or its preparation must meet.
    case safety(SourcedText)

    public var kind: FieldCheckKind {
        switch self {
        case .identify: .identify
        case .ruleOut: .lookalike
        case .safety: .safety
        }
    }

    public var text: SourcedText {
        switch self {
        case .identify(let text), .ruleOut(_, let text), .safety(let text): text
        }
    }

    /// The same check with other text, keeping its kind and lookalike.
    public func with(text: SourcedText) -> FieldCheck {
        switch self {
        case .identify: .identify(text)
        case .ruleOut(let lookalike, _): .ruleOut(lookalike: lookalike, text)
        case .safety: .safety(text)
        }
    }
}

/// Stored flat, `{"kind", "text", "lookalike"}`, with `lookalike` only on a rule-out.
extension FieldCheck: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind
        case text
        case lookalike
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(SourcedText.self, forKey: .text)
        switch try container.decode(FieldCheckKind.self, forKey: .kind) {
        case .identify: self = .identify(text)
        case .lookalike: self = .ruleOut(lookalike: try container.decode(String.self, forKey: .lookalike), text)
        case .safety: self = .safety(text)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(text, forKey: .text)
        if case .ruleOut(let lookalike, _) = self {
            try container.encode(lookalike, forKey: .lookalike)
        }
    }
}

/// The checklist's sections, in the order the page shows them.
public nonisolated enum FieldCheckKind: String, Codable, Sendable, Hashable, CaseIterable {
    case identify
    case lookalike
    case safety

    public var displayName: String {
        switch self {
        case .identify: "Identify it"
        case .lookalike: "Rule out its lookalikes"
        case .safety: "Safety"
        }
    }
}
