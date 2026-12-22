import Foundation

/// What is wrong with a mark, and what is worth a second look.
public nonisolated struct PhotoMarkCheck: Sendable, Hashable {
    /// Rules the mark breaks. A confirmed mark with one blocks the export.
    public let problems: [String]
    /// Reasons for care that a person may overrule.
    public let doubts: [String]
}

public extension ForageSpecies {
    /// A mark only shows what the page already says: the part is in the text it belongs to, food
    /// marks are only on food, and the licence allows drawing on the photo.
    func markCheck(_ mark: PhotoMark, on photo: SpeciesPhoto) -> PhotoMarkCheck {
        var problems: [String] = []
        var doubts: [String] = []

        if mark.scope == .food && !caution.isHarvestable {
            problems.append("A food mark can't go on an entry that is not food.")
        } else if let text = partTexts.first(where: { $0.scope == mark.scope }) {
            let named = PartText(text.text)
            if !named.names(mark.part) {
                problems.append("The part “\(mark.part)” is not in the \(mark.scope.textName) text — use its own words.")
            } else if !named.names(plainly: mark.part) {
                doubts.append("“\(mark.part)” is only in a sentence that also says what not to use — read it again.")
            }
            if let omitted = named.omittedQualifier(for: mark.part) {
                doubts.append("The text asks more of this part: “\(omitted)”. Say so in the label if it matters.")
            }
        } else {
            problems.append("“\(mark.part)” needs one \(mark.scope.textName) text on this entry to come from.")
        }

        if let region = mark.region {
            if !region.isInsideImage {
                problems.append("The ellipse for “\(mark.part)” is empty or leaves the photo — draw it again.")
            } else if region.area > UnitRect.largestMarkedArea {
                problems.append("The ellipse for “\(mark.part)” covers the whole photo — clear it, and the photo shows the part as a whole.")
            }
        }
        if !photo.licenceAllowsMarks {
            problems.append("This photo's licence doesn't clearly allow marking — only CC0, CC BY, CC BY-NC and public domain photos can be marked.")
        }
        return PhotoMarkCheck(problems: problems, doubts: doubts)
    }

    /// The entry with every unconfirmed mark dropped, as an app ships it.
    var withReviewedMarksOnly: ForageSpecies {
        guard photos.contains(where: { $0.marks.contains { !$0.reviewed } }) else { return self }
        return with(photos: photos.map { $0.with(marks: $0.marks.filter(\.reviewed)) })
    }
}

public extension PhotoMark.Scope {
    /// The text a part in this scope comes from, as the editor names it.
    var textName: String {
        switch self {
        case .food: "Edible parts"
        case .use(let kind): String(localized: kind.displayName)
        }
    }
}

public extension SpeciesPhoto {
    /// Whether the credit names a licence that allows a changed rendering without conditions on
    /// it. Share-alike and no-derivatives photos do not, nor does a licence nobody recognises.
    var licenceAllowsMarks: Bool {
        credit.contains(#/\bCC0\b|\bCC[ -]BY(?:-NC)?\b(?!-)|no rights reserved|public domain/#.ignoresCase())
    }
}

extension UnitRect {
    /// Above this share of the photo an ellipse points at nothing.
    static let largestMarkedArea = 0.9

    /// Past 1 by less than a pixel, because 0.345 + 0.655 need not add up to exactly 1.
    private static let farEdge = 1 + 1e-9

    var area: Double { width * height }

    var isInsideImage: Bool {
        width > 0 && height > 0 && x >= 0 && y >= 0 && x + width <= Self.farEdge && y + height <= Self.farEdge
    }
}
