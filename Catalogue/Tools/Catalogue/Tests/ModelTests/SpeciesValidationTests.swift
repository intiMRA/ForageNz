import Foundation
import Testing

import ForageCatalogue

@Suite("Species validation")
struct SpeciesValidationTests {
    private func makeSpecies(
        id: String = "test",
        commonName: String = "Test",
        scientificName: String = "Testus testa",
        origin: ForageOrigin = .introduced,
        caution: CautionLevel = .straightforward,
        months: [ForageMonth] = [],
        summary: SourcedText = "A summary.",
        habitat: SourcedText = "Somewhere.",
        habitats: [Habitat] = [.forest],
        identification: SourcedText = "Distinctive.",
        edibleParts: SourcedText = "Leaves.",
        preparation: SourcedText = "Boil.",
        lookalikes: [Lookalike] = [],
        checks: [FieldCheck] = [],
        associations: [Association] = [],
        warnings: [String] = [],
        harvestEthics: SourcedText? = nil,
        sources: [String] = ["A Book, p. 1"],
        recipes: [Recipe] = [],
        // One photo by default, because an entry with none is no longer complete: a page that
        // cannot be identified from text alone and has nothing to look at is blocking whatever
        // its caution. Tests about photos pass `photos: []` deliberately.
        photos: [SpeciesPhoto] = [SpeciesPhoto(fileName: "test-1.heic", caption: "Whole plant.", credit: "Someone (CC BY 4.0)")]
    ) -> ForageSpecies {
        ForageSpecies(
            id: id, commonName: commonName, scientificName: scientificName,
            group: .greens, origin: origin, caution: caution, months: months,
            summary: summary, habitat: habitat, habitats: habitats, identification: identification,
            edibleParts: edibleParts, preparation: preparation,
            lookalikes: lookalikes, checks: checks, associations: associations, warnings: warnings, harvestEthics: harvestEthics,
            sources: sources, recipes: recipes, photos: photos
        )
    }

    /// The shape a `.psychoactive` entry has to reach: months and a photo are blocking there,
    /// where every other case leaves them advisory.
    private func makePsychoactive(
        months: [ForageMonth] = [.may],
        photos: [SpeciesPhoto] = [SpeciesPhoto(fileName: "test-1.heic", caption: "Cap.", credit: "Someone (CC BY 4.0)")],
        edibleParts: SourcedText = "None.",
        warnings: [String] = ["Class A."]
    ) -> ForageSpecies {
        makeSpecies(
            caution: .psychoactive, months: months,
            edibleParts: edibleParts, warnings: warnings, photos: photos
        )
    }

    private func fields(_ species: ForageSpecies, severity: ValidationIssue.Severity) -> Set<ValidationField> {
        Set(species.validationIssues.filter { $0.severity == severity }.map(\.field))
    }

    /// `photos[2]`-style labels, for rules that point at one element of a list.
    private func labels(_ species: ForageSpecies, severity: ValidationIssue.Severity) -> Set<String> {
        Set(species.validationIssues.filter { $0.severity == severity }.map(\.label))
    }

    @Test("A complete entry has nothing blocking")
    func completeEntryPasses() {
        let species = makeSpecies()
        #expect(species.isPublishable)
        #expect(species.blockingIssues.isEmpty)
    }

    @Test("Missing prose the app renders is blocking")
    func missingProseBlocks() {
        let species = makeSpecies(scientificName: "", summary: "  ", habitat: "", habitats: [], identification: "")
        let blocking = fields(species, severity: .blocking)
        #expect(blocking.isSuperset(of: [.scientificName, .summary, .habitat, .habitats, .identification]))
        #expect(!species.isPublishable)
    }

    @Test("Edibility text that attributes a claim in the prose is blocking")
    func attributedEdibilityBlocks() {
        let species = makeSpecies(
            edibleParts: "Leaves. Jacobson says they are less bitter than dandelion leaves.",
            preparation: "Steam them (Eat The Weeds, restated).",
            warnings: ["Mildly poisonous.", "One forager found them hard on the stomach."]
        )
        let blocking = labels(species, severity: .blocking)
        #expect(blocking.isSuperset(of: ["edibleParts", "preparation", "warnings[1]"]))
        #expect(!blocking.contains("warnings[0]"))
    }

    @Test("Recipes on an at-risk or threatened species are blocking")
    func recipesOnThreatenedSpeciesBlock() {
        let recipes = [Recipe(title: "Frittata", method: "Whisk.")]
        let atRisk = makeSpecies(
            harvestEthics: "This species is at risk. If you harvest it, take only a little.", recipes: recipes)
        let threatened = makeSpecies(
            harvestEthics: "Listed Threatened – Nationally Vulnerable. Do not harvest it.", recipes: recipes)
        let atRiskWithoutRecipes = makeSpecies(harvestEthics: "This species is at risk.")
        #expect(fields(atRisk, severity: .blocking).contains(.recipes))
        #expect(fields(threatened, severity: .blocking).contains(.recipes))
        #expect(atRiskWithoutRecipes.isPublishable)
    }

    @Test("Recipes on a Not Threatened species pass")
    func recipesOnNotThreatenedSpeciesPass() {
        let species = makeSpecies(
            harvestEthics: "Not Threatened. Be mindful when foraging. Take only what you need.",
            recipes: [Recipe(title: "Frittata", method: "Whisk.", sourceURL: URL(string: "https://example.org/frittata"))])
        #expect(species.isPublishable)
    }

    @Test("Regional cautions on a Not Threatened species don't block its recipes")
    func regionalCautionsDoNotBlockRecipes() {
        let recipes = [Recipe(title: "Frittata", method: "Whisk.", sourceURL: URL(string: "https://example.org/frittata"))]
        let regional = makeSpecies(
            harvestEthics: "Be mindful. Some regions rank it as more at risk. In Auckland (Regionally Endangered), don't.",
            recipes: recipes)
        let nationalAtRisk = makeSpecies(
            harvestEthics: "This species is at risk. Some regions rank it as more at risk. In Otago (Regionally Critical), don't.",
            recipes: recipes)
        #expect(regional.isPublishable)
        #expect(fields(nationalAtRisk, severity: .blocking).contains(.recipes))
    }

    @Test("Stated edibility text, and words that only contain a phrase, pass")
    func statedEdibilityPasses() {
        let species = makeSpecies(
            edibleParts: "Leaves. They are less bitter than dandelion leaves.",
            preparation: "Boil, then sauté with the findings of the day."
        )
        #expect(species.isPublishable)
    }

    @Test("A lookalike with no distinguishing check is blocking")
    func lookalikeNeedsHowToTell() {
        let species = makeSpecies(
            caution: .careRequired,
            lookalikes: [Lookalike(name: "Hemlock", risk: .deadly, howToTell: "   ", entry: "hemlock")]
        )
        #expect(labels(species, severity: .blocking).contains("lookalikes[0]"))
    }

    @Test("A species cannot name itself as a lookalike")
    func selfLookalikeBlocks() {
        let selfie = Lookalike(name: "Itself", risk: .toxic, howToTell: "Look harder.", entry: "hemlock")
        let species = makeSpecies(id: "hemlock", caution: .careRequired, lookalikes: [selfie])
        #expect(labels(species, severity: .blocking).contains("lookalikes[0]"))
        #expect(makeSpecies(id: "wild-fennel", caution: .careRequired, lookalikes: [selfie]).isPublishable)
    }

    @Test("A species cannot name itself as a partner")
    func selfAssociationBlocks() {
        let selfie = Association(kind: .mycorrhizalPartner, entry: "birch-bolete", note: "Under birch.")
        #expect(labels(makeSpecies(id: "birch-bolete", associations: [selfie]), severity: .blocking).contains("associations[0]"))
        #expect(makeSpecies(id: "silver-birch", associations: [selfie]).isPublishable)
    }

    @Test("A partner card with no note is blocking")
    func associationNeedsNote() {
        let blank = Association(kind: .mycorrhizalPartner, entry: "birch-bolete", note: "  ")
        #expect(labels(makeSpecies(associations: [blank]), severity: .blocking).contains("associations[0]"))
    }

    @Test("Identifiers cannot start with a digit — they become enum cases")
    func identifierNoLeadingDigit() {
        #expect(fields(makeSpecies(id: "2-leaf"), severity: .blocking).contains(.id))
    }

    @Test("A deadly lookalike cannot sit on a straightforward entry")
    func deadlyLookalikeRaisesCaution() {
        let deadly = Lookalike(name: "Hemlock", risk: .deadly, howToTell: "Purple-blotched stem.", entry: "hemlock")
        #expect(fields(makeSpecies(caution: .straightforward, lookalikes: [deadly]), severity: .blocking).contains(.caution))
        #expect(makeSpecies(caution: .careRequired, lookalikes: [deadly]).isPublishable)
    }

    @Test("A do-not-eat entry must claim no edible parts and say why")
    func doNotEatRules() {
        let claimsFood = makeSpecies(caution: .doNotEat, edibleParts: "Berries.", warnings: ["Lethal."])
        #expect(fields(claimsFood, severity: .blocking).contains(.edibleParts))

        let silent = makeSpecies(caution: .doNotEat, edibleParts: "None.", warnings: [])
        #expect(fields(silent, severity: .blocking).contains(.warnings))

        #expect(makeSpecies(caution: .doNotEat, edibleParts: "None.", warnings: ["Lethal."]).isPublishable)
    }

    /// Same two rules as a do-not-eat entry, for a different reason. A psilocybin mushroom is
    /// not poisonous, so nothing here stops an entry reading as a recipe except the rule that
    /// it must claim no edible parts, and nothing makes it state the law except the rule that
    /// it must carry a warning.
    @Test("A psychoactive entry must claim no edible parts and state its legal status")
    func psychoactiveRules() {
        #expect(fields(makePsychoactive(edibleParts: "Caps."), severity: .blocking).contains(.edibleParts))
        #expect(fields(makePsychoactive(warnings: []), severity: .blocking).contains(.warnings))
        #expect(makePsychoactive().isPublishable)
    }

    /// A not-food entry (lacebark, 27/11/2026) is in the guide for a use, so it claims no
    /// edible parts, carries no food recipes and must have a use written or planned.
    @Test("A not-food entry claims no edible parts and needs a use")
    func notFoodRules() {
        let planned = makeSpecies(caution: .notFood, edibleParts: "None.", preparation: "None.")
            .with(plannedUses: [.fibre])
        #expect(planned.isPublishable)
        #expect(fields(planned.with(edibleParts: "Bark."), severity: .blocking).contains(.edibleParts))
        #expect(fields(makeSpecies(caution: .notFood, edibleParts: "None."), severity: .blocking).contains(.uses))
        #expect(!CautionLevel.notFood.isHarvestable)
    }

    /// Months are advisory everywhere else, and that let the *least* finished of the five
    /// *Psilocybe* entries pass first: `liberty-cap` cleared validation carrying no months,
    /// no photos and no lookalike card, because nothing demanded any of them. (The photo half
    /// of that rule is now general — see `everyEntryNeedsAPhotograph` — so this case no longer
    /// carries one of its own.)
    @Test("A psychoactive entry must carry months, unlike every other caution level")
    func psychoactiveNeedsMonths() {
        #expect(fields(makePsychoactive(months: []), severity: .blocking).contains(.months))

        // Still only advisory for the cases a reader may actually harvest.
        let harvestable = makeSpecies(caution: .careRequired, months: [], warnings: ["Careful."])
        #expect(!fields(harvestable, severity: .blocking).contains(.months))
        #expect(harvestable.isPublishable)
    }

    /// Not gated on `caution.isHarvestable`, which is how it used to be: that gate excluded
    /// exactly `doNotEat` and `psychoactive`, the pages where mistaking the species costs most.
    @Test("Every entry needs a photograph, whatever its caution")
    func everyEntryNeedsAPhotograph() {
        for caution in CautionLevel.allCases {
            let species = makeSpecies(
                caution: caution,
                // Whatever else each case demands, so the only thing left is the photograph.
                months: [.may],
                edibleParts: caution.isHarvestable ? "Leaves." : "None.",
                warnings: ["Careful."],
                photos: []
            )
            #expect(
                fields(species, severity: .blocking).contains(.photos),
                "\(caution) should not be publishable with no photograph"
            )
        }
    }

    /// The property the screens ask instead of `!= .doNotEat`, which silently answered "yes,
    /// this is food" for any case added later.
    @Test("Only the two cases the reader may take are harvestable")
    func harvestableCases() {
        #expect(CautionLevel.allCases.filter(\.isHarvestable) == [.straightforward, .careRequired])
    }

    @Test("A care-required entry must say why care is needed")
    func careRequiredNeedsAReason() {
        #expect(fields(makeSpecies(caution: .careRequired), severity: .blocking).contains(.warnings))
        #expect(makeSpecies(caution: .careRequired, warnings: ["Cook it."]).isPublishable)
    }

    @Test("Native and endemic species need harvesting guidance", arguments: [ForageOrigin.native, .endemic])
    func indigenousNeedsEthics(origin: ForageOrigin) {
        #expect(fields(makeSpecies(origin: origin), severity: .blocking).contains(.harvestEthics))
        #expect(makeSpecies(origin: origin, harvestEthics: "Take sparingly.").isPublishable)
    }

    @Test("Introduced species and weeds are not held to tikanga guidance", arguments: [ForageOrigin.introduced, .pest])
    func nonIndigenousNeedsNoEthics(origin: ForageOrigin) {
        #expect(!fields(makeSpecies(origin: origin), severity: .blocking).contains(.harvestEthics))
    }

    @Test("No sources is advisory, a blank source is blocking")
    func sourceRules() {
        #expect(fields(makeSpecies(sources: []), severity: .advisory).contains(.sources))
        #expect(makeSpecies(sources: []).isPublishable)
        #expect(fields(makeSpecies(sources: ["A Book", " "]), severity: .blocking).contains(.sources))
    }

    @Test("A recipe without a title is blocking")
    func recipeNeedsTitle() {
        let species = makeSpecies(recipes: [Recipe(title: "", method: "Boil.")])
        #expect(labels(species, severity: .blocking).contains("recipes[0]"))
    }

    @Test("A recipe without a source link is blocking")
    func recipeNeedsSourceLink() {
        let unlinked = makeSpecies(recipes: [Recipe(title: "Soup", method: "Boil.")])
        let linked = makeSpecies(recipes: [Recipe(title: "Soup", method: "Boil.", sourceURL: URL(string: "https://example.org/soup"))])
        #expect(labels(unlinked, severity: .blocking).contains("recipes[0]"))
        #expect(linked.isPublishable)
    }

    @Test("Identifiers must be slug-shaped")
    func identifierShape() {
        #expect(fields(makeSpecies(id: "Wild Fennel"), severity: .blocking).contains(.id))
        #expect(fields(makeSpecies(id: ""), severity: .blocking).contains(.id))
        #expect(makeSpecies(id: "wild-fennel-2").isPublishable)
    }

    @Test("Identifiers derive predictably from a common name")
    func identifierDerivation() {
        // Macrons fold to their base vowel rather than being dropped.
        #expect(ForageSpecies.makeIdentifier(from: "Pūhā / Sow thistle") == "puha-sow-thistle")
        #expect(ForageSpecies.makeIdentifier(from: "Kōwhitiwhiti") == "kowhitiwhiti")
        #expect(ForageSpecies.makeIdentifier(from: "  Wild Fennel  ") == "wild-fennel")
        #expect(ForageSpecies.makeIdentifier(from: "Saffron Milk Cap") == "saffron-milk-cap")
        #expect(ForageSpecies.makeIdentifier(from: "!!!") == "")
    }

    // MARK: - Before you eat checklist

    private let hemlock = Lookalike(name: "Hemlock", risk: .deadly, howToTell: "Purple-blotched stem.", entry: "hemlock")
    private let fennel = Lookalike(name: "Fennel", risk: .edible, howToTell: "Smells of aniseed.", entry: "fennel")

    private func check(_ kind: FieldCheckKind, lookalike: String = "", sources: [String] = ["A Book, p. 1"]) -> FieldCheck {
        let text = SourcedText("Check this.", sources: sources)
        switch kind {
        case .identify: return .identify(text)
        case .lookalike: return .ruleOut(lookalike: lookalike, text)
        case .safety: return .safety(text)
        }
    }

    @Test("A checklist that identifies the plant and rules out its deadly lookalike passes")
    func completeChecklistPasses() {
        let species = makeSpecies(
            caution: .careRequired,
            lookalikes: [hemlock],
            checks: [check(.identify), check(.lookalike, lookalike: "hemlock"), check(.safety)]
        )
        #expect(species.isPublishable)
        #expect(!fields(species, severity: .advisory).contains(.checks))
    }

    @Test("A check without text or credit is blocking")
    func checkNeedsTextAndCredit() {
        let species = makeSpecies(checks: [
            check(.identify),
            .identify(SourcedText(" ", sources: ["A Book"])),
            check(.safety, sources: [])
        ])
        let blocking = labels(species, severity: .blocking)
        #expect(blocking.isSuperset(of: ["checks[1]", "checks[2]"]))
        #expect(!blocking.contains("checks[0]"))
    }

    @Test("A lookalike check must name one of the entry's own lookalike cards")
    func lookalikeCheckNamesACard() {
        let species = makeSpecies(
            lookalikes: [fennel],
            checks: [check(.identify), check(.lookalike), check(.lookalike, lookalike: "hemlock"), check(.lookalike, lookalike: "fennel")]
        )
        let blocking = labels(species, severity: .blocking)
        #expect(blocking.isSuperset(of: ["checks[1]", "checks[2]"]))
        #expect(!blocking.contains("checks[3]"))
    }

    @Test("Every deadly lookalike needs a check that rules it out")
    func deadlyLookalikeNeedsACheck() {
        let species = makeSpecies(caution: .careRequired, lookalikes: [hemlock, fennel], checks: [check(.identify)])
        let messages = species.blockingIssues.filter { $0.field == .checks }.map(\.message)
        #expect(messages.contains { $0.contains("Hemlock") })
        #expect(!messages.contains { $0.contains("Fennel") })
    }

    @Test("A checklist needs an identification check")
    func checklistNeedsIdentification() {
        let species = makeSpecies(checks: [check(.safety)])
        #expect(labels(species, severity: .blocking).contains("checks"))
    }

    @Test("An entry that is not eaten has no checklist")
    func notFoodHasNoChecklist() {
        let species = makeSpecies(
            caution: .doNotEat, edibleParts: "None.", checks: [check(.identify)], warnings: ["Poisonous."]
        )
        #expect(labels(species, severity: .blocking).contains("checks"))
    }

    @Test("An edible with a deadly lookalike and no checklist is owed one")
    func deadlyLookalikeWithoutChecklistIsAdvisory() {
        let owed = makeSpecies(caution: .careRequired, lookalikes: [hemlock])
        #expect(fields(owed, severity: .advisory).contains(.checks))
        #expect(!fields(owed, severity: .blocking).contains(.checks))
        #expect(!fields(makeSpecies(), severity: .advisory).contains(.checks))
    }

    @Test("A check is stored flat, with a lookalike only on a rule-out, and a rule-out without one does not decode")
    func checkCoding() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let ruleOut = FieldCheck.ruleOut(lookalike: "hemlock", SourcedText("Hairy stem.", sources: ["Flora"]))
        let json = try #require(String(data: try encoder.encode(ruleOut), encoding: .utf8))
        #expect(json == #"{"kind":"lookalike","lookalike":"hemlock","text":{"sources":["Flora"],"text":"Hairy stem."}}"#)
        #expect(try JSONDecoder().decode(FieldCheck.self, from: Data(json.utf8)) == ruleOut)

        let identify = try #require(String(data: try encoder.encode(FieldCheck.identify("Feathery.")), encoding: .utf8))
        #expect(!identify.contains("lookalike"))

        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(FieldCheck.self, from: Data(#"{"kind":"lookalike","text":{"text":"x"}}"#.utf8))
        }
    }
}
