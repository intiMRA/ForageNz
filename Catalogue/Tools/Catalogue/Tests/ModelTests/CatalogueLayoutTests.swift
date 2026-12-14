import Foundation
import Testing

import ForageCatalogue

@Suite("Catalogue layout and settings")
struct CatalogueLayoutTests {
    private func temporaryFolder() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "layout-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @Test("A root and its species file describe the same catalogue")
    func rootAndSpeciesFileAgree() {
        let root = URL(fileURLWithPath: "/tmp/ForageUK")
        let fromRoot = CatalogueLayout(root: root)
        let fromFile = CatalogueLayout(speciesFile: fromRoot.speciesFile)

        #expect(fromFile.root.path == root.path)
        #expect(fromFile.photos.path == "/tmp/ForageUK/Data/Photos")
        #expect(fromFile.staging.path == "/tmp/ForageUK/.staged-photos")
        #expect(fromFile.settingsFile.path == "/tmp/ForageUK/catalogue.json")
    }

    @Test("Creating a catalogue writes an empty species file, a photo folder and its settings")
    func createScaffolds() throws {
        let root = try temporaryFolder().appending(path: "ForageUK")
        defer { try? FileManager.default.removeItem(at: root.deletingLastPathComponent()) }
        let settings = CatalogueSettings(
            name: "ForageUK",
            region: .init(name: "United Kingdom", inaturalistPlaceID: 6857)
        )

        let layout = try CatalogueLayout.create(at: root, settings: settings)

        #expect(try CatalogueFile.load(from: layout.speciesFile).isEmpty)
        #expect(FileManager.default.fileExists(atPath: layout.photos.path))
        #expect(try CatalogueSettings.load(from: layout.settingsFile) == settings)
    }

    @Test("Creating over an existing catalogue is refused")
    func createRefusesExisting() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try CatalogueLayout.create(at: root, settings: CatalogueSettings())

        #expect(throws: CatalogueLayout.Failure.self) {
            try CatalogueLayout.create(at: root, settings: CatalogueSettings())
        }
    }

    @Test("A catalogue with no settings file is New Zealand, named after its folder, with no export app")
    func missingSettingsDefault() throws {
        let root = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = CatalogueLayout(root: root)
        let settings = try CatalogueSettings.load(from: layout.settingsFile)

        #expect(settings.region == .newZealand)
        #expect(settings.displayName(for: layout) == root.lastPathComponent)
        #expect(settings.exportAppURL(for: layout) == nil)
    }

    @Test("An app beside the catalogue is stored relative, one elsewhere absolute")
    func exportAppPath() {
        let layout = CatalogueLayout(root: URL(fileURLWithPath: "/tmp/repo/Catalogue"))

        #expect(CatalogueSettings.storedPath(forApp: URL(fileURLWithPath: "/tmp/repo/App"), in: layout) == "../App")
        #expect(CatalogueSettings.storedPath(forApp: URL(fileURLWithPath: "/elsewhere/App"), in: layout) == "/elsewhere/App")

        let settings = CatalogueSettings(exportApp: "../App")
        #expect(settings.exportAppURL(for: layout)?.standardizedFileURL.path == "/tmp/repo/App")
    }
}
