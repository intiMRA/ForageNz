#if DEBUG
import Foundation

/// Passed by the UI tests so the part photos can be driven before the catalogue has any
/// confirmed: dandelion's own photos, with a whole-photo tag, an ellipse and a dye part.
nonisolated enum PartPhotoUITestStub {
    static let launchArgument = "-PartPhotoStub"

    static var isActive: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    static let speciesID = SpeciesID.dandelion.rawValue

    static let marks: [String: [PhotoMark]] = [
        "dandelion-4.heic": [PhotoMark(scope: .food, part: "Leaves", reviewed: true)],
        "dandelion-2.heic": [
            PhotoMark(
                scope: .food,
                part: "Flowers",
                region: UnitRect(x: 0.375, y: 0.03, width: 0.135, height: 0.18),
                reviewed: true
            )
        ],
        "dandelion-5.heic": [PhotoMark(scope: .use(.dye), part: "Flowers — picked fresh", reviewed: true)],
    ]
}

/// The bundled catalogue with the stub's marks on dandelion.
actor PartPhotoStubRepository: SpeciesRepository {
    private let bundled = BundledSpeciesRepository()

    func loadSpecies() async throws(SpeciesRepositoryError) -> [ForageSpecies] {
        try await bundled.loadSpecies().map { entry in
            guard entry.id == PartPhotoUITestStub.speciesID else { return entry }
            return entry.with(photos: entry.photos.map { $0.with(marks: PartPhotoUITestStub.marks[$0.fileName] ?? []) })
        }
    }
}
#endif
