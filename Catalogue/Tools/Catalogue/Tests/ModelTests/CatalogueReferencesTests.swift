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

    @Test("A species link in a warning must open an entry the catalogue has")
    func warningLinksResolve() {
        let warned = ForageSpecies(
            id: "alpha", commonName: "Alpha", scientificName: "Testus alpha", group: .greens, origin: .native,
            caution: .careRequired, summary: "A test.", habitat: "Nowhere.", identification: "Unmistakable.",
            edibleParts: "Leaves.", preparation: "Boil.",
            warnings: ["Fine.", "Unlike [beta](forage-species:beta) and [ghost](forage-species:ghost), it is hairy."]
        )
        let dangling = CatalogueReferences.dangling(in: [warned, entry("beta")])
        #expect(dangling["alpha"]?.map(\.label) == ["warnings[1]"])
        #expect(dangling["alpha"]?.first?.message.contains("ghost") == true)
    }

    @Test("Species links are read out of prose, and web links are not")
    func speciesLinkParsing() {
        let text = "Unlike [hemlock](forage-species:hemlock), not [a web link](https://example.org), or [Wild carrot](forage-species:wild-carrot)."
        #expect(SpeciesLink.ids(in: text) == ["hemlock", "wild-carrot"])
    }
}
