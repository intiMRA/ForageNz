import Foundation
import Testing

import ForageCatalogue

@Suite("Catalogue references")
struct CatalogueReferencesTests {
    private func entry(_ id: String, lookalike: String? = nil, partner: String? = nil) -> ForageSpecies {
        ForageSpecies(
            id: id, commonName: id, scientificName: "Testus \(id)", group: .fungi, origin: .native,
            caution: .careRequired, summary: "A test.", habitat: "Nowhere.", identification: "Unmistakable.",
            edibleParts: "None.", preparation: "None.",
            lookalikes: lookalike.map { [Lookalike(name: "Other", risk: .toxic, howToTell: "Look.", entry: $0)] } ?? [],
            associations: partner.map { [Association(kind: .mycorrhizalPartner, entry: $0, note: "Under it.")] } ?? []
        )
    }

    @Test("A lookalike or partner the catalogue lacks is a blocking issue on the entry that names it")
    func danglingReferencesBlock() {
        let catalogue = [entry("alpha", lookalike: "ghost", partner: "beta"), entry("beta", partner: "phantom")]
        let dangling = CatalogueReferences.dangling(in: catalogue)

        #expect(dangling["alpha"]?.map(\.label) == ["lookalikes[0]"])
        #expect(dangling["beta"]?.map(\.label) == ["associations[0]"])
        #expect(dangling.values.joined().allSatisfy { $0.severity == .blocking })
    }

    @Test("A catalogue whose references all resolve has nothing to report")
    func resolvedReferencesPass() {
        let catalogue = [entry("alpha", lookalike: "beta"), entry("beta", partner: "alpha")]
        #expect(CatalogueReferences.dangling(in: catalogue).isEmpty)
    }

    @Test("An id no app has compiled still decodes: the catalogue holds ids as text")
    func unknownEntryDecodes() throws {
        let json = Data("""
        {"name":"Ghost","risk":"deadly","howToTell":"Nothing.","entry":"not-a-species"}
        """.utf8)
        #expect(try CatalogueFile.decoder().decode(Lookalike.self, from: json).entry == "not-a-species")
    }
}
