import Foundation

/// Finds photos whose caption already names a part the page names, so a person has proposals to
/// confirm instead of 2,900 photos to open. Reads captions only; no photo is looked at.
public nonisolated enum PartPhotoSurvey {
    /// A part no confirmed photo shows.
    public struct Gap: Codable, Sendable, Hashable {
        public let entry: String
        public let scope: PhotoMark.Scope
        public let part: String
    }

    /// `species` with a whole-photo proposal on each photo whose caption names a part. A photo
    /// that carries any mark is left alone, so a second run cannot undo a review in progress.
    public static func proposing(on species: ForageSpecies) -> ForageSpecies {
        let texts = species.partTexts
        guard !texts.isEmpty else { return species }
        let photos = species.photos.map { photo -> SpeciesPhoto in
            guard photo.marks.isEmpty, photo.licenceAllowsMarks else { return photo }
            let caption = Caption(photo.caption)
            let marks = texts.flatMap { text in
                PartText(text.text).phrases
                    .filter(caption.shows)
                    .map { PhotoMark(scope: text.scope, part: $0.label) }
            }
            return marks.isEmpty ? photo : photo.with(marks: marks)
        }
        return photos == species.photos ? species : species.with(photos: photos)
    }

    /// Every part the texts name that no confirmed mark covers, in catalogue order: what is left
    /// to photograph or tag. Drafts are skipped, since their text is not settled.
    public static func gaps(in species: [ForageSpecies]) -> [Gap] {
        species.filter { !$0.draft }.flatMap { entry in
            let shown = entry.photos.flatMap(\.marks).filter(\.reviewed)
            return entry.partTexts.flatMap { text in
                PartText(text.text).phrases
                    .filter { phrase in
                        !shown.contains { $0.scope == text.scope && PartText($0.part).names(phrase.part) }
                    }
                    .map { Gap(entry: entry.id, scope: text.scope, part: $0.label) }
            }
        }
    }
}

/// What a caption says its photo is of.
private nonisolated struct Caption {
    private let nouns: Set<String>
    private let words: Set<String>

    init(_ caption: String) {
        // What follows the first preposition is the setting: "Clump with flowers" is of a clump.
        let subject = caption.prefix(upTo: caption.firstMatch(of: Self.preposition)?.range.lowerBound ?? caption.endIndex)
        nouns = Set(subject.split(separator: #/,|\band\b|\bof\b/#).compactMap { PartNoun.first(in: $0)?.name })
        words = Set(PartWords.words(in: String(subject)))
    }

    /// Whether the caption names `phrase`'s part at the stage the text asks for.
    func shows(_ phrase: PartPhrase) -> Bool {
        guard let noun = PartNoun.first(in: phrase.part[...])?.name, nouns.contains(noun) else { return false }
        let wanted = Set(PartWords.words(in: phrase.label))
        let stages = wanted.intersection(Self.stages)
        return stages.isSubset(of: words) && words.intersection(Self.wrongStages(for: noun)).isSubset(of: wanted)
    }

    /// Stages that make a photo the wrong one unless the text asks for them.
    private static func wrongStages(for noun: String) -> Set<String> {
        growing.contains(noun) ? pastIt : pastIt.union(unready)
    }

    private static let growing: Set<String> = ["leaf", "shoot", "stem", "frond", PartNoun.plant, "rosette", "tip"]
    private static let pastIt: Set<String> = ["unripe", "immature", "old", "spent", "dead", "withered", "rotting"]
    private static let unready: Set<String> = ["young", "green", "developing"]
    private static let stages: Set<String> = [
        "young", "new", "tender", "emerging", "ripe", "mature", "unopened", "whole", "inner", "underground", "curled",
        "coiled", "furled", "unfurling", "old", "older", "fallen", "flowering", "immature", "rotting", "spent",
        "dead", "withered",
    ]
    private static var preposition: Regex<Substring> {
        #/\b(?:with|on|in|by|at|beside|above|below|among|beneath|under|near|over|from|around|along|against|after|before|between|without|for)\b/#
    }
}

extension ForageSpecies {
    /// A text a mark can take its part from.
    struct ScopedText: Sendable {
        let scope: PhotoMark.Scope
        let text: String
    }

    /// The texts this entry's photos may be marked against. No food text unless it is food, and
    /// no use that shares its kind with another, since a mark could not say which it means.
    var partTexts: [ScopedText] {
        let food = caution.isHarvestable && !edibleParts.isBlank
            ? [ScopedText(scope: .food, text: edibleParts.text)]
            : []
        return food + uses
            .filter { use in uses.count { $0.kind == use.kind } == 1 }
            .map { ScopedText(scope: .use($0.kind), text: $0.parts.text) }
    }
}
