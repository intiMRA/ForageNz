import Foundation

/// One part a text names, ready to label a photo with.
public nonisolated struct PartPhrase: Sendable, Hashable {
    /// The part itself, "young shoots".
    public let part: String
    /// What the text asks of it, "dried or cooked first".
    public let qualifier: String?

    /// The words a `PhotoMark` carries for this part.
    public var label: String {
        let name = part.prefix(1).uppercased() + part.dropFirst()
        return [name, qualifier].compactMap(\.self).joined(separator: PhotoMark.qualifierSeparator)
    }
}

/// An "Edible parts" text, or a use's parts text, read for the parts it names.
///
/// Reading is by word lists, not understanding, so it can miss a part and offer a poor one. That
/// is enough for a proposal a person confirms, and nothing here is shown to a reader unconfirmed.
public nonisolated struct PartText: Sendable {
    private let sentences: [Sentence]

    public init(_ text: String) {
        sentences = text
            .replacing(Self.sentenceBreak, with: String.newline)
            .split(separator: Character.newline)
            .map { Sentence(String($0)) }
    }

    /// Whether the text names `part` in its own words: a part of the plant, with a qualifier only
    /// if the text gives that part that qualifier. "Leaves, raw; the root, cooked" has a cooked
    /// root and no raw one. Case, macrons, punctuation and plurals are ignored.
    public func names(_ part: String) -> Bool {
        sentences.contains { $0.names(part) }
    }

    /// Whether some sentence names `part` without also saying what not to use. "The leaves and
    /// green fruit are not food" names the leaves, and is no reason to point at them.
    public func names(plainly part: String) -> Bool {
        sentences.contains { !$0.isCautionary && $0.names(part) }
    }

    /// What the text asks of `part` that the label leaves out, such as "cooked"; `nil` when the
    /// label says it all, or some sentence names the part without asking anything of it.
    public func omittedQualifier(for part: String) -> String? {
        let label = PartLabel(part)
        let asked = sentences.flatMap(\.phrases).filter { $0.matches(label.part) }.map(\.qualifier)
        guard !asked.isEmpty, !asked.contains(where: { PartWords.words(in: $0 ?? "") == label.qualifier }) else { return nil }
        return asked.compactMap(\.self).first
    }

    /// The parts to offer as labels, in reading order and once each. Sentences that say what not
    /// to use are skipped whole.
    public var phrases: [PartPhrase] {
        var seen: Set<PartPhrase> = []
        return sentences.filter { !$0.isCautionary }.flatMap(\.phrases).filter { seen.insert($0).inserted }
    }

    private static var sentenceBreak: Regex<Substring> { #/\.\s+|\n+/# }
}

/// A mark's label taken apart: the words of the part, and of the qualifier after the separator.
private nonisolated struct PartLabel {
    let part: [String]
    let qualifier: [String]
    /// Whether it names a part of the plant, with something after the separator if it has one.
    let isWellFormed: Bool

    init(_ label: String) {
        // Only the first separator is the label's own: a qualifier can hold a dash from the text.
        let separator = label.firstRange(of: PhotoMark.qualifierSeparator)
        part = PartWords.words(in: String(label[..<(separator?.lowerBound ?? label.endIndex)]))
        qualifier = separator.map { PartWords.words(in: String(label[$0.upperBound...])) } ?? []
        isWellFormed = PartNoun.first(in: part.joined(separator: .space)[...]) != nil
            && (separator == nil || !qualifier.isEmpty)
    }
}

private extension PartPhrase {
    nonisolated func matches(_ words: [String]) -> Bool {
        PartWords.words(in: part).contains(words)
    }
}

/// The words of a text as marks compare them: lower case, no macrons, no punctuation, singular.
nonisolated enum PartWords {
    static func words(in text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
            .replacing(#/['’]/#, with: "")
            .split { !$0.isLetter && !$0.isNumber }
            .map { singular(String($0)) }
    }

    static func singular(_ word: String) -> String {
        if let known = irregular[word] { return known }
        guard word.count > 3 else { return word }
        if word.hasSuffix("ies") { return word.dropLast(3) + "y" }
        if sibilantPlurals.contains(where: word.hasSuffix) { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), !word.hasSuffix("us") { return String(word.dropLast()) }
        return word
    }

    private static let irregular = ["leaves": "leaf"]
    private static let sibilantPlurals = ["ches", "shes", "xes", "sses", "atoes"]
}

private nonisolated struct Sentence: Sendable {
    private let words: [String]
    /// The sentence without its brackets, whose asides split a part from its qualifier.
    private let text: String
    private let wordsOutsideBrackets: [String]

    init(_ sentence: String) {
        words = PartWords.words(in: sentence)
        text = sentence.replacing(#/\s*\([^()]*\)/#, with: "")
        wordsOutsideBrackets = PartWords.words(in: text)
    }

    /// Whether it says what not to use, or doubts what it reports.
    var isCautionary: Bool {
        !Self.cautionaryWords.isDisjoint(with: words)
    }

    func names(_ part: String) -> Bool {
        let label = PartLabel(part)
        guard label.isWellFormed else { return false }
        guard label.qualifier.isEmpty else {
            return phrases.contains { phrase in
                phrase.matches(label.part) && PartWords.words(in: phrase.qualifier ?? "").contains(label.qualifier)
            }
        }
        return words.contains(label.part) || wordsOutsideBrackets.contains(label.part)
    }

    var phrases: [PartPhrase] {
        text.split(separator: Character.semicolon).flatMap(Self.phrases(in:))
    }

    /// Each part with the qualifier that follows it. A part with none takes the next one's: in
    /// "leaves and stems, cooked" both are cooked.
    private static func phrases(in clause: Substring) -> [PartPhrase] {
        let found = clause.split(separator: segmentBreak).compactMap(FoundPart.init)
        var phrases: [PartPhrase] = []
        var next: String?
        for (index, part) in found.enumerated().reversed() {
            let end = index + 1 < found.count ? found[index + 1].start : clause.endIndex
            next = qualifier(in: clause[part.end..<end]) ?? next
            phrases.append(PartPhrase(part: String(clause[part.start..<part.end]), qualifier: next))
        }
        return phrases.reversed()
    }

    private static func qualifier(in tail: Substring) -> String? {
        let opened = tail.trimmingPrefix(#/[\s,;:–—-]*(?:(?:which |that )?(?:is|are|was|were|can be|may be|eaten|used)\s+)*/#.ignoresCase())
        // What follows a colon describes the food, "raw or cooked: oily, about 1 cm long".
        guard let clause = opened.split(separator: Character.colon).first(where: {
            !qualifierWords.isDisjoint(with: PartWords.words(in: String($0)))
        }) else { return nil }
        let trimmed = clause
            .trimmingPrefix(#/\s+/#)
            .replacing(#/(?:[\s,;:.]+(?:and|or|also|the|its|their|then|with|as well as)?)+$/#, with: "")
        return trimmed.isEmpty ? nil : String(trimmed)
    }

    private static var segmentBreak: Regex<Substring> { #/[,:–—]|\b(?:and|or)\b/# }

    private static let cautionaryWords: Set<String> = [
        "not", "never", "no", "none", "poisonous", "poison", "toxic", "toxin", "avoid", "discard", "discarded", "throw",
        "remove", "except", "inedible", "unripe", "harmful", "thinly", "doubtful", "uncertain", "unknown",
        "cannot", "cant", "dont", "doesnt", "isnt", "arent",
    ]

    private static let qualifierWords: Set<String> = [
        "raw", "cooked", "cooking", "boiled", "boiling", "dried", "drying", "roasted", "steamed", "blanched", "baked",
        "fried", "peeled", "soaked", "leached", "cured", "pickled", "fermented", "steeped", "infused", "ground",
        "ripe", "young", "tender", "fresh", "before", "after", "once", "only", "without", "while", "when", "until",
    ]
}

/// The part one segment of a sentence opens with.
private nonisolated struct FoundPart {
    let start: String.Index
    let end: String.Index

    init?(_ segment: Substring) {
        let trimmed = segment.trimmingPrefix(#/\s*(?:(?:the|a|an|its|their|also|both|then|sometimes|and|or)\s+)*/#.ignoresCase())
        guard let first = trimmed.firstMatch(of: #/[^\s]+/#),
              !Self.connectives.contains(first.output.lowercased()),
              trimmed.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters)).lowercased() != Self.fleshOnly,
              let noun = PartNoun.first(in: trimmed) else { return nil }
        let head = trimmed[..<noun.range.upperBound]
        // "Especially the crimson flower" is the crimson flower.
        let name = head.matches(of: #/\b(?:the|its|their)\s+/#).last.map { head[$0.range.upperBound...] } ?? head
        // "Picked before the plant flowers" is a time, not a flower.
        guard Self.connectives.isDisjoint(with: PartWords.words(in: String(head))) else { return nil }
        // A plant is a part only when the text says which: the whole of it, or a young one.
        if noun.name == PartNoun.plant, Self.plantKinds.isDisjoint(with: PartWords.words(in: String(name))) { return nil }
        start = name.startIndex
        end = noun.range.upperBound
    }

    /// Asks for part of the fruit just named, rather than naming another.
    private static let fleshOnly = "flesh only"

    private static let plantKinds: Set<String> = ["whole", "young", "flowering"]

    /// Words that open a condition on the part before them, not a new part: "after the seed has
    /// been taken out".
    private static let connectives: Set<String> = [
        "after", "once", "before", "when", "without", "with", "in", "for", "as", "to", "until", "from", "if",
        "while", "which", "whose", "that", "by", "but", "on", "including", "used", "using", "where",
    ]
}

/// A part's noun as written in a text or a caption: "leaf", or a compound such as "flower head".
nonisolated struct PartNoun {
    /// Its words in the singular, "flower head".
    let name: String
    let range: Range<String.Index>

    static func first(in text: Substring) -> PartNoun? {
        var words: [String] = []
        var range: Range<String.Index>?
        for match in text.matches(of: #/[\p{L}’'-]+/#) {
            let word = PartWords.words(in: String(match.output)).last ?? ""
            if nouns.contains(word) {
                words.append(word)
                range = (range?.lowerBound ?? match.range.lowerBound)..<match.range.upperBound
            } else if range != nil {
                break
            }
        }
        return range.map { PartNoun(name: words.joined(separator: .space), range: $0) }
    }

    static let plant = "plant"

    /// Everything the catalogue's parts texts and captions call a part. "Plant" is here for
    /// "young plants" and "whole plant".
    private static let nouns: Set<String> = [
        "acorn", "apple", "aril", "bark", "base", "berry", "blade", "body", "bracket", "branch", "branchlet",
        "bud", "bulb", "bulbil", "burr", "calyx", "cane", "cap", "capsule", "catkin", "cherry", "cladode",
        "clove", "cob", "cone", "corm", "crown", "crozier", "culm", "drupe", "feijoa", "fibre", "fiddlehead",
        "fig", "flesh", "floret", "flower", "flowerhead", "frond", "fruit", "fruitbody", "grain", "gum", "haw",
        "head", "heart", "hip", "husk", "juice", "kernel", "leaf", "leaflet", "mushroom", "nectar", "needle",
        "nut", "olive", "pad", "peel", "petal", "pip", "pith", plant, "plum", "pod", "pollen", "pulp",
        "receptacle", "resin", "rhizome", "rind", "root", "rootstock", "rosette", "runner", "sap", "scale",
        "scape", "seed", "seedhead", "seedling", "shoot", "skin", "spike", "spore", "sprout", "stalk", "stamen",
        "stem", "stipe", "stolon", "string", "strobilus", "tendril", "thallus", "tip", "top", "trunk", "tuber",
        "twig", "wood",
    ]
}
