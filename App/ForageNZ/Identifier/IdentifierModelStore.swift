import CoreML
import CryptoKit
import Foundation

nonisolated struct IdentifierDownloadProgress: Sendable, Equatable {
    let completedBytes: Int64
    let totalBytes: Int64

    var fraction: Double {
        totalBytes > 0 ? Double(completedBytes) / Double(totalBytes) : 0
    }
}

/// The installed identifier: both compiled models and the files they are scored with.
nonisolated struct InstalledIdentifierModels: Sendable, Equatable {
    let folder: URL
    let release: IdentifierModelRelease

    var bioclipModel: URL { folder.appending(path: IdentifierModelStorePaths.compiledName(of: release.bioclip.package)) }
    var bioclipNames: URL { folder.appending(path: IdentifierModelStorePaths.downloads).appending(path: release.bioclip.names) }
    var bioclipClasses: URL { folder.appending(path: IdentifierModelStorePaths.downloads).appending(path: release.bioclip.classes) }
    var waikatoModel: URL { folder.appending(path: IdentifierModelStorePaths.compiledName(of: release.waikato.package)) }
    var waikatoClasses: URL { folder.appending(path: IdentifierModelStorePaths.downloads).appending(path: release.waikato.classes) }
}

protocol IdentifierModelStore: Sendable {
    /// The models, when a finished install matches the release this build expects.
    func installedModels() async -> InstalledIdentifierModels?
    /// The size of the whole download, for telling the user before they start it.
    func releaseBytes() async throws(IdentifierModelError) -> Int64
    /// Downloads what is missing (files already downloaded and intact are kept), checks every
    /// file against the release list, then compiles both models.
    func install(
        progress: @escaping @Sendable (IdentifierDownloadProgress) -> Void
    ) async throws(IdentifierModelError) -> InstalledIdentifierModels
    /// Forgets a finished install whose models would not load, so the next run offers the
    /// download again instead of failing the same way every time.
    /// Removes the marker and the compiled models; the names and classes files stay, since
    /// the next install checks each against its hash and fetches any that fail.
    func discardInstall() async
}

protocol ModelCompiler: Sendable {
    func compile(_ package: URL) async throws(IdentifierModelError) -> URL
}

nonisolated struct CoreMLModelCompiler: ModelCompiler {
    func compile(_ package: URL) async throws(IdentifierModelError) -> URL {
        do {
            return try await MLModel.compileModel(at: package)
        } catch {
            throw .compileFailed(package: package.lastPathComponent, description: String(describing: error))
        }
    }
}

nonisolated enum IdentifierModelStorePaths {
    static let downloads = "downloads"
    static let partial = "partial"
    static let marker = "installed.json"
    static let folderName = "PhotoIdentifier"

    static func compiledName(of package: String) -> String {
        URL(filePath: package).deletingPathExtension().lastPathComponent + ".mlmodelc"
    }
}

/// Keeps the identifier in Application Support (excluded from backup: it can be downloaded
/// again). Downloads land in `partial/`, move to `downloads/` once their size and SHA-256 match,
/// and the packages are deleted once the install is recorded, so the phone holds one copy of each model.
/// `installed.json` records the release a finished install was made from.
actor LiveIdentifierModelStore: IdentifierModelStore {
    private let loadRelease: @Sendable () throws(IdentifierModelError) -> IdentifierModelRelease
    private let folder: @Sendable () throws(IdentifierModelError) -> URL
    private let downloader: any ModelFileDownloader
    private let compiler: any ModelCompiler

    init(
        loadRelease: @escaping @Sendable () throws(IdentifierModelError) -> IdentifierModelRelease = { () throws(IdentifierModelError) in
            try IdentifierModelRelease.bundled()
        },
        folder: @escaping @Sendable () throws(IdentifierModelError) -> URL = LiveIdentifierModelStore.applicationSupportFolder,
        downloader: any ModelFileDownloader = URLSessionModelFileDownloader(),
        compiler: any ModelCompiler = CoreMLModelCompiler()
    ) {
        self.loadRelease = loadRelease
        self.folder = folder
        self.downloader = downloader
        self.compiler = compiler
    }

    func installedModels() -> InstalledIdentifierModels? {
        guard let release = try? loadRelease(), let folder = try? folder() else { return nil }
        let models = InstalledIdentifierModels(folder: folder, release: release)
        guard let data = try? Data(contentsOf: folder.appending(path: IdentifierModelStorePaths.marker)),
              (try? JSONDecoder().decode(IdentifierModelRelease.self, from: data)) == release,
              [models.bioclipModel, models.waikatoModel, models.bioclipNames, models.bioclipClasses, models.waikatoClasses]
                .allSatisfy({ FileManager.default.fileExists(atPath: $0.path) })
        else { return nil }
        return models
    }

    func releaseBytes() throws(IdentifierModelError) -> Int64 {
        try loadRelease().totalBytes
    }

    func install(
        progress: @escaping @Sendable (IdentifierDownloadProgress) -> Void
    ) async throws(IdentifierModelError) -> InstalledIdentifierModels {
        if let installed = installedModels() { return installed }
        let release = try loadRelease()
        let folder = try folder()
        let downloads = folder.appending(path: IdentifierModelStorePaths.downloads)
        try Self.prepare(folder)

        let missing = release.files.filter { !Self.isIntact($0, at: downloads.appending(path: $0.path)) }
        try Self.checkSpace(at: folder, for: missing, release: release)

        var completed = release.totalBytes - missing.reduce(0) { $0 + $1.bytes }
        progress(IdentifierDownloadProgress(completedBytes: completed, totalBytes: release.totalBytes))
        for file in missing {
            let partial = folder.appending(path: IdentifierModelStorePaths.partial).appending(path: file.asset)
            let before = completed
            try await downloader.download(file.asset, from: release.releaseURL.appending(path: file.asset), to: partial) { written in
                progress(IdentifierDownloadProgress(completedBytes: before + written, totalBytes: release.totalBytes))
            }
            guard Self.isIntact(file, at: partial) else {
                try? FileManager.default.removeItem(at: partial)
                throw .checksumMismatch(asset: file.asset)
            }
            try Self.move(partial, to: downloads.appending(path: file.path))
            completed = before + file.bytes
        }

        for package in [release.bioclip.package, release.waikato.package] {
            guard !Task.isCancelled else { throw .cancelled }
            let compiled = try await compiler.compile(downloads.appending(path: package))
            try Self.move(compiled, to: folder.appending(path: IdentifierModelStorePaths.compiledName(of: package)))
        }

        do {
            try JSONEncoder().encode(release).write(to: folder.appending(path: IdentifierModelStorePaths.marker), options: .atomic)
        } catch {
            throw .storage(description: String(describing: error))
        }
        for package in [release.bioclip.package, release.waikato.package] {
            try? FileManager.default.removeItem(at: downloads.appending(path: package))
        }
        Self.removeLeftovers(in: folder, keeping: release)
        return InstalledIdentifierModels(folder: folder, release: release)
    }

    func discardInstall() async {
        guard let release = try? loadRelease(), let folder = try? folder() else { return }
        let models = InstalledIdentifierModels(folder: folder, release: release)
        for url in [folder.appending(path: IdentifierModelStorePaths.marker), models.bioclipModel, models.waikatoModel] {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Deletes what an earlier release or an interrupted run left behind: `partial/`, compiled
    /// models under other names, and downloads the current release does not list.
    private static func removeLeftovers(in folder: URL, keeping release: IdentifierModelRelease) {
        let fileManager = FileManager.default
        let keptTopLevel: Set<String> = [
            IdentifierModelStorePaths.downloads,
            IdentifierModelStorePaths.marker,
            IdentifierModelStorePaths.compiledName(of: release.bioclip.package),
            IdentifierModelStorePaths.compiledName(of: release.waikato.package)
        ]
        for name in (try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? [] where !keptTopLevel.contains(name) {
            try? fileManager.removeItem(at: folder.appending(path: name))
        }
        let downloads = folder.appending(path: IdentifierModelStorePaths.downloads)
        let listed = Set(release.files.compactMap { $0.path.split(separator: .pathSeparator).first.map(String.init) })
        for name in (try? fileManager.contentsOfDirectory(atPath: downloads.path)) ?? [] where !listed.contains(name) {
            try? fileManager.removeItem(at: downloads.appending(path: name))
        }
    }

    static func applicationSupportFolder() throws(IdentifierModelError) -> URL {
        do {
            return try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                .appending(path: IdentifierModelStorePaths.folderName)
        } catch {
            throw .storage(description: String(describing: error))
        }
    }

    private static func prepare(_ folder: URL) throws(IdentifierModelError) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var folder = folder
            try folder.setResourceValues(values)
        } catch {
            throw .storage(description: String(describing: error))
        }
    }

    /// The downloads still to fetch, plus room for compiling the two packages before they are deleted.
    private static func checkSpace(at folder: URL, for missing: [IdentifierModelRelease.File], release: IdentifierModelRelease) throws(IdentifierModelError) {
        let packages = [release.bioclip.package, release.waikato.package]
        let packageBytes = release.files.filter { file in packages.contains { file.path.hasPrefix($0 + .pathSeparator) } }.reduce(0) { $0 + $1.bytes }
        let needed = missing.reduce(0) { $0 + $1.bytes } + packageBytes
        guard let available = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage else { return }
        guard available >= needed else { throw .notEnoughSpace(neededBytes: needed, availableBytes: available) }
    }

    private static func isIntact(_ file: IdentifierModelRelease.File, at url: URL) -> Bool {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, Int64(size) == file.bytes else { return false }
        return sha256(of: url) == file.sha256
    }

    private static func sha256(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try? handle.read(upToCount: hashChunkBytes), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static let hashChunkBytes = 4 << 20

    private static func move(_ source: URL, to destination: URL) throws(IdentifierModelError) {
        do {
            try FileManager.default.moveReplacing(source, to: destination)
        } catch {
            throw .storage(description: String(describing: error))
        }
    }
}

extension FileManager {
    nonisolated func moveReplacing(_ source: URL, to destination: URL) throws {
        try createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fileExists(atPath: destination.path) {
            try removeItem(at: destination)
        }
        try moveItem(at: source, to: destination)
    }
}
