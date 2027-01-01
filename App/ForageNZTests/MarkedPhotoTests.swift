import Foundation
import Testing

@testable import ForageNZ

/// Which photos point at a part, and how they say so.
@Suite("Marked photos")
struct MarkedPhotoTests {
    private static let leaves = PhotoMark(scope: .food, part: "Young leaves", reviewed: true)
    private static let dyeLeaves = PhotoMark(scope: .use(.dye), part: "Leaves", reviewed: true)

    private func page(caution: CautionLevel = .careRequired, marks: [[PhotoMark]]) -> InfoPageModel {
        let species = ForageSpecies(
            id: "dandelion", commonName: "Dandelion", scientificName: "Taraxacum officinale",
            group: .greens, origin: .introduced, caution: caution,
            summary: "s", habitat: "h", identification: "i", edibleParts: "Young leaves.", preparation: "p",
            uses: [SpeciesUse(kind: .dye, parts: "The leaves.", method: "Simmer.")],
            photos: marks.enumerated().map { index, marks in
                SpeciesPhoto(fileName: "\(index).heic", caption: "Leaf", credit: "(c) A (CC BY)", marks: marks)
            }
        )
        return InfoPageModel(species: species, lookalikeCards: [], associationCards: [])
    }

    @Test("Each section shows only the photos of its own parts")
    func photosPerSection() {
        let page = page(marks: [[Self.leaves, Self.dyeLeaves], [Self.dyeLeaves], []])

        #expect(page.identificationPhotos.map(\.id) == ["0.heic", "1.heic", "2.heic"])
        #expect(page.identificationPhotos.allSatisfy { $0.labels.isEmpty }, "the main strip points at no part")
        #expect(page.ediblePartPhotos.map(\.id) == ["0.heic"])
        #expect(page.ediblePartPhotos.first?.labels == ["Young leaves"])
        #expect(page.partPhotos(for: page.species.uses[0]).map(\.id) == ["0.heic", "1.heic"])
        #expect(page.partPhotos(for: page.species.uses[0]).first?.labels == ["Dye: leaves"])
    }

    @Test("The main strip shows the edible part first, the rest in catalogue order")
    func ediblePartFirst() {
        let page = page(marks: [[], [Self.dyeLeaves], [Self.leaves], [], [Self.leaves]])
        #expect(page.identificationPhotos.map(\.id) == ["2.heic", "4.heic", "0.heic", "1.heic", "3.heic"])
    }

    @Test("Off food, or with an unconfirmed mark, the main strip keeps the catalogue's order")
    func orderKeptOffFood() {
        #expect(page(caution: .doNotEat, marks: [[], [Self.leaves]]).identificationPhotos.map(\.id) == ["0.heic", "1.heic"])
        #expect(page(marks: [[], [PhotoMark(scope: .food, part: "Young leaves")]]).identificationPhotos.map(\.id) == ["0.heic", "1.heic"])
    }

    @Test("An unconfirmed mark is never shown")
    func unreviewedIsHidden() {
        let page = page(marks: [[PhotoMark(scope: .food, part: "Young leaves")]])
        #expect(page.ediblePartPhotos.isEmpty)
    }

    @Test("Nothing is shown as an edible part on an entry that is not food", arguments: [
        CautionLevel.doNotEat, .notFood, .psychoactive,
    ])
    func noFoodPhotosOffFood(caution: CautionLevel) {
        #expect(page(caution: caution, marks: [[Self.leaves]]).ediblePartPhotos.isEmpty)
    }

    @Test("VoiceOver hears the part with the photo, and one part once")
    func accessibility() {
        let page = page(marks: [[Self.leaves, Self.leaves, Self.dyeLeaves]])
        #expect(page.ediblePartPhotos.map(\.accessibilityLabel) == ["Leaf. Part shown: Young leaves"])
        #expect(page.identificationPhotos.map(\.accessibilityLabel) == ["Leaf"])
    }

    /// The catalogue project checks each mark against its text before exporting it. What the app
    /// can check is that the export let no proposal through.
    @Test("Every mark in the shipped catalogue is confirmed, and food marks are only on food")
    func shippedMarksAreConfirmed() async throws {
        for entry in try await BundledSpeciesRepository().loadSpecies() {
            for mark in entry.photos.flatMap(\.marks) {
                #expect(mark.reviewed, "\(entry.id) ships the unconfirmed mark “\(mark.part)”")
                #expect(mark.scope != .food || entry.caution.isHarvestable, "\(entry.id) is not food but marks “\(mark.part)”")
            }
        }
    }
}
