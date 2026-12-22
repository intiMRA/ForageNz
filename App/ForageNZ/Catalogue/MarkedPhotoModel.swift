import Foundation

/// A catalogue photo with the parts to point out on it: all of them on the main strip, only the
/// section's own beside a text.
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

    var regions: [UnitRect] { marks.compactMap(\.region) }

    /// The photo's attribution. CC BY asks for changes to be stated, and a circle on it is one.
    func credit(isCircled: Bool) -> String {
        regions.isEmpty || !isCircled ? photo.credit : String(localized: "\(photo.credit), part marked by ForageNZ")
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
    /// Every photo, with every confirmed mark on it.
    var photos: [MarkedPhotoModel] {
        species.photos.map { MarkedPhotoModel(photo: $0, marks: $0.marks.filter(\.reviewed)) }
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
        photos.compactMap { marked in
            let marks = marked.marks.filter { $0.scope == scope }
            return marks.isEmpty ? nil : MarkedPhotoModel(photo: marked.photo, marks: marks)
        }
    }
}
