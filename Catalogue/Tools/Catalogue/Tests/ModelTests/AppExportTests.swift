import Foundation
import Testing

import ForageCatalogue

@Suite("Export to an app")
struct AppExportTests {
    /// A catalogue and an app in a temporary folder, removed when the test ends.
    private final class Workspace {
        let root: URL
        let layout: CatalogueLayout
        let appFolder: URL

        init() throws {
            root = URL.temporaryDirectory.appending(path: "export-\(UUID().uuidString)")
            layout = try CatalogueLayout.create(at: root.appending(path: "Catalogue"), settings: CatalogueSettings())
            appFolder = root.appending(path: "App")
            try FileManager.default.createDirectory(
                at: appFolder.appending(path: "ForageUK.xcodeproj"),
                withIntermediateDirectories: true
            )
            try FileManager.default.createDirectory(
                at: appFolder.appending(path: "ForageUK/Catalogue"),
                withIntermediateDirectories: true
            )
        }

        deinit { try? FileManager.default.removeItem(at: root) }

        func writePhoto(_ name: String, _ contents: String, in directory: URL) throws {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(contents.utf8).write(to: directory.appending(path: name))
        }
    }

    /// Two shipped entries that reference no other entry, so they stand as a catalogue alone.
    private func publishableEntries() throws -> [ForageSpecies] {
        let url = try #require(CatalogueLocator.search(from: URL(fileURLWithPath: #filePath)))
        let entries = try CatalogueFile.load(from: url)
            .filter { $0.isPublishable && $0.lookalikes.isEmpty && $0.associations.isEmpty }
            .prefix(2)
        try #require(entries.count == 2)
        return Array(entries)
    }

    private var draft: ForageSpecies {
        ForageSpecies(
            id: "unfinished", commonName: "Unfinished", scientificName: "", group: .greens, origin: .introduced,
            caution: .careRequired, summary: "", habitat: "", identification: "", edibleParts: "", preparation: ""
        )
    }

    @Test("An app is a folder with one Xcode project and its Catalogue folder")
    func targetShape() throws {
        let workspace = try Workspace()
        let target = try AppTarget(folder: workspace.appFolder)

        #expect(target.name == "ForageUK")
        #expect(target.speciesFile.path.hasSuffix("App/ForageUK/Catalogue/species.json"))
        #expect(target.speciesIDFile.path.hasSuffix("App/ForageUK/Catalogue/Model/Generated/SpeciesID.swift"))
    }

    @Test("A folder that is not an app is refused, naming what is missing")
    func notAnAppRefused() throws {
        let workspace = try Workspace()

        #expect(throws: AppTarget.Failure.noProject(workspace.layout.root.path)) {
            try AppTarget(folder: workspace.layout.root)
        }
        try FileManager.default.removeItem(at: workspace.appFolder.appending(path: "ForageUK/Catalogue"))
        #expect(throws: AppTarget.Failure.noCatalogueFolder("ForageUK/Catalogue")) {
            try AppTarget(folder: workspace.appFolder)
        }
        try FileManager.default.createDirectory(
            at: workspace.appFolder.appending(path: "Other.xcodeproj"),
            withIntermediateDirectories: true
        )
        #expect(throws: AppTarget.Failure.severalProjects(["ForageUK.xcodeproj", "Other.xcodeproj"])) {
            try AppTarget(folder: workspace.appFolder)
        }
    }

    @Test("Nothing is exported while any entry blocks, drafts included")
    func blockedExportWritesNothing() throws {
        let workspace = try Workspace()
        let target = try AppTarget(folder: workspace.appFolder)
        let species = try publishableEntries() + [draft]

        #expect(throws: AppExport.Failure.self) {
            try AppExport.plan(species: species, layout: workspace.layout, target: target)
        }
        #expect(AppExport.blockers(in: species).allSatisfy { $0.speciesID == "unfinished" })
        #expect(!FileManager.default.fileExists(atPath: target.speciesFile.path))
    }

    @Test("A reference to an entry the catalogue lacks blocks the export")
    func danglingReferenceBlocks() throws {
        var entries = try publishableEntries()
        entries[0] = entries[0].with(lookalikes: [
            Lookalike(name: "Ghost", risk: .toxic, howToTell: "Look closely.", entry: "ghost")
        ])
        #expect(AppExport.blockers(in: entries).map(\.issue.label).contains("lookalikes[0]"))
    }

    @Test("Export writes the species file, the enum and the photos, and deletes dropped photos")
    func exportWritesEverything() throws {
        let workspace = try Workspace()
        let target = try AppTarget(folder: workspace.appFolder)
        let species = try publishableEntries()
        try workspace.writePhoto("kept.heic", "same", in: workspace.layout.photos)
        try workspace.writePhoto("changed.heic", "new", in: workspace.layout.photos)
        try workspace.writePhoto("added.heic", "added", in: workspace.layout.photos)
        try workspace.writePhoto(".DS_Store", "hidden", in: workspace.layout.photos)
        try workspace.writePhoto("kept.heic", "same", in: target.photos)
        try workspace.writePhoto("changed.heic", "old", in: target.photos)
        try workspace.writePhoto("dropped.heic", "gone", in: target.photos)

        let plan = try AppExport.plan(species: species, layout: workspace.layout, target: target)
        #expect(plan.photosToCopy == ["added.heic", "changed.heic"])
        #expect(plan.photosToDelete == ["dropped.heic"])
        #expect(plan.changedFiles == ["ForageUK/Catalogue/species.json", "ForageUK/Catalogue/Model/Generated/SpeciesID.swift"])
        #expect(!FileManager.default.fileExists(atPath: target.speciesFile.path), "planning writes nothing")

        try AppExport.apply(plan, layout: workspace.layout)

        #expect(try Data(contentsOf: target.speciesFile) == AppExport.publicCatalogue(species))
        #expect(try String(contentsOf: target.speciesIDFile, encoding: .utf8) == SpeciesIDGenerator.render(ids: species.map(\.id)))
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.photos.path).sorted() == ["added.heic", "changed.heic", "kept.heic"])
        #expect(try String(contentsOf: target.photos.appending(path: "changed.heic"), encoding: .utf8) == "new")

        let again = try AppExport.plan(species: species, layout: workspace.layout, target: target)
        #expect(again.changesNothing, "an export of an unchanged catalogue rewrites nothing")
        #expect(again.summary(dryRun: true) == "Would update ForageUK: no data files; photos added 0, removed 0")
    }

    @Test("The app's copy carries citations and not the working log")
    func appCopyHasNoWorkingLog() throws {
        let entry = try #require(publishableEntries().first)
        let logged = entry.with(sources: entry.sources + ["Sweep 01/11/2026: checked on the owner's word"])
        let exported = try AppExport.publicCatalogue([logged])
        let text = try #require(String(data: exported, encoding: .utf8))

        #expect(!text.contains("owner's word"))
        #expect(text.hasSuffix("\n"))
    }
}
