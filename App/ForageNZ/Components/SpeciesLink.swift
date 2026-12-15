import Foundation

/// A link from catalogue prose to another entry's page: `[hemlock](forage-species:hemlock)`.
/// The catalogue project writes and checks them; the species page turns a tap on one into a push.
nonisolated enum SpeciesLink {
    static let scheme = "forage-species"

    /// The page a link opens, or `nil` for any other URL.
    static func speciesID(from url: URL) -> SpeciesID? {
        guard url.scheme == scheme else { return nil }
        return SpeciesID(rawValue: String(url.absoluteString.dropFirst(scheme.count + 1)))
    }
}

extension AttributedString {
    /// `text` with each species link shown as its label, linked to the page it opens.
    ///
    /// Only species links are read. Parsing the prose as markdown would also turn any `*` or
    /// `_` in it into emphasis, which catalogue text never means.
    nonisolated init(linkingSpeciesIn text: String) {
        self.init()
        var rest = Substring(text)
        // Matches the next `[label](forage-species:id)`: group 1 is the label (anything up to the
        // closing `]`), group 2 the id (anything up to the closing `)` or a space).
        while let match = rest.firstMatch(of: #/\[([^\]]*)\]\(forage-species:([^)\s]*)\)/#) {
            append(AttributedString(rest[..<match.range.lowerBound]))
            var label = AttributedString(match.output.1)
            label.link = URL(string: "\(SpeciesLink.scheme):\(match.output.2)")
            append(label)
            rest = rest[match.range.upperBound...]
        }
        append(AttributedString(rest))
    }
}
