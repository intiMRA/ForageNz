import Foundation

/// One unconfirmed mark waiting for a person.
public nonisolated struct PartProposal: Sendable, Hashable, Identifiable {
    public let speciesID: String
    public let photoFileName: String
    public let mark: PhotoMark

    public var id: Self { self }
}

/// The queue of unconfirmed marks, and the ways out of it.
public nonisolated enum PartReview {
    /// Every unconfirmed mark in `species`, in its order, for one app group or for all of them.
    public static func queue(in species: [ForageSpecies], group: ForageGroup? = nil) -> [PartProposal] {
        species.filter { group == nil || $0.group == group }.flatMap { entry in
            entry.photos.flatMap { photo in
                photo.marks.filter { !$0.reviewed }.map {
                    PartProposal(speciesID: entry.id, photoFileName: photo.fileName, mark: $0)
                }
            }
        }
    }
}

public extension ForageSpecies {
    /// The entry with `mark` on one of its photos replaced, or removed when `replacement` is
    /// `nil`. Unchanged if the photo no longer carries it.
    func replacing(_ mark: PhotoMark, with replacement: PhotoMark?, onPhoto fileName: String) -> ForageSpecies {
        with(photos: photos.map { photo in
            guard photo.fileName == fileName, let index = photo.marks.firstIndex(of: mark) else { return photo }
            var marks = photo.marks
            marks.remove(at: index)
            if let replacement { marks.insert(replacement, at: index) }
            return photo.with(marks: marks)
        })
    }
}

public extension PhotoMark {
    /// The same mark, confirmed by a person.
    var confirmed: PhotoMark {
        PhotoMark(scope: scope, part: part, region: region, reviewed: true)
    }

    /// The same mark naming another part. It needs confirming again.
    func with(part: String) -> PhotoMark {
        part == self.part ? self : PhotoMark(scope: scope, part: part, region: region)
    }

    /// The same mark around another area, or the whole photo. It needs confirming again.
    func with(region: UnitRect?) -> PhotoMark {
        region == self.region ? self : PhotoMark(scope: scope, part: part, region: region)
    }
}
