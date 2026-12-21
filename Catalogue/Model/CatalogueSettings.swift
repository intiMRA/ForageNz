import Foundation

/// What a catalogue records about itself in `catalogue.json`: its name, the region its photos
/// come from, and the app it exports to.
public nonisolated struct CatalogueSettings: Codable, Sendable, Equatable {
    /// The region whose iNaturalist observations supply the catalogue's photos.
    public struct Region: Codable, Sendable, Equatable {
        public var name: String
        public var inaturalistPlaceID: Int

        public init(name: String, inaturalistPlaceID: Int) {
            self.name = name
            self.inaturalistPlaceID = inaturalistPlaceID
        }

        public static let newZealand = Region(name: "New Zealand", inaturalistPlaceID: 6803)
    }

    public var name: String?
    public var region: Region
    /// The app folder to export to: relative to the catalogue root, or absolute.
    public var exportApp: String?

    public init(name: String? = nil, region: Region = .newZealand, exportApp: String? = nil) {
        self.name = name
        self.region = region
        self.exportApp = exportApp
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        region = try container.decodeIfPresent(Region.self, forKey: .region) ?? .newZealand
        exportApp = try container.decodeIfPresent(String.self, forKey: .exportApp)
    }

    private static let pathSeparator = "/"
    private static let sameFolder = "."
    private static let parentFolder = ".."

    public enum Failure: Error, Sendable, Equatable {
        case undecodable(String)
        case unwritable(String)
    }

    /// The settings at `url`, or the defaults when the catalogue has no settings file.
    public static func load(from url: URL, fileManager: FileManager = .default) throws(Failure) -> CatalogueSettings {
        guard fileManager.fileExists(atPath: url.path) else { return CatalogueSettings() }
        do {
            return try JSONDecoder().decode(CatalogueSettings.self, from: Data(contentsOf: url))
        } catch {
            throw .undecodable(String(describing: error))
        }
    }

    public func save(to url: URL) throws(Failure) {
        do {
            let data = try CatalogueFile.encoder().encode(self)
            try (data + Data(String.newline.utf8)).write(to: url, options: .atomic)
        } catch {
            throw .unwritable(String(describing: error))
        }
    }

    /// The name to show for the catalogue at `layout`: its own, or its folder's.
    public func displayName(for layout: CatalogueLayout) -> String {
        if let name, !name.isEmpty { return name }
        return layout.root.lastPathComponent
    }

    /// The export app's folder, resolved against the catalogue root.
    public func exportAppURL(for layout: CatalogueLayout) -> URL? {
        guard let exportApp, !exportApp.isEmpty else { return nil }
        if exportApp.hasPrefix(Self.pathSeparator) { return URL(fileURLWithPath: exportApp).standardizedFileURL }
        return layout.root.appending(path: exportApp).standardizedFileURL
    }

    /// `app` as stored in the settings: relative when it sits beside or under the catalogue's
    /// parent folder, so the setting survives the repo being cloned elsewhere.
    public static func storedPath(forApp app: URL, in layout: CatalogueLayout) -> String {
        let appPath = app.standardizedFileURL.pathComponents
        let rootPath = layout.root.pathComponents
        let parent = Array(rootPath.dropLast())
        if appPath.starts(with: rootPath) {
            let rest = appPath.dropFirst(rootPath.count)
            return rest.isEmpty ? Self.sameFolder : rest.joined(separator: Self.pathSeparator)
        }
        if appPath.starts(with: parent) {
            return ([Self.parentFolder] + appPath.dropFirst(parent.count)).joined(separator: Self.pathSeparator)
        }
        return app.standardizedFileURL.path(percentEncoded: false)
    }
}
