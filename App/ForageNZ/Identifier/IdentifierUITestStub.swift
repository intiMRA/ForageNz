import Foundation

/// Passed by the UI tests so the photo suggestion screens run without the 478 MB models: the
/// models read as installed, every photo gets the same recorded-style scores, and the photo
/// screen starts with one placeholder photo (a UI test cannot drive the system photo picker).
nonisolated enum IdentifierUITestStub {
    static let launchArgument = "-PhotoIdentifierStub"

    /// Always `false` in a release build, which carries none of the stubs.
    static var isActive: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(launchArgument)
        #else
        false
        #endif
    }

    static var initialPhotos: [ChosenPhoto] {
        isActive ? [ChosenPhoto(id: UUID(), data: Data())] : []
    }

    #if DEBUG
    /// Wild carrot and cow parsley shared by both models, with hemlock low in BioCLIP 2's top 5:
    /// two matches the guide records as lookalikes, and a do-not-eat danger below the cut.
    static let scores = PhotoScores(
        bioclip: [
            ScoredName(name: "daucus carota", score: 0.62, kingdom: .plantae, taxa: []),
            ScoredName(name: "anthriscus sylvestris", score: 0.25, kingdom: .plantae, taxa: []),
            ScoredName(name: "conium maculatum", score: 0.04, kingdom: .plantae, taxa: [])
        ],
        waikato: [
            ScoredName(name: "daucus carota", score: 0.55, kingdom: .plantae, taxa: []),
            ScoredName(name: "anthriscus sylvestris", score: 0.3, kingdom: .plantae, taxa: [])
        ]
    )
    #endif
}

#if DEBUG
nonisolated struct StubIdentifierModelStore: IdentifierModelStore {
    /// The stub's install is the bundled fixture; there is nothing to forget.
    func discardInstall() async {}

    func installedModels() async -> InstalledIdentifierModels? {
        guard let release = try? IdentifierModelRelease.bundled() else { return nil }
        return InstalledIdentifierModels(folder: FileManager.default.temporaryDirectory, release: release)
    }

    func releaseBytes() async throws(IdentifierModelError) -> Int64 {
        try IdentifierModelRelease.bundled().totalBytes
    }

    func install(
        progress: @escaping @Sendable (IdentifierDownloadProgress) -> Void
    ) async throws(IdentifierModelError) -> InstalledIdentifierModels {
        guard let installed = await installedModels() else { throw .releaseListMissing }
        return installed
    }
}

nonisolated struct StubPhotoIdentifierLoader: PhotoIdentifierLoader {
    func load(_ models: InstalledIdentifierModels) async throws(IdentifierInferenceError) -> any PhotoIdentifier {
        StubPhotoIdentifier()
    }
}

private nonisolated struct StubPhotoIdentifier: PhotoIdentifier {
    func scores(for photo: Data) async throws(IdentifierInferenceError) -> PhotoScores {
        IdentifierUITestStub.scores
    }
}
#endif
