import Foundation
import Testing

import ForageCatalogue

@Suite("SpeciesID generation")
struct SpeciesIDGeneratorTests {
    @Test("Case names are camelCase of the id, and rendering is deterministic")
    func caseNames() {
        #expect(SpeciesIDGenerator.caseName(for: "death-cap") == "deathCap")
        #expect(SpeciesIDGenerator.caseName(for: "red-pored-boletes") == "redPoredBoletes")
        #expect(SpeciesIDGenerator.caseName(for: "puha") == "puha")
        #expect(SpeciesIDGenerator.caseName(for: "default") == "`default`", "a keyword id must still compile")
        #expect(SpeciesIDGenerator.render(ids: ["b", "a", "b"]) == SpeciesIDGenerator.render(ids: ["a", "b"]))
    }
}
