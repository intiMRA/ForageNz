import Foundation

/// A catalogue photo with the parts to point out on it: none on the main strip, which is for
/// identifying the species, and the section's own beside a text.
nonisolated struct MarkedPhotoModel: Equatable, Identifiable {
    let photo: SpeciesPhoto
    let marks: [PhotoMark]

    var id: SpeciesPhoto.ID { photo.id }

    /// The parts shown, once each. A use says which use it is, so a dye plant's leaves never read
    /// as food.
    var labels: [String] {
        var seen: Set<String> = []
        return marks.map(Self.label).filter { seen.insert($0).inserted }
    }

    var accessibilityLabel: String {
        guard !labels.isEmpty else { return photo.caption }
        return String(localized: "\(photo.caption). Part shown: \(labels.joined(separator: .commaSeparator))")
    }

    private static func label(for mark: PhotoMark) -> String {
        switch mark.scope {
        case .food:
            mark.part
        case .use(let kind):
            String(localized: kind.displayName) + .colonSeparator + mark.part.prefix(1).lowercased() + mark.part.dropFirst()
        }
    }
}

extension InfoPageModel {
    /// Every photo, with no parts pointed out. On an entry that is food, the photos of the part you
    /// eat come first; each group keeps the catalogue's order.
    var identificationPhotos: [MarkedPhotoModel] {
        let edible = Set(ediblePartPhotos.map(\.id))
        let ordered = species.photos.filter { edible.contains($0.id) } + species.photos.filter { !edible.contains($0.id) }
        return ordered.map { MarkedPhotoModel(photo: $0, marks: []) }
    }

    /// The photos that show an edible part. None on an entry that is not food, whatever its
    /// photos carry.
    var ediblePartPhotos: [MarkedPhotoModel] {
        species.caution.isHarvestable ? photos(showing: .food) : []
    }

    /// The photos that show the part gathered for `use`.
    func partPhotos(for use: SpeciesUse) -> [MarkedPhotoModel] {
        photos(showing: .use(use.kind))
    }

    private func photos(showing scope: PhotoMark.Scope) -> [MarkedPhotoModel] {
        species.photos.compactMap { photo in
            let marks = photo.marks.filter { $0.reviewed && $0.scope == scope }
            return marks.isEmpty ? nil : MarkedPhotoModel(photo: photo, marks: marks)
        }
    }
}
