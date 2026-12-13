import Foundation

/// Where a catalogue's files are, given its root folder.
///
/// A catalogue is a folder holding `Data/species.json`, `Data/Photos/`, a staging area for
/// candidate photos and `catalogue.json`, its settings.
public nonisolated struct CatalogueLayout: Sendable, Equatable {
    public static let dataDirectoryName = "Data"
    public static let speciesFileName = "species.json"
    public static let stagingDirectoryName = ".staged-photos"
    public static let settingsFileName = "catalogue.json"

    public let root: URL
    public let speciesFile: URL

    public init(root: URL) {
        self.root = root.standardizedFileURL
        speciesFile = self.root.appending(path: Self.dataDirectoryName).appending(path: Self.speciesFileName)
    }

    /// The layout of the catalogue whose species file is at `speciesFile`: its photos sit
    /// beside the file, and the root is the folder above.
    public init(speciesFile: URL) {
        self.speciesFile = speciesFile.standardizedFileURL
        root = self.speciesFile.deletingLastPathComponent().deletingLastPathComponent()
    }

    public var dataDirectory: URL { speciesFile.deletingLastPathComponent() }
    public var photos: URL { dataDirectory.appending(path: CataloguePhotos.directoryName) }
    /// May not exist yet: the photo fetcher creates it, and readers treat a missing folder as empty.
    public var staging: URL { root.appending(path: Self.stagingDirectoryName) }
    public var settingsFile: URL { root.appending(path: Self.settingsFileName) }

    /// `true` when `root` holds a species file.
    public func exists(fileManager: FileManager = .default) -> Bool {
        fileManager.fileExists(atPath: speciesFile.path)
    }

    public enum Failure: Error, Sendable, Equatable {
        /// The folder already holds a catalogue, which creating one would overwrite.
        case alreadyACatalogue(String)
        case unwritable(String)
    }

    /// Makes an empty catalogue at `root`: no species, no photos, and its settings.
    @discardableResult
    public static func create(
        at root: URL,
        settings: CatalogueSettings,
        fileManager: FileManager = .default
    ) throws(Failure) -> CatalogueLayout {
        let layout = CatalogueLayout(root: root)
        guard !layout.exists(fileManager: fileManager) else {
            throw .alreadyACatalogue(layout.root.path(percentEncoded: false))
        }
        do {
            try fileManager.createDirectory(at: layout.photos, withIntermediateDirectories: true)
            try CatalogueFile.save([], to: layout.speciesFile)
            try settings.save(to: layout.settingsFile)
        } catch {
            throw .unwritable(String(describing: error))
        }
        return layout
    }
}
