import Foundation

/// The citations an app shows, built from the catalogue's working sources.
///
/// The catalogue records two things under `sources`: citations (who said it, where, under what
/// licence) and a working log of how each entry was built, which quotes the owner and names the
/// tools used. Only citations ship. Each text field carries its own citations, so an entry's
/// public list is those, in page order, with working wording removed.
///
/// Works on the entry as a JSON object, so every key the model encodes passes through without
/// this type having to know it.
public nonisolated struct PublicSources {
    /// What an app's copy carries in place of an entry's `sourcingNote`. The note is a message
    /// to the person finishing the entry; the app only asks whether one exists.
    public static let sourcingNoteMarker = "Text is owed; the note is in the catalogue."

    /// Text fields in the order the species page shows them.
    private static let textFields = ["summary", "habitat", "identification", "edibleParts", "preparation", "harvestEthics"]
    private static let useFields = ["parts", "method"]
    private static let noteSeparator = " — "
    private static let clauseSeparator = "; "

    /// Wording that belongs to the working log, never to a citation. Simple word boundaries:
    /// the default kind reads "owner's" as one word and would let it through.
    private let internalWording = #/\bowner\b|r\.jina\.ai|subagent|/goal|memory rule|standards check|PDF tool|with a script|\bcurl\b|tags stripped|scripted access/#
        .ignoresCase()
        .wordBoundaryKind(.simple)
    private let roundPrefix = #/^Owner link round \d\d/\d\d/\d{4}: /#
    private let accessRoute = #/,?\s*(?:\(?(?:full text )?read (?:via|through) r\.jina\.ai(?:'s copy)?(?: and the raw page)?\)?|read with plain curl|via r\.jina\.ai|fetched \d\d/\d\d/\d{4} by a cloud subagent)/#
    private let parentheses = #/\(([^()]*)\)/#
    private let bracketClause = #/[,;] /#
    private let repeatedSpace = #/\s{2,}/#
    private let spaceBeforePunctuation = #/\s+([,;)])/#

    public init() {}

    /// `source` without working wording, or `nil` when nothing citable is left.
    public func citation(from source: String) -> String? {
        let text = source.replacing(roundPrefix, with: "").replacing(accessRoute, with: "")
        let parts = cleaningParentheses(text).components(separatedBy: Self.noteSeparator)
        let notes = parts.dropFirst().compactMap { note -> String? in
            let clauses = keepingClean(note.components(separatedBy: Self.clauseSeparator))
            return clauses.isEmpty ? nil : clauses.joined(separator: Self.clauseSeparator)
        }
        let result = ([parts[0]] + notes)
            .joined(separator: Self.noteSeparator)
            .replacing(repeatedSpace, with: String.space)
            .replacing(spaceBeforePunctuation) { String($0.output.1) }
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty || result.contains(internalWording) ? nil : result
    }

    /// The entry's citations for the app: its field citations, once each, in page order.
    public func sources(for entry: [String: Any]) -> [String] {
        var found: [String] = []
        for name in Self.textFields {
            found += fieldSources(entry[name])
        }
        for use in entry["uses"] as? [[String: Any]] ?? [] {
            for name in Self.useFields {
                found += fieldSources(use[name])
            }
        }
        for check in entry["checks"] as? [[String: Any]] ?? [] {
            found += fieldSources(check["text"])
        }
        return citations(from: found)
    }

    /// A copy of `entry` as an app ships it: citations only, and no note to the editor.
    public func publicEntry(_ entry: [String: Any]) -> [String: Any] {
        var result = entry.mapValues(cleaned)
        if let uses = entry["uses"] as? [[String: Any]] {
            result["uses"] = uses.map { $0.mapValues(cleaned) }
        }
        if let checks = entry["checks"] as? [[String: Any]] {
            result["checks"] = checks.map { $0.mapValues(cleaned) }
        }
        result["sources"] = sources(for: entry)
        if let note = entry["sourcingNote"] as? String, !note.isEmpty {
            result["sourcingNote"] = Self.sourcingNoteMarker
        }
        return result
    }

    private func cleaned(_ value: Any) -> Any {
        guard var field = value as? [String: Any], let sources = field["sources"] as? [String] else { return value }
        field["sources"] = citations(from: sources)
        return field
    }

    private func fieldSources(_ value: Any?) -> [String] {
        (value as? [String: Any])?["sources"] as? [String] ?? []
    }

    private func citations(from sources: [String]) -> [String] {
        var seen: Set<String> = []
        return sources.compactMap(citation(from:)).filter { seen.insert($0).inserted }
    }

    private func keepingClean(_ clauses: [String]) -> [String] {
        clauses.filter {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !$0.contains(internalWording)
        }
    }

    /// Drops the internal clauses inside each bracket, and the bracket once it is empty.
    private func cleaningParentheses(_ text: String) -> String {
        text.replacing(parentheses) { match in
            let inner = String(match.output.1)
            guard inner.contains(internalWording) else { return String(match.output.0) }
            let kept = keepingClean(inner.split(separator: bracketClause, omittingEmptySubsequences: false).map(String.init))
            return kept.isEmpty ? "" : "(\(kept.joined(separator: .commaSeparator)))"
        }
    }
}
