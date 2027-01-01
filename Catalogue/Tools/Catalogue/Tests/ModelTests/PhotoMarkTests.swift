import Foundation
import Testing

import ForageCatalogue

/// Marks point at food on a photo, so what may carry one, and what ships, is a safety rule.
@Suite("Photo marks")
struct PhotoMarkTests {
    private func entry(
        caution: CautionLevel = .straightforward,
        edibleParts: SourcedText = "Young leaves, raw. The root, cooked. The berries and green fruit are not food.",
        uses: [SpeciesUse] = [],
        credit: String = "(c) Someone, some rights reserved (CC BY)",
        marks: [PhotoMark]
    ) -> ForageSpecies {
        ForageSpecies(
            id: "test", commonName: "Test", scientificName: "Testus testa", group: .greens, origin: .introduced,
            caution: caution, summary: "A summary.", habitat: "Somewhere.", habitats: [.forest],
            identification: "Distinctive.", edibleParts: edibleParts, preparation: "Boil.",
            warnings: ["Take care."], sources: ["A Book, p. 1"], uses: uses,
            photos: [SpeciesPhoto(fileName: "test-1.heic", caption: "Leaf", credit: credit, marks: marks)]
        )
    }

    private func dye(_ parts: String) -> SpeciesUse {
        SpeciesUse(kind: .dye, parts: SourcedText(parts, sources: ["A Book"]), method: SourcedText("Simmer.", sources: ["A Book"]))
    }

    private func food(_ part: String, reviewed: Bool = true) -> PhotoMark {
        PhotoMark(scope: .food, part: part, reviewed: reviewed)
    }

    // MARK: - Rules

    @Test("A confirmed mark in the text's own words is fine", arguments: [
        "Young leaves", "young leaf", "Root — cooked", "Young leaves — raw",
    ])
    func validFoodMark(part: String) {
        #expect(entry(marks: [food(part)]).isPublishable)
    }

    @Test("A part the text does not name blocks", arguments: [
        "Stem", "Old leaves", "Root — raw", "Leaves — cooked", "", " — ", "Root — ",
    ])
    func unnamedPartBlocks(part: String) {
        #expect(!entry(marks: [food(part)]).isPublishable)
    }

    /// The poisoning case: raw belongs to the leaves, and the root is only safe cooked.
    @Test("A qualifier the text gives another part blocks, whatever separates the two", arguments: [
        "Leaves, raw or cooked; the root is eaten cooked.",
        "Leaves, raw, and the root, cooked.",
        "The leaves raw and the root cooked.",
        "The root, cooked. The leaves, raw.",
        "The root, cooked, and the leaves, raw.",
    ])
    func borrowedQualifierBlocks(text: SourcedText) {
        #expect(entry(edibleParts: text, marks: [food("Root — cooked"), food("Leaves — raw")]).isPublishable)
        for label in ["Root — raw", "raw", "is", "the", "Root — cooked — raw"] {
            #expect(!entry(edibleParts: text, marks: [food(label)]).isPublishable, "\(label)")
        }
    }

    @Test("A label that leaves out what the text asks of the part is questioned")
    func omittedQualifierIsDoubted() throws {
        let species = entry(marks: [])
        let photo = try #require(species.photos.first)
        #expect(species.markCheck(food("Root"), on: photo).doubts.count == 1)
        #expect(species.markCheck(food("Root — cooked"), on: photo).doubts.isEmpty)
    }

    @Test("No food mark on an entry that is not food", arguments: [CautionLevel.doNotEat, .notFood, .psychoactive])
    func foodMarkOffFood(caution: CautionLevel) {
        let species = entry(caution: caution, edibleParts: "None.", uses: [dye("The leaves.")], marks: [food("None")])
        #expect(species.blockingIssues.contains { $0.message.contains("not food") })
    }

    @Test("A use mark is allowed on a do-not-eat entry, against that use's own text")
    func useMarkOnDoNotEat() {
        func marked(_ kind: UseKind, _ part: String) -> ForageSpecies {
            entry(
                caution: .doNotEat, edibleParts: "None.", uses: [dye("The leaves.")],
                marks: [PhotoMark(scope: .use(kind), part: part, reviewed: true)]
            )
        }
        #expect(marked(.dye, "Leaves").isPublishable)
        #expect(!marked(.dye, "Roots").isPublishable)
        #expect(!marked(.fibre, "Leaves").isPublishable, "the entry has no fibre use")
    }

    @Test("A mark cannot say which of two uses of one kind it means")
    func ambiguousUseBlocks() {
        let species = entry(
            uses: [dye("The leaves."), dye("The roots.")],
            marks: [PhotoMark(scope: .use(.dye), part: "Leaves", reviewed: true)]
        )
        #expect(!species.isPublishable)
    }

    @Test("Only licences that allow a tag beside the photo", arguments: [
        ("(c) A, some rights reserved (CC BY)", true),
        ("(c) A, some rights reserved (CC-BY)", true),
        ("A (CC BY 4.0)", true),
        ("(c) A, some rights reserved (CC BY-NC)", true),
        ("A, no rights reserved", true),
        ("A (CC0)", true),
        ("Colin C. Ogle / NZPCN, public domain", true),
        ("(c) A, some rights reserved (CC BY-SA)", true),
        ("A, CC BY-SA 4.0, via Pl@ntNet", true),
        ("(c) A, some rights reserved (CC BY-NC-SA)", true),
        ("A (CC BY-SA-ND)", false),
        ("(c) A, some rights reserved (CC BY-ND)", false),
        ("(c) A, some rights reserved (CC-BY-NC-ND)", false),
        ("(c) A, all rights reserved", false),
        ("A", false),
    ])
    func licences(credit: String, allowed: Bool) {
        #expect(entry(credit: credit, marks: [food("Young leaves")]).isPublishable == allowed)
    }

    @Test("A wrong proposal is reported, never blocking, because it never ships")
    func unreviewedNeverBlocks() {
        let species = entry(marks: [food("Stem", reviewed: false)])
        #expect(species.isPublishable)
        #expect(species.validationIssues.contains { $0.label == "photos[0]" && $0.severity == .advisory })
    }

    @Test("A part named only where the text says what not to eat is questioned")
    func cautionarySentenceIsDoubted() throws {
        let species = entry(marks: [])
        let check = species.markCheck(food("Berries"), on: try #require(species.photos.first))
        #expect(check.problems.isEmpty)
        #expect(check.doubts.count == 1)
    }

    // MARK: - JSON

    @Test("Marks survive a save and reload, and a photo without any writes no key")
    func json() throws {
        let marks = [
            food("Young leaves"),
            PhotoMark(scope: .use(.dye), part: "Leaves"),
        ]
        let photo = SpeciesPhoto(fileName: "a.heic", caption: "Leaf", credit: "A (CC BY)", marks: marks)
        let data = try CatalogueFile.encoder().encode(photo)
        #expect(try CatalogueFile.decoder().decode(SpeciesPhoto.self, from: data) == photo)

        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains("\"scope\" : \"food\"") && text.contains("\"scope\" : \"dye\""))
        let bare = try CatalogueFile.encoder().encode(photo.with(marks: []))
        #expect(try #require(String(data: bare, encoding: .utf8)).contains("marks") == false)
    }

    @Test("An unknown scope fails to decode rather than passing as food")
    func unknownScope() {
        let json = Data(#"{"scope": "medicine", "part": "Leaves", "reviewed": true}"#.utf8)
        #expect(throws: DecodingError.self) { try CatalogueFile.decoder().decode(PhotoMark.self, from: json) }
    }

    @Test("Export ships confirmed marks as they are and drops proposals")
    func exportDropsProposals() throws {
        let kept = food("Young leaves")
        let exported = try AppExport.publicCatalogue([entry(marks: [kept, food("Root", reviewed: false)])])
        let decoded = try CatalogueFile.decoder().decode([ForageSpecies].self, from: exported)
        #expect(decoded.first?.photos.first?.marks == [kept])

        let onlyProposals = try AppExport.publicCatalogue([entry(marks: [food("Root", reviewed: false)])])
        #expect(try onlyProposals == AppExport.publicCatalogue([entry(marks: [])]))
    }
}

@Suite("Parts read from a text")
struct PartTextTests {
    @Test("Each part keeps the qualifier its text gives it", arguments: [
        ("Young leaves, raw or cooked as greens.", ["Young leaves — raw or cooked as greens"]),
        ("Young shoots and tips before flowering.", ["Young shoots — before flowering", "Tips — before flowering"]),
        ("The ripe red aril (the soft cup around the seed), flesh only.", ["Ripe red aril — flesh only"]),
        ("The green leaves are eaten as a vegetable.", ["Green leaves"]),
        ("Fruit - raw or cooked.", ["Fruit — raw or cooked"]),
        ("The ripe fruit. The leaves, stems and green fruit are not food.", ["Ripe fruit"]),
        ("Everything else is poisonous, including the seed.", []),
        ("The plant. Especially once it starts to flower.", []),
        ("Young tips and leaves, picked before the plant flowers.", [
            "Young tips — picked before the plant flowers", "Leaves — picked before the plant flowers",
        ]),
        ("Leaf stalks and flower heads.", ["Leaf stalks", "Flower heads"]),
        ("Firm brackets.", ["Firm brackets"]),
        ("The bead-like strings.", ["Bead-like strings"]),
        ("The grape-like branchlets, eaten raw.", ["Grape-like branchlets — raw"]),
        ("The whole fruitbody while it is young.", ["Whole fruitbody — while it is young"]),
    ])
    func phrases(text: String, expected: [String]) {
        #expect(PartText(text).phrases.map(\.label) == expected)
    }

    /// The editor offers these and the survey writes them, so each must pass the rule it will be
    /// checked against.
    @Test("Every part offered from the real catalogue is one its text names")
    func offeredPartsAreNamed() throws {
        let url = try #require(CatalogueLocator.search(from: URL(fileURLWithPath: #filePath)))
        for entry in try CatalogueFile.load(from: url) {
            for text in [entry.edibleParts.text] + entry.uses.map(\.parts.text) {
                let parts = PartText(text)
                for phrase in parts.phrases {
                    #expect(parts.names(plainly: phrase.label), "\(entry.id): “\(phrase.label)” is not in “\(text)”")
                }
            }
        }
    }
}

@Suite("Part photo survey")
struct PartPhotoSurveyTests {
    private func proposals(parts: String, caption: String, credit: String = "A (CC BY)", caution: CautionLevel = .straightforward) -> [String] {
        let species = ForageSpecies(
            id: "test", commonName: "Test", scientificName: "Testus", group: .greens, origin: .introduced,
            caution: caution, summary: "s", habitat: "h", identification: "i",
            edibleParts: SourcedText(parts), preparation: "p",
            photos: [SpeciesPhoto(fileName: "a.heic", caption: caption, credit: credit)]
        )
        let marks = PartPhotoSurvey.proposing(on: species).photos[0].marks
        #expect(marks.allSatisfy { !$0.reviewed })
        return marks.map(\.part)
    }

    @Test("A caption that names the part proposes it, unconfirmed")
    func proposes() {
        #expect(proposals(parts: "Ripe fruit, raw.", caption: "Ripe fruit") == ["Ripe fruit — raw"])
        #expect(proposals(parts: "Leaves and flowers.", caption: "Flowers and toothed leaves") == ["Leaves", "Flowers"])
    }

    @Test("A caption of another part, stage or setting proposes nothing", arguments: [
        ("Ripe fruit.", "Unripe fruit beside spent flowers"),
        ("Ripe fruit.", "Fruit"),
        ("Fruit.", "Green fruit"),
        ("Fruit.", "Unripe fruit"),
        ("Young shoots.", "Leafy shoots"),
        ("Tightly curled fronds.", "Twice-divided frond"),
        ("Leaves.", "Clump with leaves and flowers"),
        ("Flowers.", "Flower buds"),
        ("The berries are not food.", "Berries"),
        ("Root.", "Leaves"),
    ])
    func declines(parts: String, caption: String) {
        #expect(proposals(parts: parts, caption: caption).isEmpty)
    }

    @Test("Nothing is proposed off food or on a no-derivatives photo")
    func safety() {
        #expect(proposals(parts: "Leaves.", caption: "Leaves", caution: .doNotEat).isEmpty)
        #expect(proposals(parts: "Leaves.", caption: "Leaves", credit: "A (CC BY-ND)").isEmpty)
    }

    @Test("A photo that carries a mark is left alone, so a second run changes nothing")
    func secondRunIsNoOp() throws {
        let url = try #require(CatalogueLocator.search(from: URL(fileURLWithPath: #filePath)))
        let once = try CatalogueFile.load(from: url).map(PartPhotoSurvey.proposing(on:))
        #expect(once.map(PartPhotoSurvey.proposing(on:)) == once)
        #expect(AppExport.blockers(in: once).isEmpty, "proposals never block")
    }

    @Test("A gap closes only when a confirmed photo shows the part")
    func gaps() {
        func entry(reviewed: Bool) -> ForageSpecies {
            ForageSpecies(
                id: "test", commonName: "Test", scientificName: "Testus", group: .greens, origin: .introduced,
                caution: .straightforward, summary: "s", habitat: "h", identification: "i",
                edibleParts: "Leaves, raw. Roots.", preparation: "p",
                photos: [SpeciesPhoto(fileName: "a.heic", caption: "Leaf", credit: "A (CC BY)", marks: [
                    PhotoMark(scope: .food, part: "Leaves — raw", reviewed: reviewed)
                ])]
            )
        }
        #expect(PartPhotoSurvey.gaps(in: [entry(reviewed: false)]).map(\.part) == ["Leaves — raw", "Roots"])
        #expect(PartPhotoSurvey.gaps(in: [entry(reviewed: true)]).map(\.part) == ["Roots"])
    }
}

@Suite("Part review")
struct PartReviewTests {
    private static let proposal = PhotoMark(scope: .food, part: "Leaves")

    private func entry(_ id: String, group: ForageGroup = .greens, marks: [PhotoMark]) -> ForageSpecies {
        ForageSpecies(
            id: id, commonName: id, scientificName: "Testus", group: group, origin: .introduced,
            caution: .straightforward, summary: "s", habitat: "h", identification: "i",
            edibleParts: "Leaves and roots.", preparation: "p",
            photos: [SpeciesPhoto(fileName: "\(id).heic", caption: "Leaf", credit: "A (CC BY)", marks: marks)]
        )
    }

    @Test("The queue holds unconfirmed marks only, and can be cut to one group")
    func queue() {
        let species = [
            entry("a", marks: [Self.proposal, PhotoMark(scope: .food, part: "Roots", reviewed: true)]),
            entry("b", group: .fruit, marks: [Self.proposal]),
        ]
        #expect(PartReview.queue(in: species).map(\.speciesID) == ["a", "b"])
        #expect(PartReview.queue(in: species, group: .fruit).map(\.speciesID) == ["b"])
        #expect(PartReview.queue(in: species, group: .fungi).isEmpty)
    }

    @Test("Confirming and rejecting each take the mark out of the queue, and only it")
    func outcomes() {
        let other = PhotoMark(scope: .food, part: "Roots")
        let species = entry("a", marks: [Self.proposal, other])

        let confirmed = species.replacing(Self.proposal, with: Self.proposal.confirmed, onPhoto: "a.heic")
        #expect(confirmed.photos[0].marks == [Self.proposal.confirmed, other])
        #expect(PartReview.queue(in: [confirmed]).map(\.mark) == [other])

        let rejected = species.replacing(Self.proposal, with: nil, onPhoto: "a.heic")
        #expect(rejected.photos[0].marks == [other])
        #expect(species.replacing(Self.proposal, with: nil, onPhoto: "elsewhere.heic") == species)
    }

    @Test("Changing a confirmed mark asks for it to be confirmed again")
    func editsNeedConfirming() {
        let confirmed = Self.proposal.confirmed
        #expect(!confirmed.with(part: "Roots").reviewed)
        #expect(confirmed.with(part: "Leaves").reviewed)
    }
}
