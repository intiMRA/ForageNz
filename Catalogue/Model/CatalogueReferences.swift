import Foundation

/// Checks that every lookalike and partner names a species the catalogue has.
///
/// An entry's own rules cannot see the rest of the catalogue, so this is the catalogue-wide
/// half of validation. An app decodes these ids as its generated `SpeciesID`, so a dangling
/// one would stop the exported catalogue loading.
public nonisolated enum CatalogueReferences {
    /// Blocking issues for the references in `species` that are not in `knownIDs`.
    public static func issues(for species: ForageSpecies, knownIDs: Set<String>) -> [ValidationIssue] {
        let lookalikes = species.lookalikes.enumerated().compactMap { index, lookalike in
            issue(field: .lookalikes, index: index, entry: lookalike.entry, knownIDs: knownIDs)
        }
        let associations = species.associations.enumerated().compactMap { index, association in
            issue(field: .associations, index: index, entry: association.entry, knownIDs: knownIDs)
        }
        let warningLinks = species.warnings.enumerated().flatMap { index, warning in
            SpeciesLink.ids(in: warning).compactMap { issue(field: .warnings, index: index, entry: $0, knownIDs: knownIDs) }
        }
        return lookalikes + associations + warningLinks
    }

    /// Every dangling reference in the catalogue, keyed by the entry that holds it.
    public static func dangling(in catalogue: [ForageSpecies]) -> [String: [ValidationIssue]] {
        let knownIDs = Set(catalogue.map(\.id))
        var found: [String: [ValidationIssue]] = [:]
        for species in catalogue {
            let issues = issues(for: species, knownIDs: knownIDs)
            if !issues.isEmpty { found[species.id] = issues }
        }
        return found
    }

    private static func issue(
        field: ValidationField,
        index: Int,
        entry: String,
        knownIDs: Set<String>
    ) -> ValidationIssue? {
        guard !knownIDs.contains(entry) else { return nil }
        return ValidationIssue(
            field: field,
            index: index,
            message: "Opens '\(entry)', which the catalogue does not have.",
            severity: .blocking
        )
    }
}

/// A link from catalogue prose to another entry's page: `[hemlock](forage-species:hemlock)`.
/// Written in warnings, where the app renders it as a tap to that page.
public nonisolated enum SpeciesLink {
    /// The ids every link in `text` opens, in order.
    public static func ids(in text: String) -> [String] {
        text.matches(of: #/\]\(forage-species:([^)\s]*)\)/#).map { String($0.output.1) }
    }
}
