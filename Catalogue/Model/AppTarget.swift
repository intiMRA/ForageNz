import Foundation

/// An app the catalogue can be exported to.
///
/// An app has ForageNZ's shape: its folder holds one `<Name>.xcodeproj` and a `<Name>/Catalogue`
/// folder, where the app keeps its copy of the species file, the photos and the generated
/// `SpeciesID` enum.
public nonisolated struct AppTarget: Sendable, Equatable {
    public enum Failure: Error, Sendable, Equatable {
        case notAFolder(String)
        case noProject(String)
        case severalProjects([String])
        /// The project is there but the folder the catalogue goes into is not.
        case noCatalogueFolder(String)

        public var message: String {
            switch self {
            case .notAFolder(let path): "\(path) is not a folder."
            case .noProject(let path): "\(path) does not look like an app: it holds no .xcodeproj."
            case .severalProjects(let names):
                "The folder holds more than one Xcode project (\(names.joined(separator: .commaSeparator))); an app has one."
            case .noCatalogueFolder(let path): "The app has no \(path) folder for the catalogue to go into."
            }
        }
    }

    private static let projectExtension = "xcodeproj"
    private static let catalogueDirectoryName = "Catalogue"
    /// Where the app keeps the generated enum, inside its catalogue folder.
    private static let speciesIDPath = "Model/Generated/SpeciesID.swift"

    public let folder: URL
    /// The project's name, which is also the name of its source folder.
    public let name: String

    public init(folder: URL, fileManager: FileManager = .default) throws(Failure) {
        let folder = folder.standardizedFileURL
        let names: [String]
        do {
            names = try fileManager.contentsOfDirectory(atPath: folder.path)
        } catch {
            throw .notAFolder(folder.path)
        }
        let projects = names.filter { ($0 as NSString).pathExtension == Self.projectExtension }.sorted()
        guard let project = projects.first else { throw .noProject(folder.path) }
        guard projects.count == 1 else { throw .severalProjects(projects) }

        self.folder = folder
        name = (project as NSString).deletingPathExtension

        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: catalogueFolder.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw .noCatalogueFolder("\(name)/\(Self.catalogueDirectoryName)")
        }
    }

    public var catalogueFolder: URL { folder.appending(path: name).appending(path: Self.catalogueDirectoryName) }
    public var speciesFile: URL { catalogueFolder.appending(path: CatalogueLayout.speciesFileName) }
    public var photos: URL { catalogueFolder.appending(path: CataloguePhotos.directoryName) }
    public var speciesIDFile: URL { catalogueFolder.appending(path: Self.speciesIDPath) }

    /// `url` as the summary names it: relative to the app folder.
    func relativePath(of url: URL) -> String {
        String(url.path.dropFirst(folder.path.count + 1))
    }
}
