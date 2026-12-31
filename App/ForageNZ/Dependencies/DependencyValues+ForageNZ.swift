import Dependencies
import Foundation

// The app's injectable collaborators, each behind a protocol and registered here so a test can
// substitute one without an initialiser parameter threaded through every caller.
//
// Only `liveValue` is given, deliberately. swift-dependencies then reports a loud test issue
// the moment a test reaches a dependency it has not overridden, rather than quietly handing
// it the real bundle or the real GPS. That is the same stance as
// `UnconfiguredSpeciesModelFactory`: a missing wire should fail, not silently half-work.
//
// Nothing under `ForageNZ/Catalogue/Model/` imports Dependencies: that folder is the app's copy
// of the catalogue project's model, kept free of app packages so the two stay easy to compare.

extension DependencyValues {
    var speciesRepository: any SpeciesRepository {
        get { self[SpeciesRepositoryKey.self] }
        set { self[SpeciesRepositoryKey.self] = newValue }
    }

    var semanticSearchRepository: any SemanticSearchRepository {
        get { self[SemanticSearchRepositoryKey.self] }
        set { self[SemanticSearchRepositoryKey.self] = newValue }
    }

    var landStatusRepository: any LandStatusRepository {
        get { self[LandStatusRepositoryKey.self] }
        set { self[LandStatusRepositoryKey.self] = newValue }
    }

    var cameraAccess: any CameraAccessProvider {
        get { self[CameraAccessKey.self] }
        set { self[CameraAccessKey.self] = newValue }
    }

    var locationProvider: any LocationProvider {
        get { self[LocationProviderKey.self] }
        set { self[LocationProviderKey.self] = newValue }
    }

    var speciesListsRepository: any SpeciesListsRepository {
        get { self[SpeciesListsRepositoryKey.self] }
        set { self[SpeciesListsRepositoryKey.self] = newValue }
    }

    var findsRepository: any FindsRepository {
        get { self[FindsRepositoryKey.self] }
        set { self[FindsRepositoryKey.self] = newValue }
    }

    var listSymbolRepository: any ListSymbolRepository {
        get { self[ListSymbolRepositoryKey.self] }
        set { self[ListSymbolRepositoryKey.self] = newValue }
    }

    var identifierModelStore: any IdentifierModelStore {
        get { self[IdentifierModelStoreKey.self] }
        set { self[IdentifierModelStoreKey.self] = newValue }
    }

    var photoIdentifierLoader: any PhotoIdentifierLoader {
        get { self[PhotoIdentifierLoaderKey.self] }
        set { self[PhotoIdentifierLoaderKey.self] = newValue }
    }
}

private enum SpeciesRepositoryKey: DependencyKey {
    static let liveValue: any SpeciesRepository = {
        #if DEBUG
        if PartPhotoUITestStub.isActive { return PartPhotoStubRepository() }
        #endif
        return BundledSpeciesRepository()
    }()
}

private enum SemanticSearchRepositoryKey: DependencyKey {
    static let liveValue: any SemanticSearchRepository = BundledSemanticSearchRepository()
}

private enum LandStatusRepositoryKey: DependencyKey {
    static let liveValue: any LandStatusRepository = BundledLandStatusRepository()
}

private enum CameraAccessKey: DependencyKey {
    static let liveValue: any CameraAccessProvider = DeviceCameraAccessProvider()
}

private enum LocationProviderKey: DependencyKey {
    static let liveValue: any LocationProvider = DeviceLocationProvider()
}

private enum SpeciesListsRepositoryKey: DependencyKey {
    static let liveValue: any SpeciesListsRepository = UserDataSettings.liveRepository
}

private enum FindsRepositoryKey: DependencyKey {
    static let liveValue: any FindsRepository = UserDataSettings.liveRepository
}

private enum ListSymbolRepositoryKey: DependencyKey {
    static let liveValue: any ListSymbolRepository = BundledListSymbolRepository()
}

private enum IdentifierModelStoreKey: DependencyKey {
    static let liveValue: any IdentifierModelStore = {
        #if DEBUG
        if IdentifierUITestStub.isActive { return StubIdentifierModelStore() }
        #endif
        return LiveIdentifierModelStore()
    }()
}

private enum PhotoIdentifierLoaderKey: DependencyKey {
    static let liveValue: any PhotoIdentifierLoader = {
        #if DEBUG
        if IdentifierUITestStub.isActive { return StubPhotoIdentifierLoader() }
        #endif
        return CoreMLPhotoIdentifierLoader()
    }()
}
