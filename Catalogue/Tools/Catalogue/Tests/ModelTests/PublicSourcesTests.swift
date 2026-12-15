import Foundation
import Testing

import ForageCatalogue

@Suite("Public sources")
struct PublicSourcesTests {
    private let cleaner = PublicSources()

    @Test("Working wording is removed and the citation kept", arguments: [
        ("Flora of New Zealand vol. IV, 'Urtica' — verbatim", "Flora of New Zealand vol. IV, 'Urtica' — verbatim"),
        ("Knox 2013, p. 48 (owner's PDF, searched with the PDF tool)", "Knox 2013, p. 48"),
        (
            "Knox 2013 (owner's copy, all rights reserved, restated), pp. 4-5",
            "Knox 2013 (all rights reserved, restated), pp. 4-5"
        ),
        (
            "DOC Weeds, 'Broom' (https://doc.nz/x, read via r.jina.ai, restated)",
            "DOC Weeds, 'Broom' (https://doc.nz/x, restated)"
        ),
        (
            "Site, 'Page', https://example.org/a (read through r.jina.ai), retrieved 09/11/2026",
            "Site, 'Page', https://example.org/a, retrieved 09/11/2026"
        ),
        (
            "Blog, 'Dye' — restated; paired on the owner's word 02/12/2026; alum only",
            "Blog, 'Dye' — restated; alum only"
        ),
        ("Owner link round 16/11/2026: Plants For A Future, 'Rhus'", "Plants For A Future, 'Rhus'"),
        ("Curly Dock Dyeing, https://example.org/curly-dock/403", "Curly Dock Dyeing, https://example.org/curly-dock/403")
    ])
    func workingWordingRemoved(source: String, expected: String) {
        #expect(cleaner.citation(from: source) == expected)
    }

    @Test("A line that is only a working note is dropped")
    func workingNoteDropped() {
        #expect(cleaner.citation(from: "Held back pending the owner: PFAF hedges") == nil)
    }

    @Test("An entry lists its field citations once, in page order")
    func fieldCitationsInPageOrder() {
        let entry: [String: Any] = [
            "sources": ["Sweep 01/11/2026: a working line"],
            "identification": ["sources": ["B", "A"], "text": ""],
            "summary": ["sources": ["A"], "text": ""],
            "uses": [["kind": "dye", "method": ["sources": ["C", "B"], "text": ""]]]
        ]
        #expect(cleaner.sources(for: entry) == ["A", "B", "C"])
    }

    @Test("Checklist credits are cleaned and listed after the page's text fields")
    func checkCitations() {
        let entry: [String: Any] = [
            "summary": ["sources": ["A"], "text": ""],
            "checks": [["kind": "identify", "text": ["sources": ["D (owner's PDF)", "A"], "text": "Leaves."]]]
        ]
        #expect(cleaner.sources(for: entry) == ["A", "D"])
        let checks = cleaner.publicEntry(entry)["checks"] as? [[String: Any]]
        let text = checks?.first?["text"] as? [String: Any]
        #expect(text?["sources"] as? [String] == ["D", "A"])
    }

    @Test("The note to the editor ships as a marker only")
    func sourcingNoteBecomesMarker() {
        let noted = cleaner.publicEntry(["id": "a", "sourcingNote": "Owed a card, which is the owner's to write."])
        #expect(noted["sourcingNote"] as? String == PublicSources.sourcingNoteMarker)
        #expect(cleaner.publicEntry(["id": "b"])["sourcingNote"] == nil)
    }

    @Test("Every catalogue entry ships citations free of working wording")
    func shippedCatalogueIsClean() throws {
        let url = try #require(CatalogueLocator.search(from: URL(fileURLWithPath: #filePath)))
        let species = try CatalogueFile.load(from: url)
        let exported = try AppExport.publicCatalogue(species)
        let entries = try #require(try JSONSerialization.jsonObject(with: exported) as? [[String: Any]])

        #expect(entries.count == species.count)
        for entry in entries {
            let id = entry["id"] as? String ?? "?"
            let citations = entry["sources"] as? [String] ?? []
            #expect(!citations.isEmpty, "\(id) has no field citation, so the app would show no sources")
            for citation in citations {
                #expect(cleaner.citation(from: citation) == citation, "\(id): \(citation)")
            }
        }
    }
}
