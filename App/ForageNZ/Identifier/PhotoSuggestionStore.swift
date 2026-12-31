import Dependencies
import Foundation
import Observation

/// A photo the user has added, kept only while the screen is open.
nonisolated struct ChosenPhoto: Identifiable, Equatable, Sendable {
    let id: UUID
    let data: Data
}

/// One run of the photo suggestions, from the warning page to the results. A fresh store is
/// made each time the screens open, so the warning is always the first thing shown.
@Observable @MainActor
final class PhotoSuggestionStore {
    enum Stage: Equatable {
        case warning
        case checkingInstall
        /// `bytes` is `nil` when the release list could not be read; `message` says why the last
        /// attempt failed.
        case needsDownload(bytes: Int64?, message: String?)
        case downloading(IdentifierDownloadProgress)
        case choosingPhotos(message: String?)
        case checking
        case results(PhotoSuggestions)
    }

    static let maximumPhotos = 3

    private(set) var stage: Stage = .warning
    private(set) var photos: [ChosenPhoto]

    @ObservationIgnored @Dependency(\.identifierModelStore) private var modelStore
    @ObservationIgnored @Dependency(\.photoIdentifierLoader) private var loader
    @ObservationIgnored @Dependency(\.cameraAccess) private var camera
    @ObservationIgnored private let catalogue: IdentifierCatalogue
    @ObservationIgnored private let ordering: SuggestionOrdering
    @ObservationIgnored private let rules = SuggestionRules()
    @ObservationIgnored private var models: InstalledIdentifierModels?
    @ObservationIgnored private var identifier: (any PhotoIdentifier)?
    @ObservationIgnored private var releaseBytes: Int64?

    init(catalogue: IdentifierCatalogue, ordering: SuggestionOrdering, photos: [ChosenPhoto] = []) {
        self.catalogue = catalogue
        self.ordering = ordering
        self.photos = photos
    }

    var canAddPhotos: Bool { photos.count < Self.maximumPhotos }
    var remainingPhotoSlots: Int { Self.maximumPhotos - photos.count }

    func acknowledgeWarning() async {
        stage = .checkingInstall
        if let installed = await modelStore.installedModels() {
            models = installed
            stage = .choosingPhotos(message: nil)
            return
        }
        do {
            releaseBytes = try await modelStore.releaseBytes()
            stage = .needsDownload(bytes: releaseBytes, message: nil)
        } catch {
            stage = .needsDownload(bytes: nil, message: error.userMessage)
        }
    }

    func download() async {
        stage = .downloading(IdentifierDownloadProgress(completedBytes: 0, totalBytes: releaseBytes ?? 0))
        do {
            models = try await modelStore.install { [weak self] progress in
                Task { @MainActor [weak self] in self?.receive(progress) }
            }
            stage = .choosingPhotos(message: nil)
        } catch {
            stage = .needsDownload(bytes: releaseBytes, message: error.userMessage)
        }
    }

    /// Progress arrives from the downloader's queue, one hop each, so a late or out-of-order
    /// report is dropped rather than moving the bar back or reopening a finished download.
    func receive(_ progress: IdentifierDownloadProgress) {
        guard case .downloading(let current) = stage, progress.completedBytes >= current.completedBytes else { return }
        stage = .downloading(progress)
    }

    func addPhoto(_ data: Data) {
        guard canAddPhotos else { return }
        photos.append(ChosenPhoto(id: UUID(), data: data))
        stage = .choosingPhotos(message: nil)
    }

    func removePhoto(_ id: ChosenPhoto.ID) {
        photos.removeAll { $0.id == id }
    }

    /// Whether "Take a photo" may open the camera, asking the first time.
    func cameraAccess() async -> CameraAccess {
        await camera.access()
    }

    func reportUnreadablePhoto() {
        stage = .choosingPhotos(message: IdentifierInferenceError.unreadablePhoto.userMessage)
    }

    func suggest() async {
        guard !photos.isEmpty, let models else { return }
        stage = .checking
        do throws(IdentifierInferenceError) {
            let identifier = try await loadedIdentifier(models)
            var scores: [PhotoScores] = []
            for photo in photos {
                scores.append(try await identifier.scores(for: photo.data))
            }
            stage = .results(rules.suggest(from: scores, catalogue: catalogue, ordering: ordering))
        } catch .cancelled {
            stage = .choosingPhotos(message: nil)
        } catch {
            switch error {
            case .modelUnloadable, .filesUnreadable:
                await offerDownloadAgain(after: error)
            default:
                stage = .choosingPhotos(message: error.userMessage)
            }
        }
    }

    func startOver() {
        photos.removeAll()
        stage = .choosingPhotos(message: nil)
    }

    /// The installed models would not load: forget the install and offer the download again,
    /// rather than leaving a message that says to download while never offering it.
    private func offerDownloadAgain(after error: IdentifierInferenceError) async {
        await modelStore.discardInstall()
        models = nil
        identifier = nil
        releaseBytes = try? await modelStore.releaseBytes()
        stage = .needsDownload(bytes: releaseBytes, message: error.userMessage)
    }

    private func loadedIdentifier(_ models: InstalledIdentifierModels) async throws(IdentifierInferenceError) -> any PhotoIdentifier {
        if let identifier { return identifier }
        let loaded = try await loader.load(models)
        identifier = loaded
        return loaded
    }
}
