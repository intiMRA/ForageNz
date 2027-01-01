import Foundation

/// The parts of an entry a validation issue can point at.
///
/// An enum rather than a string so the editor's tab-ownership switch is exhaustive: adding a
/// field the editor forgets to place is a compile error, not an issue that silently belongs
/// to no tab.
public enum ValidationField: String, Sendable, Hashable, CaseIterable {
    case id
    case commonName
    case scientificName
    case summary
    case habitat
    case habitats
    case identification
    case edibleParts
    case preparation
    case caution
    case months
    case lookalikes
    case checks
    case associations
    case warnings
    case harvestEthics
    case sources
    case sourcingNote
    case recipes
    case uses
    case photos
}

/// Something wrong with an entry.
///
/// `blocking` issues are the rules `CatalogueTests` enforces, so an entry carrying one will
/// fail the build. They live here rather than only in the tests so the editor can show them
/// while you type instead of at build time.
public nonisolated struct ValidationIssue: Sendable, Hashable, Identifiable {
    public enum Severity: String, Sendable, Hashable {
        case blocking
        case advisory
    }

    public let field: ValidationField
    /// Which element, for fields that are lists.
    public let index: Int?
    public let message: String
    public let severity: Severity

    public var id: String { "\(label)|\(message)" }

    /// `photos[2]`-style label for the editor and the CLI.
    public var label: String {
        if let index { return "\(field.rawValue)[\(index)]" }
        return field.rawValue
    }

    public init(field: ValidationField, index: Int? = nil, message: String, severity: Severity) {
        self.field = field
        self.index = index
        self.message = message
        self.severity = severity
    }
}

public extension ForageSpecies {
    /// Every rule an entry must satisfy, in the order the editor shows them.
    var validationIssues: [ValidationIssue] {
        var issues: [ValidationIssue] = []

        func blocking(_ field: ValidationField, at index: Int? = nil, _ message: String) {
            issues.append(ValidationIssue(field: field, index: index, message: message, severity: .blocking))
        }
        func advisory(_ field: ValidationField, at index: Int? = nil, _ message: String) {
            issues.append(ValidationIssue(field: field, index: index, message: message, severity: .advisory))
        }

        if id.trimmed.isEmpty {
            blocking(.id, "Needs an identifier.")
        } else if id.contains(where: { !($0.isLowercase && $0.isLetter) && !$0.isNumber && $0 != .hyphen }) {
            blocking(.id, "Use lowercase letters, digits and hyphens only.")
        } else if id.first?.isNumber == true {
            blocking(.id, "Start with a letter — the id becomes a Swift enum case.")
        }

        if commonName.trimmed.isEmpty { blocking(.commonName, "Needs a common name.") }
        if scientificName.trimmed.isEmpty { blocking(.scientificName, "Needs a scientific name.") }
        if summary.isBlank { blocking(.summary, "Needs a one-line summary — it's the list subtitle.") }
        if habitat.isBlank { blocking(.habitat, "Needs habitat notes.") }
        // Blocking (owner, 23/10/2026): the page's habitat section leads with these icons, so an
        // entry without them reads as having nowhere to grow, and never appears in a where-to-look filter.
        if habitats.isEmpty { blocking(.habitats, "Needs at least one habitat — where it grows.") }
        if identification.isBlank { blocking(.identification, "Needs identification notes.") }

        for (index, lookalike) in lookalikes.enumerated() {
            if lookalike.name.trimmed.isEmpty { blocking(.lookalikes, at: index, "Lookalike needs a name.") }
            if lookalike.entry == id {
                blocking(.lookalikes, at: index, "A species cannot be its own lookalike — pick the page this card should open.")
            }
            if lookalike.howToTell.trimmed.isEmpty {
                blocking(.lookalikes, at: index, "Needs a specific, field-checkable way to tell them apart.")
            }
        }

        for (index, association) in associations.enumerated() {
            if association.entry == id {
                blocking(.associations, at: index, "A species cannot be its own partner — pick the page this card should open.")
            }
            if association.note.trimmed.isEmpty {
                blocking(.associations, at: index, "Needs a short note saying what the partnership is.")
            }
        }

        if highestLookalikeRisk == .deadly && caution == .straightforward {
            blocking(.caution, "Has a deadly lookalike, so it can't be marked straightforward.")
        }

        for (index, message) in checkIssues {
            blocking(.checks, at: index, message)
        }
        if hasDeadlyLookalikeAsEdible && checks.isEmpty {
            advisory(.checks, "Has a deadly lookalike and no Before you eat checklist yet.")
        }

        switch caution {
        case .doNotEat:
            // Exact match on the sentinel, not a substring search for "none": "Leaves (none
            // for children)" must not pass as a claim of no edible parts.
            if !claimsNoEdibleParts {
                blocking(.edibleParts, "A do-not-eat entry must say exactly “\(Self.noEdibleParts)”.")
            }
            if warnings.isEmpty {
                blocking(.warnings, "A do-not-eat entry must say what the danger is.")
            }
        case .psychoactive:
            // Same two rules as `doNotEat`, for a different reason: nothing here is food, and
            // an entry that does not say what the law makes of it is worse than no entry.
            if !claimsNoEdibleParts {
                blocking(.edibleParts, "A psychoactive entry must say exactly “\(Self.noEdibleParts)”.")
            }
            if warnings.isEmpty {
                blocking(.warnings, "A psychoactive entry must state its legal status.")
            }
            // Blocking here where every other case keeps it advisory or skips it. The generic
            // rules let the *least* finished entry through first: with the legal statement
            // added, `liberty-cap` passed while carrying no months and no lookalike card,
            // purely because nothing demanded them. (Photos are demanded of every entry now,
            // below, so the rule this case used to carry for itself has gone.)
            if months.isEmpty {
                blocking(.months, "A psychoactive entry must say when it fruits — empty months reads as year-round.")
            }
        case .notFood:
            // Nothing on the page is food, so it must not read as food; and it is in the guide
            // only for a use, so one has to be written or planned.
            if !claimsNoEdibleParts {
                blocking(.edibleParts, "A not-food entry must say exactly “\(Self.noEdibleParts)”.")
            }
            if !recipes.isEmpty {
                blocking(.recipes, "A not-food entry can't carry food recipes — put them on its uses.")
            }
            if uses.isEmpty && plannedUses.isEmpty {
                blocking(.uses, "A not-food entry is here for a use — write or plan one.")
            }
        case .careRequired:
            if warnings.isEmpty && lookalikes.isEmpty {
                blocking(.warnings, "Needs care, so it must say why — a warning or a lookalike.")
            }
            if edibleParts.isBlank { advisory(.edibleParts, "No edible parts recorded.") }
            if preparation.isBlank { advisory(.preparation, "No preparation recorded.") }
        case .straightforward:
            if edibleParts.isBlank { advisory(.edibleParts, "No edible parts recorded.") }
            if preparation.isBlank { advisory(.preparation, "No preparation recorded.") }
        }

        // Blocking (owner, 24/10/2026): edibility text states the fact, and whoever made the
        // claim goes in the sources. "Jacobson says they are less bitter than dandelion" reads as
        // hearsay and makes the guide look unsourced; "They are less bitter than dandelion leaves",
        // with Jacobson cited, does not. The phrases are the ones that never occur in verbatim
        // licensed text, so the rule cannot fire on a quotation that may not be reworded.
        let attributed: [(ValidationField, Int?, String)] =
            [(.edibleParts, nil, edibleParts.text), (.preparation, nil, preparation.text)]
            + warnings.enumerated().map { (.warnings, $0.offset, $0.element) }
        for (field, index, text) in attributed {
            if let phrase = Self.attributionPhrase(in: text) {
                blocking(field, at: index, "Attributes the claim in the prose (“\(phrase)”) — state it, and put who said it in the sources.")
            }
        }

        if origin.isIndigenous && (harvestEthics?.isBlank ?? true) {
            blocking(.harvestEthics, "Native and endemic species need harvesting and tikanga guidance.")
        }

        // Blocking (owner, 24/10/2026): a recipe encourages harvesting, which works against the
        // "take only a little" on an at-risk page. Generic recipes go on a common relative.
        if !recipes.isEmpty && harvestEthicsNamesThreatStatus {
            blocking(.recipes, "An at-risk or threatened species can't carry recipes — put a generic one on a common relative.")
        }

        for (index, recipe) in recipes.enumerated() {
            for message in Self.recipeIssues(recipe) {
                blocking(.recipes, at: index, message)
            }
        }

        for (index, use) in uses.enumerated() {
            for message in useIssues(use) {
                blocking(.uses, at: index, message)
            }
        }

        for (index, photo) in photos.enumerated() {
            if photo.caption.trimmed.isEmpty {
                blocking(.photos, at: index, "Needs a caption saying which feature it shows.")
            }
            if photo.credit.trimmed.isEmpty {
                blocking(.photos, at: index, "Needs attribution — the licence requires it and the app shows it.")
            }
            for mark in photo.marks {
                let check = markCheck(mark, on: photo)
                for problem in check.problems {
                    // A proposal never ships, so a wrong one must not stop the rest shipping.
                    if mark.reviewed { blocking(.photos, at: index, problem) } else { advisory(.photos, at: index, problem) }
                }
                for doubt in check.doubts { advisory(.photos, at: index, doubt) }
            }
        }

        // Blocking, and deliberately not gated on `caution.isHarvestable`: that gate excluded
        // exactly `doNotEat` and `psychoactive`, which are the pages where mistaking the
        // species costs most. A page with no photograph cannot be identified from text alone
        // and there is no signal in the bush to look one up, so it is not finished — whatever
        // else is on it.
        //
        // One page could never satisfy this, and that was the useful part of enforcing it:
        // `red-pored-boletes` was a rule ("any bolete with red or orange pores") rather than a
        // species, so nothing could ever be photographed for it. It was split into the species
        // actually recorded here and its text folded into `porcini`.
        if photos.isEmpty {
            blocking(.photos, "Needs at least one photograph. It can't be identified from text alone, and there is no signal in the bush to look any up.")
        }

        // The *count* stays advisory, and stays gated: falling short of the recommended number
        // is a thin page, not an unusable one.
        let wantedPhotos = CataloguePhotos.recommendedCount(
            hasDeadlyLookalike: highestLookalikeRisk == .deadly
        )
        if caution.isHarvestable && !photos.isEmpty && photos.count < wantedPhotos {
            advisory(
                .photos,
                "Only \(photos.count) of \(wantedPhotos) photos."
                    + (highestLookalikeRisk == .deadly
                        ? " It has a deadly lookalike, so it needs more than usual."
                        : "")
            )
        }

        if sources.isEmpty {
            advisory(.sources, "Not yet checked against a field guide.")
        } else if sources.contains(where: { $0.trimmed.isEmpty }) {
            blocking(.sources, "Remove the blank source, or fill it in.")
        }

        // Advisory, never blocking: work still owed is not a defect in what the entry already
        // says, and a live page that is right but thin must not fail the build. Reported,
        // because nothing else in the data tells "finished" from "still owed a person's text".
        if let note = sourcingNote?.trimmed, !note.isEmpty {
            advisory(.sourcingNote, "Still owed: \(note)")
        }

        return issues
    }

    /// The blocking rules for one non-food use (`docs/plans/useful-plants.md`). Every one is
    /// blocking: a use is new text on a page, and nothing about it is allowed to ship unsourced.
    private func useIssues(_ use: SpeciesUse) -> [String] {
        var messages: [String] = []
        let name = String(localized: use.kind.displayName)

        if use.parts.isBlank { messages.append("\(name): say which part is gathered.") }
        if use.method.isBlank { messages.append("\(name): say how it is processed.") }
        // Owner, 26/11/2026, for taonga and every other use: sourced from trustworthy pages,
        // nothing made up. An empty `sources` on a food field means "written for this guide";
        // a use has no such case.
        if !use.parts.isBlank && use.parts.sources.isEmpty {
            messages.append("\(name): the part used needs its source.")
        }
        if !use.method.isBlank && use.method.sources.isEmpty {
            messages.append("\(name): the method needs its source.")
        }
        if use.warnings.contains(where: { $0.trimmed.isEmpty }) {
            messages.append("\(name): remove the blank warning, or fill it in.")
        }

        for text in [use.parts.text, use.method.text] + use.warnings {
            if let phrase = Self.attributionPhrase(in: text) {
                messages.append("\(name): attributes the claim in the prose (“\(phrase)”) — state it, and put who said it in the sources.")
            }
        }

        for recipe in use.recipes {
            messages += Self.recipeIssues(recipe).map { "\(name): \($0)" }
        }
        if !use.recipes.isEmpty && harvestEthicsNamesThreatStatus {
            messages.append("\(name): an at-risk or threatened species can't carry recipes.")
        }

        let processing = ([use.method.text] + use.recipes.flatMap { [$0.title, $0.method] })
            .joined(separator: .newline)
        if use.warnings.isEmpty, let chemical = Self.firstPhrase(of: Self.harshChemicalPhrases, in: processing) {
            messages.append("\(name): mentions \(chemical), so it needs a warning saying how to handle it.")
        }

        // No medical claims on any use (owner, 26/11/2026: "no medical claims"). Recipe pages sell
        // balms and teas on healing claims; the claim stays behind and the preparation comes.
        let written = ([use.parts.text, use.method.text] + use.warnings
            + use.recipes.flatMap { [$0.title, $0.method] }).joined(separator: .newline)
        let claimPhrases = use.kind == .cosmetics
            ? Self.medicinalClaimPhrases + Self.cosmeticsTreatmentPhrases
            : Self.medicinalClaimPhrases
        if let phrase = Self.firstPhrase(of: claimPhrases, in: written) {
            messages.append("\(name): makes a medical claim (“\(phrase)”) — leave the claim out and keep the preparation.")
        }

        if use.kind == .cosmetics {
            if (caution == .doNotEat || caution == .psychoactive) && use.warnings.isEmpty {
                messages.append("Cosmetics on a plant nobody may eat needs a warning saying what handling it does.")
            }
        }

        return messages
    }

    /// The rules every recipe meets, food or not.
    private static func recipeIssues(_ recipe: Recipe) -> [String] {
        var messages: [String] = []
        if recipe.title.trimmed.isEmpty { messages.append("Recipe needs a title.") }
        // Owner, 27/10/2026: every recipe links to the published recipe it was written from.
        if recipe.sourceURL == nil { messages.append("Recipe needs a link to the recipe it was written from.") }
        return messages
    }

    /// Chemicals in a dye bath or a soap that hurt the person using them. Alum and iron are left
    /// out: they are the everyday mordants, and "iron" is also every iron pot.
    private static let harshChemicalPhrases = [
        "lye", "sodium hydroxide", "caustic soda", "potassium hydroxide",
        "copper sulphate", "copper sulfate", "chrome", "chromium", "potassium dichromate",
        "tin crystals", "tin mordant", "stannous chloride",
    ]

    /// Words that make a use a medical one, whatever its kind.
    private static let medicinalClaimPhrases = [
        "heal", "heals", "healing", "cure", "cures", "remedy", "remedies",
        "medicinal", "medicine", "antiseptic", "antibacterial", "antifungal", "anti-inflammatory",
        "antimicrobial", "analgesic", "disinfect", "disinfects", "first aid", "first-aid",
        "eczema", "psoriasis", "wound", "wounds", "infection", "infections", "pain",
        "splinter", "splinters", "bruise", "bruises", "rash", "rashes", "rheumatic", "congestion",
    ]

    /// "Treat" is a dyer's and woodworker's word ("treat the wool with alum"), so it only reads
    /// as a medical claim on cosmetics.
    private static let cosmeticsTreatmentPhrases = ["treat", "treats", "treatment"]

    var blockingIssues: [ValidationIssue] {
        validationIssues.filter { $0.severity == .blocking }
    }

    /// `true` when nothing about this entry would fail the build.
    var isPublishable: Bool { blockingIssues.isEmpty }

    /// The one accepted way for a do-not-eat entry to say it has no edible parts.
    static let noEdibleParts = "None."

    var claimsNoEdibleParts: Bool {
        edibleParts.text.trimmed.caseInsensitiveCompare(Self.noEdibleParts) == .orderedSame
    }

    /// Phrases that put a claim in someone's mouth instead of stating it.
    static let attributionPhrases = [
        "says", "writes", "according to", "advises", "reckons", "finds",
        "restated)", "translated)",
        "one forager", "one grower", "one record", "the same forager", "the same grower", "the same source",
    ]

    /// The first attribution phrase in `text`, matched case-insensitively on word boundaries.
    static func attributionPhrase(in text: String) -> String? {
        firstPhrase(of: attributionPhrases, in: text)
    }

    /// Words that mark an At Risk or Threatened species. The catalogue has no status field: the
    /// NZTCS status lives in `harvestEthics`, whose sentence is chosen by it ("This species is at
    /// risk…"), so that is where the status is read from.
    static let threatStatusPhrases = ["at risk", "threatened", "endangered"]

    /// Opens the regional cautions appended to `harvestEthics` when a region ranks a species
    /// higher than its national status (owner, 28/10/2026). Everything from here on is regional.
    static let regionalCautionLead = "Some regions rank it as more at risk."

    /// `true` when `harvestEthics` names an At Risk or Threatened status. "Not Threatened" is a
    /// status too, and the one that allows harvesting, so it is taken out before matching. Only the
    /// national status counts (owner, 28/10/2026): the regional cautions are cut off first.
    var harvestEthicsNamesThreatStatus: Bool {
        guard let text = harvestEthics?.text else { return false }
        let national = text.components(separatedBy: Self.regionalCautionLead)[0]
        let withoutSafeStatus = national.lowercased().replacingOccurrences(of: "not threatened", with: "")
        return Self.firstPhrase(of: Self.threatStatusPhrases, in: withoutSafeStatus) != nil
    }

    /// The first of `phrases` in `text`, matched case-insensitively on word boundaries.
    private static func firstPhrase(of phrases: [String], in text: String) -> String? {
        let lowered = text.lowercased()
        return phrases.first { phrase in
            var searchRange = lowered.startIndex..<lowered.endIndex
            while let found = lowered.range(of: phrase, range: searchRange) {
                let before = found.lowerBound == lowered.startIndex ? nil : lowered[lowered.index(before: found.lowerBound)]
                let after = found.upperBound == lowered.endIndex ? nil : lowered[found.upperBound]
                if !(before?.isLetter ?? false) && !(after?.isLetter ?? false) { return true }
                searchRange = found.upperBound..<lowered.endIndex
            }
            return false
        }
    }

    /// A slug usable as an entry id, derived from a common name.
    ///
    /// Macrons are folded rather than dropped, so "Pūhā" becomes "puha" and not "p-h" —
    /// te reo names are common here and stripping the vowels mangles them.
    static func makeIdentifier(from name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US"))
        let mapped = folded.lowercased().map { character -> Character in
            if character.isLetter && character.isASCII { return character }
            if character.isNumber { return character }
            return .hyphen
        }
        return String(mapped)
            .split(separator: .hyphen, omittingEmptySubsequences: true)
            .joined(separator: .hyphen)
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension ForageSpecies {
    /// The checklist's blocking problems, each with the index of the check it is about, or
    /// `nil` for a problem with the list as a whole.
    private var checkIssues: [(Int?, String)] {
        guard !checks.isEmpty else { return [] }
        var issues: [(Int?, String)] = []
        let lookalikeIDs = Set(lookalikes.map(\.entry))

        for (index, check) in checks.enumerated() {
            if check.text.isBlank {
                issues.append((index, "Needs the thing to check."))
            } else if check.text.sources.isEmpty {
                issues.append((index, "Restates a sourced sentence, so it needs that sentence's credit."))
            }
            if case .ruleOut(let entry, _) = check, !lookalikeIDs.contains(entry) {
                issues.append((index, "Rules out '\(entry)', which is not one of this entry's lookalike cards."))
            }
        }

        if !caution.isHarvestable {
            issues.append((nil, "A checklist is for something eaten, and this entry is not food."))
        }
        if !checks.contains(where: { $0.kind == .identify }) {
            issues.append((nil, "Needs at least one check that identifies the species itself."))
        }
        let ruledOut = Set(checks.compactMap { check -> String? in
            guard case .ruleOut(let entry, _) = check else { return nil }
            return entry
        })
        for lookalike in lookalikes where lookalike.risk == .deadly && !ruledOut.contains(lookalike.entry) {
            issues.append((nil, "Needs a check that rules out \(lookalike.name), a deadly lookalike."))
        }
        return issues
    }
}
