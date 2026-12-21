import CryptoKit
import Foundation
import Synchronization
import Testing

@testable import ForageNZ

private func sha256(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

/// Serves each asset from `contents`, recording which assets were fetched.
private final class StubDownloader: ModelFileDownloader {
    let contents: [String: Data]
    let fetched = Mutex<[String]>([])
    let failing: IdentifierModelError?

    init(contents: [String: Data], failing: IdentifierModelError? = nil) {
        self.contents = contents
        self.failing = failing
    }

    func download(
        _ asset: String,
        from url: URL,
        to destination: URL,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws(IdentifierModelError) {
        fetched.withLock { $0.append(asset) }
        if let failing { throw failing }
        let data = contents[asset] ?? Data()
        do {
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: destination)
        } catch {
            throw .storage(description: String(describing: error))
        }
        progress(Int64(data.count))
    }
}

/// "Compiles" a package by copying it to a temporary `.mlmodelc` folder.
private struct StubCompiler: ModelCompiler {
    func compile(_ package: URL) async throws(IdentifierModelError) -> URL {
        let compiled = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".mlmodelc")
        do {
            try FileManager.default.copyItem(at: package, to: compiled)
        } catch {
            throw .compileFailed(package: package.lastPathComponent, description: String(describing: error))
        }
        return compiled
    }
}

private struct Fixture {
    let folder = FileManager.default.temporaryDirectory.appending(path: "identifier-store-\(UUID().uuidString)")
    let contents: [String: Data] = [
        "A.mlpackage.Manifest.json": Data("a-manifest".utf8),
        "A.mlpackage.weight.bin": Data("a-weights".utf8),
        "B.mlpackage.Manifest.json": Data("b-manifest".utf8),
        "names.f16": Data("names".utf8),
        "a-classes.json": Data("[]".utf8),
        "b-classes.json": Data("[]".utf8),
    ]

    var release: IdentifierModelRelease {
        let paths = [
            "A.mlpackage.Manifest.json": "A.mlpackage/Manifest.json",
            "A.mlpackage.weight.bin": "A.mlpackage/Data/weight.bin",
            "B.mlpackage.Manifest.json": "B.mlpackage/Manifest.json",
        ]
        return IdentifierModelRelease(
            releaseURL: URL(string: "https://example.invalid/release/")!,
            files: contents.keys.sorted().map { asset in
                let data = contents[asset]!
                return .init(asset: asset, path: paths[asset] ?? asset, bytes: Int64(data.count), sha256: sha256(data))
            },
            bioclip: .init(package: "A.mlpackage", names: "names.f16", classes: "a-classes.json",
                           embeddingSize: 2, logitScale: 100, resizeShorterEdge: 224, cropSize: 224),
            waikato: .init(package: "B.mlpackage", classes: "b-classes.json", resizeShorterEdge: 416, cropSize: 384)
        )
    }

    func store(_ downloader: StubDownloader, release: IdentifierModelRelease? = nil) -> LiveIdentifierModelStore {
        let release = release ?? self.release
        let folder = folder
        return LiveIdentifierModelStore(
            loadRelease: { () throws(IdentifierModelError) in release },
            folder: { () throws(IdentifierModelError) in folder },
            downloader: downloader,
            compiler: StubCompiler()
        )
    }
}

@Suite("Identifier model download")
struct IdentifierModelStoreTests {
    @Test func nothingIsInstalledBeforeTheDownload() async {
        let fixture = Fixture()
        #expect(await fixture.store(StubDownloader(contents: fixture.contents)).installedModels() == nil)
    }

    @Test func installDownloadsEveryFileCompilesBothModelsAndDropsThePackages() async throws {
        let fixture = Fixture()
        let downloader = StubDownloader(contents: fixture.contents)
        let store = fixture.store(downloader)

        let installed = try await store.install { _ in }

        #expect(downloader.fetched.withLock { Set($0) } == Set(fixture.contents.keys))
        let files = FileManager.default
        #expect(files.fileExists(atPath: installed.bioclipModel.appending(path: "Data/weight.bin").path))
        #expect(files.fileExists(atPath: installed.waikatoModel.appending(path: "Manifest.json").path))
        #expect(try Data(contentsOf: installed.bioclipNames) == fixture.contents["names.f16"])
        #expect(files.fileExists(atPath: installed.waikatoClasses.path))
        #expect(!files.fileExists(atPath: fixture.folder.appending(path: "downloads/A.mlpackage").path))
        #expect(await store.installedModels() == installed)
        #expect(try fixture.folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }

    @Test func anInstallMissingItsNamesFileIsNotReportedAsInstalled() async throws {
        let fixture = Fixture()
        let store = fixture.store(StubDownloader(contents: fixture.contents))
        let installed = try await store.install { _ in }

        try FileManager.default.removeItem(at: installed.bioclipNames)

        #expect(await store.installedModels() == nil)
    }

    @Test func discardingAnInstallOffersTheDownloadAgain() async throws {
        let fixture = Fixture()
        let store = fixture.store(StubDownloader(contents: fixture.contents))
        _ = try await store.install { _ in }

        await store.discardInstall()

        #expect(await store.installedModels() == nil)
    }

    @Test func installRemovesWhatAnEarlierRunLeftBehind() async throws {
        let fixture = Fixture()
        let files = FileManager.default
        let stale = [
            fixture.folder.appending(path: "Old.mlmodelc"),
            fixture.folder.appending(path: "partial/old-asset"),
            fixture.folder.appending(path: "downloads/old-names.f16"),
        ]
        for url in stale {
            try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("old".utf8).write(to: url)
        }

        let installed = try await fixture.store(StubDownloader(contents: fixture.contents)).install { _ in }

        for url in stale {
            #expect(!files.fileExists(atPath: url.path), "\(url.lastPathComponent) was left behind")
        }
        #expect(files.fileExists(atPath: installed.bioclipNames.path))
    }

    @Test func progressEndsAtTheReleaseTotal() async throws {
        let fixture = Fixture()
        let reports = Mutex<[IdentifierDownloadProgress]>([])

        _ = try await fixture.store(StubDownloader(contents: fixture.contents)).install { progress in
            reports.withLock { $0.append(progress) }
        }

        let all = reports.withLock { $0 }
        #expect(all.first?.completedBytes == 0)
        #expect(all.last == IdentifierDownloadProgress(completedBytes: fixture.release.totalBytes, totalBytes: fixture.release.totalBytes))
        #expect(all.map(\.completedBytes) == all.map(\.completedBytes).sorted())
    }

    @Test func aDamagedFileIsRejectedAndNotKept() async throws {
        let fixture = Fixture()
        var damaged = fixture.contents
        damaged["names.f16"] = Data("NAMES".utf8)
        let store = fixture.store(StubDownloader(contents: damaged))

        await #expect(throws: IdentifierModelError.checksumMismatch(asset: "names.f16")) {
            try await store.install { _ in }
        }
        #expect(!FileManager.default.fileExists(atPath: fixture.folder.appending(path: "partial/names.f16").path))
        #expect(!FileManager.default.fileExists(atPath: fixture.folder.appending(path: "downloads/names.f16").path))
        #expect(await store.installedModels() == nil)
    }

    @Test func aRetryFetchesOnlyWhatIsMissing() async throws {
        let fixture = Fixture()
        var damaged = fixture.contents
        damaged["names.f16"] = Data("NAMES".utf8)
        #expect(fixture.release.files.last?.asset == "names.f16", "the damaged file must come last for this test")
        _ = try? await fixture.store(StubDownloader(contents: damaged)).install { _ in }

        let retry = StubDownloader(contents: fixture.contents)
        _ = try await fixture.store(retry).install { _ in }

        #expect(retry.fetched.withLock { $0 } == ["names.f16"])
    }

    @Test func aDownloadFailureIsReported() async {
        let fixture = Fixture()
        let store = fixture.store(StubDownloader(contents: fixture.contents, failing: .httpStatus(asset: "x", code: 404)))

        await #expect(throws: IdentifierModelError.httpStatus(asset: "x", code: 404)) {
            try await store.install { _ in }
        }
    }

    @Test func aNewReleaseIsNotTakenForInstalled() async throws {
        let fixture = Fixture()
        _ = try await fixture.store(StubDownloader(contents: fixture.contents)).install { _ in }
        let old = fixture.release
        let newer = IdentifierModelRelease(releaseURL: URL(string: "https://example.invalid/v2/")!, files: old.files,
                                           bioclip: old.bioclip, waikato: old.waikato)

        #expect(await fixture.store(StubDownloader(contents: fixture.contents), release: newer).installedModels() == nil)
    }

    @Test func theBundledReleaseListsEveryFileTheModelsNeed() throws {
        let release = try IdentifierModelRelease.bundled()
        let paths = Set(release.files.map(\.path))

        #expect(paths.contains(release.bioclip.names))
        #expect(paths.contains(release.bioclip.classes))
        #expect(paths.contains(release.waikato.classes))
        for package in [release.bioclip.package, release.waikato.package] {
            #expect(paths.contains("\(package)/Manifest.json"))
        }
        #expect(release.files.allSatisfy { $0.sha256.count == 64 && $0.bytes > 0 })
        #expect(Set(release.files.map(\.asset)).count == release.files.count)
    }
}

/// Answers every request with the status and body set for its URL path.
private final class StubURLProtocol: URLProtocol {
    struct Stub {
        let status: Int
        let body: Data
    }

    static let responses = Mutex<[String: Stub]>([:])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let stub = Self.responses.withLock({ $0[url.path] }),
              let response = HTTPURLResponse(url: url, statusCode: stub.status, httpVersion: nil, headerFields: nil)
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: stub.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite("Identifier file download")
struct URLSessionModelFileDownloaderTests {
    private let downloader: URLSessionModelFileDownloader = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSessionModelFileDownloader(configuration: configuration)
    }()

    @Test func aFinishedDownloadIsMovedToItsDestination() async throws {
        let path = "/ok-\(UUID().uuidString)"
        StubURLProtocol.responses.withLock { $0[path] = StubURLProtocol.Stub(status: 200, body: Data("weights".utf8)) }
        let destination = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/file.bin")

        try await downloader.download("file.bin", from: URL(string: "https://example.invalid\(path)")!, to: destination) { _ in }

        #expect(try Data(contentsOf: destination) == Data("weights".utf8))
    }

    @Test func anErrorStatusIsReportedAndNothingIsWritten() async {
        let path = "/missing-\(UUID().uuidString)"
        StubURLProtocol.responses.withLock { $0[path] = StubURLProtocol.Stub(status: 404, body: Data("Not Found".utf8)) }
        let destination = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/file.bin")

        await #expect(throws: IdentifierModelError.httpStatus(asset: "file.bin", code: 404)) {
            try await downloader.download("file.bin", from: URL(string: "https://example.invalid\(path)")!, to: destination) { _ in }
        }
        #expect(!FileManager.default.fileExists(atPath: destination.path))
    }
}
