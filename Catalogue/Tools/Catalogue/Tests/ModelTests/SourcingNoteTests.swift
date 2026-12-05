import Foundation
import Testing

import ForageCatalogue

@Suite("Sourcing note")
struct SourcingNoteTests {
    @Test("The note survives a JSON round trip")
    func roundTrip() throws {
        let species = makeSpecies(sourcingNote: "Knox, A Forager's Treasury.")
        let data = try JSONEncoder().encode(species)
        let decoded = try JSONDecoder().decode(ForageSpecies.self, from: data)
        #expect(decoded.sourcingNote == "Knox, A Forager's Treasury.")
    }

    @Test("An entry with no note decodes with none")
    func missingKeyDecodes() throws {
        let json = """
        {
          "id": "test", "commonName": "Test", "scientificName": "Testus",
          "group": "greens", "origin": "introduced", "caution": "straightforward",
          "months": [], "summary": {"text": "s", "sources": []},
          "habitat": {"text": "h", "sources": []},
          "identification": {"text": "i", "sources": []},
          "edibleParts": {"text": "e", "sources": []},
          "preparation": {"text": "p", "sources": []},
          "lookalikes": [], "warnings": [], "sources": [], "recipes": [], "photos": []
        }
        """
        let decoded = try JSONDecoder().decode(ForageSpecies.self, from: Data(json.utf8))
        #expect(decoded.sourcingNote == nil)
    }

    /// Everything is cited and what is missing is text only a person may write. Without the
    /// advisory, such an entry is indistinguishable in the data from a finished one.
    @Test("A note is an advisory that quotes it, never a reason to fail the build")
    func noteIsAdvisory() {
        let owed = makeSpecies(sourcingNote: "The warning says one death; the record is two.")
        let issue = owed.validationIssues.first { $0.field == .sourcingNote }
        #expect(issue?.severity == .advisory)
        #expect(owed.isPublishable)
        #expect(issue?.message.contains("The warning says one death; the record is two.") == true)

        for note in [nil, "", "   "] as [String?] {
            let blank = makeSpecies(sourcingNote: note)
            #expect(!blank.validationIssues.contains { $0.field == .sourcingNote })
        }
    }

    @Test("with(sourcingNote:) replaces only the note, and can clear it")
    func withSourcingNote() {
        let species = makeSpecies(sourcingNote: nil)
        let noted = species.with(sourcingNote: "Langlands, Foraging New Zealand.")
        #expect(noted.sourcingNote == "Langlands, Foraging New Zealand.")
        #expect(noted.commonName == species.commonName)
        #expect(noted.with(sourcingNote: .some(nil)).sourcingNote == nil)
    }

    @Test("A draft owed a person's text waits on that person; a shipped one or one with no note does not")
    func awaitsPerson() {
        let owed = makeSpecies(sourcingNote: "Owner finding a preparation.").with(draft: true)
        #expect(owed.awaitsPerson)
        #expect(!owed.awaitsUseReview)
        #expect(!makeSpecies(sourcingNote: nil).with(draft: true).awaitsPerson)
        #expect(!makeSpecies(sourcingNote: "Owner finding a preparation.").awaitsPerson)
    }

    private func makeSpecies(sourcingNote: String?) -> ForageSpecies {
        ForageSpecies(
            id: "test",
            commonName: "Test plant",
            scientificName: "Testus planta",
            group: .greens,
            origin: .introduced,
            caution: .straightforward,
            summary: "A plant for testing.",
            habitat: "Test ground.",
            habitats: [.forest],
            identification: "Looks like a test.",
            edibleParts: "Leaves.",
            preparation: "Boil.",
            sources: ["Knox, A Forager's Treasury (Allen & Unwin, 2013)."],
            // An entry with no photograph is blocking, so the fixture carries one.
            photos: [SpeciesPhoto(fileName: "test-1.heic", caption: "Whole plant.", credit: "Someone (CC BY 4.0)")],
            sourcingNote: sourcingNote
        )
    }
}
