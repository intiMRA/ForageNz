import AVFoundation
import Dependencies
import Foundation
import Synchronization
import Testing

@testable import ForageNZ

private func species(
    _ id: SpeciesID,
    _ commonName: String,
    scientificName: String,
    group: ForageGroup = .herbs,
    caution: CautionLevel = .careRequired,
    lookalikes: [SpeciesID] = [],
    photo: String? = nil
) -> ForageSpecies {
    ForageSpecies(
        id: id.rawValue,
        commonName: commonName,
        scientificName: scientificName,
        group: group,
        origin: .introduced,
        caution: caution,
        summary: "A plant.",
        habitat: "Verges.",
        identification: "Green.",
        edibleParts: caution == .doNotEat ? SourcedText(ForageSpecies.noEdibleParts) : "Leaves.",
        preparation: "Raw.",
        lookalikes: lookalikes.map { Lookalike(name: "Lookalike", scientificName: nil, risk: .deadly, howToTell: "Look closer.", entry: $0) },
        photos: photo.map { [SpeciesPhoto(fileName: $0, caption: "Leaves.", credit: "(c) Someone (CC BY)")] } ?? []
    )
}

private let wildCarrot = species(.wildCarrot, "Wild carrot", scientificName: "Daucus carota", lookalikes: [.hemlock], photo: "wild-carrot-1.heic")
private let cowParsley = species(.cowParsley, "Cow parsley", scientificName: "Anthriscus sylvestris")
private let hemlock = species(.hemlock, "Hemlock", scientificName: "Conium maculatum", caution: .doNotEat)
private let deathCap = species(.deathCap, "Death cap", scientificName: "Amanita phalloides", group: .fungi, caution: .doNotEat)
private let libertyCap = species(.libertyCap, "Liberty cap", scientificName: "Psilocybe semilanceata", group: .fungi, caution: .psychoactive)
private let catalogueSpecies = [wildCarrot, cowParsley, hemlock, deathCap, libertyCap]

private func lookup(_ id: SpeciesID) -> ForageSpecies? {
    catalogueSpecies.first { $0.id == id.rawValue }
}

private func suggestion(_ id: SpeciesID, doNotEat: Bool = false, outOfSeason: Bool = false) -> Suggestion {
    Suggestion(species: id, isDoNotEat: doNotEat, isOutOfSeason: outOfSeason)
}

@Suite("Photo suggestion copy")
struct PhotoSuggestionCopyTests {
    /// The safety wording is the owner's to change; a silent edit to any of it fails here.
    @Test("Every warning reads exactly as the plan states it")
    func pinnedWarnings() {
        let pinned: [(LocalizedStringResource, String)] = [
            (PhotoSuggestionCopy.warningAcknowledge, "I understand — this is not an identification"),
            (PhotoSuggestionCopy.resultsBanner, "Not an identification. Do not eat anything you are not 100% sure of."),
            (PhotoSuggestionCopy.poisonBanner, "One possible match is poisonous. Do not eat it on a photo match."),
            (PhotoSuggestionCopy.mushroomWarning, "Mushrooms cannot be identified from a photo. Many deadly species look like edible ones — check spore print, gills, ring and volva on the page."),
            (PhotoSuggestionCopy.lookalikePairWarning, "A photo can't tell these apart."),
            (PhotoSuggestionCopy.possibleMatches, "Possible matches"),
            (PhotoSuggestionCopy.noConfidentMatch, "No confident match"),
            (PhotoSuggestionCopy.arrivedWithLookalikes, "You got here from a photo guess. It could be one of the lookalikes."),
        ]
        for (copy, expected) in pinned {
            #expect(String(localized: copy) == expected)
        }
    }

    @Test("The warning page keeps each point the plan lists")
    func warningPagePoints() {
        let points = PhotoSuggestionCopy.warningPoints.map { String(localized: $0) }
        let required = [
            "Do not eat anything you are not 100% sure of.",
            "Suggestions can be wrong, and the real species may not be in the list.",
            "Mushrooms cannot be identified from a photo.",
            "Nothing leaves your phone.",
        ]
        for phrase in required {
            #expect(points.contains { $0.contains(phrase) }, "Warning page lost: \(phrase)")
        }
    }
}

@Suite("Photo suggestion results model")
struct PhotoSuggestionsModelTests {
    @Test("Matches keep the rules' order and season label; dangers are never season-labelled")
    func rows() {
        let model = PhotoSuggestionsModel(
            PhotoSuggestions(basis: .bothModels, matches: [suggestion(.cowParsley), suggestion(.wildCarrot, outOfSeason: true)], dangers: [.hemlock]),
            species: lookup
        )
        #expect(model.matches.map(\.speciesID) == [.cowParsley, .wildCarrot])
        #expect(model.matches.map(\.isOutOfSeason) == [false, true])
        #expect(model.matches.last?.photoFileName == "wild-carrot-1.heic")
        #expect(model.dangers.map(\.speciesID) == [.hemlock])
        #expect(model.dangers.allSatisfy { !$0.isOutOfSeason })
        #expect(model.hasConfidentMatch)
    }

    @Test("Only the danger cautions get a badge, so no row says what is safe to eat")
    func dangerBadges() {
        let model = PhotoSuggestionsModel(
            PhotoSuggestions(basis: .bioclipAlone, matches: [suggestion(.wildCarrot), suggestion(.libertyCap), suggestion(.deathCap, doNotEat: true)], dangers: []),
            species: lookup
        )
        #expect(model.matches.map(\.dangerBadge) == [nil, .psychoactive, .doNotEat])
    }

    @Test("A do-not-eat danger below the cut still raises the poison banner")
    func poisonBannerFromDanger() {
        let model = PhotoSuggestionsModel(
            PhotoSuggestions(basis: .bothModels, matches: [suggestion(.cowParsley)], dangers: [.hemlock]),
            species: lookup
        )
        #expect(model.showsPoisonBanner)
        #expect(!model.showsMushroomWarning)
    }

    @Test("A do-not-eat match raises the poison banner; safe matches alone do not")
    func poisonBannerFromMatch() {
        let poisonous = PhotoSuggestionsModel(
            PhotoSuggestions(basis: .bothModels, matches: [suggestion(.hemlock, doNotEat: true)], dangers: []),
            species: lookup
        )
        let safe = PhotoSuggestionsModel(
            PhotoSuggestions(basis: .bothModels, matches: [suggestion(.cowParsley)], dangers: []),
            species: lookup
        )
        #expect(poisonous.showsPoisonBanner)
        #expect(!safe.showsPoisonBanner)
    }

    @Test("Any mushroom on the screen adds the mushroom warning, a danger included")
    func mushroomWarning() {
        let model = PhotoSuggestionsModel(
            PhotoSuggestions(basis: .none, matches: [], dangers: [.deathCap]),
            species: lookup
        )
        #expect(model.showsMushroomWarning)
        #expect(model.showsPoisonBanner)
        #expect(!model.hasConfidentMatch)
    }

    @Test("Listed species the guide records as lookalikes are named once, whichever carries the card")
    func lookalikePairs() {
        let model = PhotoSuggestionsModel(
            PhotoSuggestions(basis: .bothModels, matches: [suggestion(.hemlock, doNotEat: true), suggestion(.cowParsley), suggestion(.wildCarrot)], dangers: []),
            species: lookup
        )
        #expect(model.lookalikePairs == [PhotoSuggestionPair(first: "Hemlock", second: "Wild carrot")])
    }

    @Test("A suggestion with no page in this build is left off rather than shown blank")
    func missingEntry() {
        let model = PhotoSuggestionsModel(
            PhotoSuggestions(basis: .bothModels, matches: [suggestion(.alexanders), suggestion(.cowParsley)], dangers: [.tutu]),
            species: lookup
        )
        #expect(model.matches.map(\.speciesID) == [.cowParsley])
        #expect(model.dangers.isEmpty)
    }
}

// MARK: - Store

private actor RecordingModelStore: IdentifierModelStore {
    var installed: InstalledIdentifierModels?
    let installResult: Result<InstalledIdentifierModels, IdentifierModelError>
    let bytes: Result<Int64, IdentifierModelError>

    init(installed: InstalledIdentifierModels?, installResult: Result<InstalledIdentifierModels, IdentifierModelError>, bytes: Result<Int64, IdentifierModelError> = .success(1_000)) {
        self.installed = installed
        self.installResult = installResult
        self.bytes = bytes
    }

    func installedModels() -> InstalledIdentifierModels? { installed }

    func releaseBytes() throws(IdentifierModelError) -> Int64 { try bytes.get() }

    func install(progress: @escaping @Sendable (IdentifierDownloadProgress) -> Void) throws(IdentifierModelError) -> InstalledIdentifierModels {
        try installResult.get()
    }

    func discardInstall() async { installed = nil }
}

private actor FailingLoader: PhotoIdentifierLoader {
    let error: IdentifierInferenceError

    init(_ error: IdentifierInferenceError) {
        self.error = error
    }

    func load(_ models: InstalledIdentifierModels) async throws(IdentifierInferenceError) -> any PhotoIdentifier {
        throw error
    }
}

private actor CountingLoader: PhotoIdentifierLoader {
    private(set) var loadCount = 0
    let identifier: any PhotoIdentifier

    init(identifier: any PhotoIdentifier) {
        self.identifier = identifier
    }

    func load(_ models: InstalledIdentifierModels) async throws(IdentifierInferenceError) -> any PhotoIdentifier {
        loadCount += 1
        return identifier
    }
}

private struct FixedIdentifier: PhotoIdentifier {
    let result: Result<PhotoScores, IdentifierInferenceError>

    func scores(for photo: Data) async throws(IdentifierInferenceError) -> PhotoScores {
        try result.get()
    }
}

private let carrotScores = PhotoScores(
    bioclip: [
        ScoredName(name: "daucus carota", score: 0.6, kingdom: .plantae, taxa: []),
        ScoredName(name: "conium maculatum", score: 0.05, kingdom: .plantae, taxa: []),
    ],
    waikato: [ScoredName(name: "daucus carota", score: 0.5, kingdom: .plantae, taxa: [])]
)

private func installed() throws -> InstalledIdentifierModels {
    InstalledIdentifierModels(folder: FileManager.default.temporaryDirectory, release: try IdentifierModelRelease.bundled())
}

@MainActor
private func makeStore(
    modelStore: any IdentifierModelStore,
    loader: any PhotoIdentifierLoader = CountingLoader(identifier: FixedIdentifier(result: .success(carrotScores))),
    photos: [ChosenPhoto] = []
) -> PhotoSuggestionStore {
    withDependencies {
        $0.identifierModelStore = modelStore
        $0.photoIdentifierLoader = loader
    } operation: {
        PhotoSuggestionStore(catalogue: IdentifierCatalogue(species: catalogueSpecies), ordering: .bestMatchFirst, photos: photos)
    }
}

private func photo() -> ChosenPhoto {
    ChosenPhoto(id: UUID(), data: Data([1]))
}

@Suite("Photo suggestion store")
@MainActor
struct PhotoSuggestionStoreTests {
    @Test("Every run opens on the warning")
    func startsOnWarning() throws {
        let store = makeStore(modelStore: RecordingModelStore(installed: try installed(), installResult: .success(try installed())))
        #expect(store.stage == .warning)
    }

    @Test("Past the warning, installed models go straight to the photos")
    func installedGoesToPhotos() async throws {
        let store = makeStore(modelStore: RecordingModelStore(installed: try installed(), installResult: .success(try installed())))
        await store.acknowledgeWarning()
        #expect(store.stage == .choosingPhotos(message: nil))
    }

    @Test("Without the models the download is offered with its size")
    func offersDownload() async throws {
        let store = makeStore(modelStore: RecordingModelStore(installed: nil, installResult: .success(try installed()), bytes: .success(478_700_000)))
        await store.acknowledgeWarning()
        #expect(store.stage == .needsDownload(bytes: 478_700_000, message: nil))
    }

    @Test("An unreadable release list says why instead of offering a download of unknown size")
    func releaseListUnreadable() async throws {
        let failure = IdentifierModelError.releaseListMissing
        let store = makeStore(modelStore: RecordingModelStore(installed: nil, installResult: .failure(failure), bytes: .failure(failure)))
        await store.acknowledgeWarning()
        #expect(store.stage == .needsDownload(bytes: nil, message: failure.userMessage))
    }

    @Test("A finished download goes on to the photos")
    func downloadSucceeds() async throws {
        let store = makeStore(modelStore: RecordingModelStore(installed: nil, installResult: .success(try installed())))
        await store.acknowledgeWarning()
        await store.download()
        #expect(store.stage == .choosingPhotos(message: nil))
    }

    @Test("A failed download offers it again with the reason")
    func downloadFails() async throws {
        let failure = IdentifierModelError.checksumMismatch(asset: "x")
        let store = makeStore(modelStore: RecordingModelStore(installed: nil, installResult: .failure(failure), bytes: .success(10)))
        await store.acknowledgeWarning()
        await store.download()
        #expect(store.stage == .needsDownload(bytes: 10, message: failure.userMessage))
    }

    @Test("Progress only moves forward, and only while downloading")
    func progressGuard() async throws {
        let store = makeStore(modelStore: RecordingModelStore(installed: nil, installResult: .success(try installed())))
        store.receive(IdentifierDownloadProgress(completedBytes: 5, totalBytes: 10))
        #expect(store.stage == .warning)

        await store.acknowledgeWarning()
        await store.download()
        store.receive(IdentifierDownloadProgress(completedBytes: 5, totalBytes: 10))
        #expect(store.stage == .choosingPhotos(message: nil), "A late report must not reopen a finished download")
    }

    @Test("A late progress report cannot move the bar back")
    func progressNeverGoesBack() async throws {
        let blocking = BlockingModelStore()
        let store = makeStore(modelStore: blocking)
        let download = Task { await store.download() }
        await blocking.waitUntilInstalling()

        store.receive(IdentifierDownloadProgress(completedBytes: 6, totalBytes: 10))
        store.receive(IdentifierDownloadProgress(completedBytes: 4, totalBytes: 10))
        #expect(store.stage == .downloading(IdentifierDownloadProgress(completedBytes: 6, totalBytes: 10)))

        download.cancel()
        await download.value
        #expect(store.stage == .needsDownload(bytes: nil, message: IdentifierModelError.cancelled.userMessage))
    }

    @Test("No more than three photos are kept")
    func photoLimit() throws {
        let store = makeStore(modelStore: RecordingModelStore(installed: try installed(), installResult: .success(try installed())))
        for _ in 0..<4 { store.addPhoto(Data([1])) }
        #expect(store.photos.count == PhotoSuggestionStore.maximumPhotos)
        #expect(!store.canAddPhotos)

        store.removePhoto(store.photos[0].id)
        #expect(store.photos.count == 2)
        #expect(store.remainingPhotoSlots == 1)
    }

    @Test("Suggest runs every photo through the rules and keeps the danger")
    func suggestGivesResults() async throws {
        let store = makeStore(modelStore: RecordingModelStore(installed: try installed(), installResult: .success(try installed())), photos: [photo(), photo()])
        await store.acknowledgeWarning()
        await store.suggest()
        guard case .results(let result) = store.stage else {
            Issue.record("Expected results, got \(store.stage)")
            return
        }
        #expect(result.matches.map(\.species) == [.wildCarrot])
        #expect(result.dangers == [.hemlock])
    }

    @Test("The models are loaded once however many times the user asks")
    func loadsOnce() async throws {
        let loader = CountingLoader(identifier: FixedIdentifier(result: .success(carrotScores)))
        let store = makeStore(modelStore: RecordingModelStore(installed: try installed(), installResult: .success(try installed())), loader: loader, photos: [photo()])
        await store.acknowledgeWarning()
        await store.suggest()
        store.startOver()
        #expect(store.photos.isEmpty)
        store.addPhoto(Data([1]))
        await store.suggest()
        #expect(await loader.loadCount == 1)
    }

    @Test("A photo the models cannot read goes back to the photos with the reason")
    func inferenceFails() async throws {
        let loader = CountingLoader(identifier: FixedIdentifier(result: .failure(.unreadablePhoto)))
        let store = makeStore(modelStore: RecordingModelStore(installed: try installed(), installResult: .success(try installed())), loader: loader, photos: [photo()])
        await store.acknowledgeWarning()
        await store.suggest()
        #expect(store.stage == .choosingPhotos(message: IdentifierInferenceError.unreadablePhoto.userMessage))
        #expect(store.photos.count == 1, "The photos stay so the user can swap the bad one")
    }

    @Test("Models that will not load are forgotten and the download is offered again")
    func unloadableModelsOfferTheDownload() async throws {
        let modelStore = RecordingModelStore(installed: try installed(), installResult: .success(try installed()))
        let store = makeStore(modelStore: modelStore, loader: FailingLoader(.modelUnloadable(name: "A", description: "corrupt")), photos: [photo()])
        await store.acknowledgeWarning()
        await store.suggest()
        let message = IdentifierInferenceError.modelUnloadable(name: "A", description: "corrupt").userMessage
        #expect(store.stage == .needsDownload(bytes: 1_000, message: message))
        #expect(await modelStore.installed == nil)
        #expect(store.photos.count == 1, "The photos stay for after the download")
    }

    @Test("A stopped check goes back to the photos without an error")
    func inferenceCancelled() async throws {
        let loader = CountingLoader(identifier: FixedIdentifier(result: .failure(.cancelled)))
        let store = makeStore(modelStore: RecordingModelStore(installed: try installed(), installResult: .success(try installed())), loader: loader, photos: [photo()])
        await store.acknowledgeWarning()
        await store.suggest()
        #expect(store.stage == .choosingPhotos(message: nil))
    }

    @Test("Suggest does nothing without a photo")
    func suggestNeedsAPhoto() async throws {
        let store = makeStore(modelStore: RecordingModelStore(installed: try installed(), installResult: .success(try installed())))
        await store.acknowledgeWarning()
        await store.suggest()
        #expect(store.stage == .choosingPhotos(message: nil))
    }
}

/// Holds `install` open until the task is cancelled, so a test can report progress mid-download.
private actor BlockingModelStore: IdentifierModelStore {
    private var started = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func installedModels() -> InstalledIdentifierModels? { nil }

    func releaseBytes() throws(IdentifierModelError) -> Int64 { 10 }

    func discardInstall() async {}

    func install(progress: @escaping @Sendable (IdentifierDownloadProgress) -> Void) async throws(IdentifierModelError) -> InstalledIdentifierModels {
        started = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
        try? await Task.sleep(for: .seconds(600))
        throw .cancelled
    }

    func waitUntilInstalling() async {
        guard !started else { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

@Suite("Camera access")
struct CameraAccessTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let status: AVAuthorizationStatus
        let answer: Bool
        let expected: CameraAccess
        let asks: Bool

        var testDescription: String { "status \(status.rawValue), answer \(answer)" }
    }

    @Test(
        "Only an authorised camera, or a yes to the first ask, opens the camera",
        arguments: [
            Case(status: .authorized, answer: false, expected: .granted, asks: false),
            Case(status: .notDetermined, answer: true, expected: .granted, asks: true),
            Case(status: .notDetermined, answer: false, expected: .off, asks: true),
            Case(status: .denied, answer: true, expected: .off, asks: false),
            Case(status: .restricted, answer: true, expected: .restricted, asks: false)
        ]
    )
    func resolve(_ testCase: Case) async {
        let asked = Mutex(false)
        let access = await CameraAccess.resolve(testCase.status) {
            asked.withLock { $0 = true }
            return testCase.answer
        }
        #expect(access == testCase.expected)
        #expect(asked.withLock { $0 } == testCase.asks)
    }
}
