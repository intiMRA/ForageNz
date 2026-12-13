import Foundation
import Testing

import ForageCatalogue

/// The per-entry validation gate on the real catalogue. The app no longer carries the
/// validation rules, so this is where a blocking issue stops content before it is exported.
@Suite("Shipped catalogue validation")
struct ShippedCatalogueTests {
    private static func catalogue() throws -> [ForageSpecies] {
        let url = try #require(
            CatalogueLocator.search(from: URL(fileURLWithPath: #filePath)),
            "couldn't locate species.json from \(#filePath)"
        )
        return try CatalogueFile.load(from: url)
    }

    /// Drafts are exempt: they are stubs the app never lists, and being incomplete is what
    /// makes them drafts. `draftsAreStubsNotShippedContent` keeps that exemption honest.
    @Test("No shipped entry carries a blocking validation issue")
    func noBlockingIssues() throws {
        for entry in try Self.catalogue() where !entry.draft {
            for issue in entry.blockingIssues {
                Issue.record("\(entry.id) · \(issue.field): \(issue.message)")
            }
        }
    }

    /// Drafts included: an app decodes every entry, so one dangling id stops the whole
    /// exported catalogue loading.
    @Test("Every lookalike and partner opens an entry the catalogue has")
    func referencesResolve() throws {
        for (id, issues) in CatalogueReferences.dangling(in: try Self.catalogue()) {
            for issue in issues {
                Issue.record("\(id) · \(issue.label): \(issue.message)")
            }
        }
    }

    @Test("Every draft is sourced and unfinished, never a way to ship an unchecked entry")
    func draftsAreStubsNotShippedContent() throws {
        for entry in try Self.catalogue() where entry.draft {
            #expect(entry.isVerified, "\(entry.id) is a draft with no source — where did its facts come from?")
            // A draft held for the owner's use review, or for text its sourcing note says a
            // person owes, may be finished: what it waits on is a person.
            if entry.awaitsPerson { continue }
            #expect(!entry.blockingIssues.isEmpty, "\(entry.id) passes validation, so it should no longer be a draft")
        }
    }
}
