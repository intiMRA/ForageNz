import Foundation

/// Renders the `SpeciesID` enum an app compiles, so its screens can only name a species the
/// exported catalogue has.
public enum SpeciesIDGenerator {
    /// Swift source for the enum. Deterministic: sorted by id, so exporting an unchanged
    /// catalogue is byte-identical.
    public static func render(ids: some Sequence<String>) -> String {
        let sorted = Array(Set(ids)).sorted()
        var lines: [String] = [
            "// Generated from the catalogue by its export (the editor, or `catalogue-tool --export`).",
            "// Do not edit: add or rename a species in the catalogue and export again.",
            "",
            "/// One case per catalogue entry. Referencing a species means naming one of these, so a",
            "/// screen or a lookalike cannot point at a species the catalogue does not have.",
            "public enum SpeciesID: String, Codable, Sendable, Hashable, CaseIterable {"
        ]
        for id in sorted {
            lines.append("    case \(caseName(for: id)) = \"\(id)\"")
        }
        lines.append("}")
        return lines.joined(separator: .newline) + .newline
    }

    /// `death-cap` → `deathCap`; `red-pored-boletes` → `redPoredBoletes`.
    public static func caseName(for id: String) -> String {
        let parts = id.split(separator: .hyphen)
        guard let first = parts.first else { return id }
        let name = String(first) + parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
        return swiftKeywords.contains(name) ? "`\(name)`" : name
    }

    /// An id that happens to be a keyword ("default", "class") still has to compile.
    private static let swiftKeywords: Set<String> = [
        "associatedtype", "class", "deinit", "enum", "extension", "func", "import", "init", "inout",
        "internal", "let", "operator", "private", "protocol", "public", "static", "struct", "subscript",
        "typealias", "var", "break", "case", "continue", "default", "defer", "do", "else", "fallthrough",
        "for", "guard", "if", "in", "repeat", "return", "switch", "where", "while", "as", "catch", "false",
        "is", "nil", "rethrows", "super", "self", "throw", "throws", "true", "try", "none", "some", "any"
    ]
}
