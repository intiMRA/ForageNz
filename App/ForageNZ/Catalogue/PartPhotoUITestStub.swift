#if DEBUG
import Foundation

/// Passed by the UI tests so the part photos can be driven against marks that do not
/// change with the catalogue: dandelion's own photos, tagged for food and for dye.
nonisolated enum PartPhotoUITestStub {
    static let launchArgument = "-PartPhotoStub"

    static var isActive: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    static let speciesID = SpeciesID.dandelion.rawValue

    static let marks: [String: [PhotoMark]] = [
        "dandelion-4.heic": [PhotoMark(scope: .food, part: "Leaves", reviewed: true)],
        "dandelion-2.heic": [PhotoMark(scope: .food, part: "Flowers", reviewed: true)],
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
