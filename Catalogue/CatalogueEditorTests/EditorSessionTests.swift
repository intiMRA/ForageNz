import Foundation
import Testing

@testable import CatalogueEditor

/// Opening, creating and exporting catalogues, against throwaway folders on disk.
@Suite("Editor session")
@MainActor
struct EditorSessionTests {
    /// A temporary folder and a private defaults suite, both removed when the test ends.
    private final class Workspace {
        let root: URL
        let suiteName = "EditorSessionTests-\(UUID().uuidString)"
        let defaults: UserDefaults

        init() throws {
            root = URL.temporaryDirectory.appending(path: "session-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defaults = try #require(UserDefaults(suiteName: suiteName))
        }

        deinit {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suiteName)
        }

        func makeApp(named name: String = "ForageUK") throws -> URL {
            let folder = root.appending(path: "App")
            for path in ["\(name).xcodeproj", "\(name)/Catalogue"] {
                try FileManager.default.createDirectory(at: folder.appending(path: path), withIntermediateDirectories: true)
            }
            return folder
        }
    }

    private static let unitedKingdom = CatalogueSettings(
        name: "ForageUK",
        region: .init(name: "United Kingdom", inaturalistPlaceID: 6857)
    )

    @MainActor
    private func session(in workspace: Workspace) -> EditorSession {
        EditorSession(library: CatalogueLibrary(defaults: workspace.defaults), initial: nil)
    }

    @Test("With no catalogue the editor says so and edits nothing")
    func startsEmpty() throws {
        let workspace = try Workspace()
        let session = session(in: workspace)

        #expect(session.store.layout == nil)
        #expect(session.store.species.isEmpty)
        #expect(session.library.recents.isEmpty)
    }

    @Test("Creating a catalogue opens it with its own name and region, and remembers it")
    func createOpensAndRemembers() throws {
        let workspace = try Workspace()
        let session = session(in: workspace)
        let root = workspace.root.appending(path: "ForageUK")

        try session.create(at: root, settings: Self.unitedKingdom)

        #expect(session.store.status == .clean)
        #expect(session.store.displayName == "ForageUK")
        #expect(session.store.settings.region.name == "United Kingdom")
        #expect(session.library.recents.map(\.path) == [root.standardizedFileURL.path])
        #expect(CatalogueLibrary(defaults: workspace.defaults).lastOpened?.path == root.standardizedFileURL.path)
    }

    @Test("A species added to a new catalogue can be named by a lookalike straight away")
    func newSpeciesIsReferable() throws {
        let workspace = try Workspace()
        let session = session(in: workspace)
        try session.create(at: workspace.root.appending(path: "ForageUK"), settings: Self.unitedKingdom)
        let store = session.store

        let nettle = try store.addSpecies(commonName: "Nettle")
        let deadNettle = try store.addSpecies(commonName: "Dead nettle")
        let entry = try #require(store.species.first { $0.id == nettle })
        let card = Lookalike(name: "Dead nettle", risk: .unpalatable, howToTell: "No sting.", entry: deadNettle)
        store.update(entry.with(lookalikes: [card]))
        #expect(!store.blockingIssues(for: nettle).contains { $0.field == .lookalikes })

        store.delete(id: deadNettle)
        #expect(store.blockingIssues(for: nettle).contains { $0.label == "lookalikes[0]" }, "the card now opens nothing")
    }

    @Test("Opening a folder that holds no catalogue is refused and the open one stays")
    func openRefusesNonCatalogue() throws {
        let workspace = try Workspace()
        let session = session(in: workspace)
        try session.create(at: workspace.root.appending(path: "First"), settings: CatalogueSettings())
        let first = session.store

        #expect(throws: EditorSession.OpenFailure.self) { try session.open(root: workspace.root) }
        #expect(session.store === first)
    }

    @Test("Opening another catalogue replaces the store and moves it to the top of the recents")
    func openSwitches() throws {
        let workspace = try Workspace()
        let session = session(in: workspace)
        let first = workspace.root.appending(path: "First")
        let second = workspace.root.appending(path: "Second")
        try session.create(at: first, settings: CatalogueSettings())
        try session.create(at: second, settings: Self.unitedKingdom)

        try session.open(root: first)

        #expect(session.store.layout?.root.path == first.standardizedFileURL.path)
        #expect(session.library.recents.map(\.lastPathComponent) == ["First", "Second"])
    }

    @Test("Export needs an app, and a folder that is not one is refused when chosen")
    func exportNeedsAnApp() async throws {
        let workspace = try Workspace()
        let session = session(in: workspace)
        try session.create(at: workspace.root.appending(path: "ForageUK"), settings: Self.unitedKingdom)
        let store = session.store

        await #expect(throws: CatalogueStore.ExportFailure.noApp) { try await store.exportPlan() }
        #expect(throws: CatalogueStore.ExportFailure.self) { try store.setExportApp(workspace.root) }
        #expect(store.exportAppFolder == nil)
    }

    @Test("The chosen app is remembered in the catalogue's settings, relative when it is alongside")
    func exportAppIsRemembered() throws {
        let workspace = try Workspace()
        let session = session(in: workspace)
        let root = workspace.root.appending(path: "ForageUK")
        try session.create(at: root, settings: Self.unitedKingdom)
        let app = try workspace.makeApp()

        try session.store.setExportApp(app)
        try session.open(root: root)

        #expect(session.store.settings.exportApp == "../App")
        #expect(session.store.exportAppFolder?.path == app.standardizedFileURL.path)
    }

    @Test("Export is refused with unsaved changes and while an entry blocks")
    func exportGate() async throws {
        let workspace = try Workspace()
        let session = session(in: workspace)
        try session.create(at: workspace.root.appending(path: "ForageUK"), settings: Self.unitedKingdom)
        let store = session.store
        try store.setExportApp(try workspace.makeApp())

        _ = try store.addSpecies(commonName: "Nettle")
        await #expect(throws: CatalogueStore.ExportFailure.unsavedChanges) { try await store.exportPlan() }

        store.save()
        do {
            _ = try await store.exportPlan()
            Issue.record("a skeleton entry must block the export")
        } catch {
            guard case .blocked(let blockers) = error else {
                Issue.record("expected blockers, got \(error)")
                return
            }
            #expect(blockers.allSatisfy { $0.speciesID == "nettle" })
        }
    }

    @Test("Export writes the catalogue into the app and reports what it did")
    func exportWrites() async throws {
        let workspace = try Workspace()
        let session = session(in: workspace)
        try session.create(at: workspace.root.appending(path: "ForageUK"), settings: Self.unitedKingdom)
        let store = session.store
        let app = try workspace.makeApp()
        try store.setExportApp(app)
        let layout = try #require(store.layout)
        try Data([1]).write(to: layout.photos.appending(path: "nettle-1.heic"))

        let plan = try await store.exportPlan()
        #expect(plan.photosToCopy == ["nettle-1.heic"])
        try await store.export(plan)

        let exported = app.appending(path: "ForageUK/Catalogue")
        #expect(FileManager.default.fileExists(atPath: exported.appending(path: "species.json").path))
        #expect(FileManager.default.fileExists(atPath: exported.appending(path: "Photos/nettle-1.heic").path))
        #expect(FileManager.default.fileExists(atPath: exported.appending(path: "Model/Generated/SpeciesID.swift").path))
        #expect(store.status == .exported(plan.summary(dryRun: false)))
    }
}
