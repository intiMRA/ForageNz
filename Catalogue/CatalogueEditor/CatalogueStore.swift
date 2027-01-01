import Foundation
import Observation

/// The catalogue being edited, plus where it came from and whether it still matches disk.
@Observable
@MainActor
final class CatalogueStore {
    enum Status: Equatable {
        case clean
        case edited(count: Int)
        case saved(at: Date)
        case merged(at: Date, fromDisk: [String], collisions: [String])
        /// The export's own summary of what it wrote.
        case exported(String)
        case failed(String)
    }

    private(set) var species: [ForageSpecies] = []
    private(set) var status: Status = .clean
    /// `nil` when no catalogue is open — the editor says so rather than silently editing
    /// nothing.
    let layout: CatalogueLayout?
    /// What the catalogue records about itself; the defaults until `load()` has read them.
    private(set) var settings = CatalogueSettings()

    var fileURL: URL? { layout?.speciesFile }

    /// Ids whose entry differs from what was loaded, so the sidebar can mark them.
    private(set) var editedIds: Set<String> = []
    /// Each entry's validation issues, kept in step with `species`; views read this instead of
    /// re-validating, and an edit revalidates only the entry it changed.
    private(set) var issuesById: [String: [ValidationIssue]] = [:]
    /// Photo files dropped from an entry since the last save. Deleted on save, not on
    /// removal: an unsaved catalogue must never point at a file that is already gone.
    private(set) var pendingPhotoDeletions: [SpeciesPhoto] = []
    /// Set when a save was refused because the file changed underneath us. The UI asks what to
    /// do; nothing is written until it answers.
    private(set) var diskChangedUnderneathUs = false
    /// The catalogue as it was last read or written — the common ancestor a merge works from,
    /// and the yardstick for "has this entry been edited".
    private var loaded: [String: ForageSpecies] = [:]
    /// The bytes of the file when this copy was read. `save()` refuses if disk no longer holds
    /// them, because a save writes the whole in-memory catalogue and would otherwise silently
    /// destroy every out-of-editor write — `catalogue-tool`, the Python tools, a git pull.
    /// Measured 2026-10-03: that is exactly how five bamboo entries and the Passiflora fill were
    /// lost, with no error shown and no copy left anywhere but a build product.
    ///
    /// Content, not the modification date. `URL.resourceValues` caches, so after an atomic write
    /// it keeps handing back the *replaced* file's date — measured 2026-10-06, and it fails in
    /// both directions: a stale match waves a real conflict through, and a cache that refreshes
    /// later invents one out of the editor's own save. Re-reading and comparing 1.2 MB costs
    /// about a millisecond, and it makes an identical rewrite the non-event it actually is.
    private var loadedContents: Data?

    private func contentsOnDisk() -> Data? {
        guard let fileURL else { return nil }
        return try? Data(contentsOf: fileURL)
    }

    init(layout: CatalogueLayout?) {
        self.layout = layout
    }

    var displayPath: String {
        layout?.root.path(percentEncoded: false) ?? "No catalogue open"
    }

    /// The catalogue's own name, or its folder's when it has not been given one.
    var displayName: String {
        layout.map(settings.displayName(for:)) ?? "No catalogue"
    }

    /// Where photos live, alongside the catalogue file.
    var photoDirectory: URL? { layout?.photos }

    /// Where the photo fetcher leaves candidates, which may not exist until it first runs.
    var stagingDirectory: URL? { layout?.staging }

    func load() {
        guard let layout else {
            status = .failed("No catalogue is open. Use File > Open Catalogue… or New Catalogue….")
            return
        }
        let fileURL = layout.speciesFile
        do {
            let loadedSpecies = try CatalogueFile.load(from: fileURL)
            species = loadedSpecies
            revalidateAll()
            loaded = Dictionary(uniqueKeysWithValues: loadedSpecies.map { ($0.id, $0) })
            editedIds = []
            pendingPhotoDeletions = []
            loadedContents = contentsOnDisk()
            diskChangedUnderneathUs = false
            status = .clean
        } catch {
            status = .failed(message(for: error, file: fileURL.lastPathComponent))
            return
        }
        do {
            settings = try CatalogueSettings.load(from: layout.settingsFile)
        } catch {
            status = .failed("\(CatalogueLayout.settingsFileName) could not be read, so the defaults are in use — \(error)")
        }
    }

    /// Writes only if disk still holds what was last read. A refusal is not a failure to recover
    /// from by retrying — it means someone else wrote the file, and the choice of whose version
    /// survives belongs to the person, not to whichever write happens to land last.
    func save() {
        guard let fileURL else { return }
        if let loadedContents, let current = contentsOnDisk(), current != loadedContents {
            diskChangedUnderneathUs = true
            status = .failed(
                "species.json changed on disk since the editor read it. Saving now would "
                + "overwrite that change. Save again and choose Merge to keep both sides, "
                + "Sync (⌘R) to take the disk version, or Overwrite to keep what is in the editor."
            )
            return
        }
        writeToDisk(fileURL)
    }

    /// Takes both sides: re-reads disk, merges it with the editor entry by entry, and writes the
    /// result. The answer to "something else wrote the catalogue" almost always is *both*, because
    /// the other writer and the person editing are hardly ever working on the same entry.
    ///
    /// Reports what it did rather than claiming a clean save — which entries came back from disk,
    /// and which ones both sides had changed (there, the editor's copy is kept; see
    /// `CatalogueMerge`). Refuses if disk has become unreadable: there is no merge to be had and
    /// the choice goes back to the person.
    func saveMergingDiskChanges() {
        guard let fileURL else { return }
        let onDisk: [ForageSpecies]
        do {
            onDisk = try CatalogueFile.load(from: fileURL)
        } catch {
            status = .failed(
                "Couldn't merge — \(message(for: error, file: fileURL.lastPathComponent)). "
                + "Overwrite keeps the editor's copy; Cancel leaves both files alone."
            )
            return
        }

        let outcome = CatalogueMerge.merge(base: loaded, disk: onDisk, editor: species)
        species = outcome.species
        revalidateAll()
        writeToDisk(fileURL)
        guard case .saved(let date) = status else { return }
        status = .merged(at: date, fromDisk: outcome.fromDisk, collisions: outcome.collisions)
    }

    /// Leaves both copies alone. The warning stays off until the next save attempt, so cancelling
    /// cannot be mistaken for the conflict having been resolved.
    func dismissDiskChangedWarning() {
        diskChangedUnderneathUs = false
    }

    /// Saves even though disk has moved — the deliberate "mine wins" path behind a confirmation.
    func saveOverwritingDiskChanges() {
        guard let fileURL else { return }
        writeToDisk(fileURL)
    }

    private func writeToDisk(_ fileURL: URL) {
        diskChangedUnderneathUs = false
        do {
            try CatalogueFile.save(species, to: fileURL)
        } catch {
            status = .failed(message(for: error, file: fileURL.lastPathComponent))
            return
        }
        loaded = Dictionary(uniqueKeysWithValues: species.map { ($0.id, $0) })
        editedIds = []
        loadedContents = contentsOnDisk()

        // The catalogue on disk no longer references these, so now they can go. A failure
        // here is reported, not swallowed: an orphan on disk fails the photo audit.
        //
        // Checked against what was actually written, not against what was scheduled: a merge can
        // bring back an entry — photos and all — that the editor had dropped, and deleting the
        // file then would leave the catalogue pointing at nothing.
        let stillReferenced = Set(species.flatMap { $0.photos.map(\.fileName) })
        var failures: [String] = []
        if let photoDirectory {
            for photo in pendingPhotoDeletions where !stillReferenced.contains(photo.fileName) {
                do {
                    try PhotoImporter.deleteFile(for: photo, in: photoDirectory)
                } catch {
                    failures.append(error.localizedDescription)
                }
            }
        }
        pendingPhotoDeletions = []
        status = failures.isEmpty ? .saved(at: .now) : .failed(failures.joined(separator: .newline))
    }

    // MARK: - Export

    enum ExportFailure: Error, Equatable {
        case noCatalogue
        case unsavedChanges
        /// The catalogue has not been told which app it exports to.
        case noApp
        case app(AppTarget.Failure)
        case blocked([AppExport.Blocker])
        case failed(String)

        var message: String {
            switch self {
            case .noCatalogue: "No catalogue is open."
            case .unsavedChanges: "Save the catalogue first: the export reads what is on disk."
            case .noApp: "Choose the app this catalogue exports to."
            case .app(let failure): failure.message
            case .blocked(let blockers): "\(blockers.count) blocking issue(s): nothing exported."
            case .failed(let detail): detail
            }
        }
    }

    /// The app folder the catalogue's settings name, whether or not it is still an app.
    var exportAppFolder: URL? {
        layout.flatMap(settings.exportAppURL(for:))
    }

    /// Records `folder` as the app this catalogue exports to. Refused unless it has an app's
    /// shape, so a wrong folder is caught when it is chosen and not at the next export.
    func setExportApp(_ folder: URL) throws(ExportFailure) {
        guard let layout else { throw .noCatalogue }
        do {
            _ = try AppTarget(folder: folder)
        } catch {
            throw .app(error)
        }
        var updated = settings
        updated.exportApp = CatalogueSettings.storedPath(forApp: folder, in: layout)
        do {
            try updated.save(to: layout.settingsFile)
        } catch {
            throw .failed("Couldn't write \(CatalogueLayout.settingsFileName) — \(error)")
        }
        settings = updated
    }

    /// What an export would change. Compares every photo by content, so it runs off the main
    /// actor.
    func exportPlan() async throws(ExportFailure) -> AppExport.Plan {
        guard let layout else { throw .noCatalogue }
        guard !hasUnsavedChanges else { throw .unsavedChanges }
        guard let folder = exportAppFolder else { throw .noApp }
        let target: AppTarget
        do {
            target = try AppTarget(folder: folder)
        } catch {
            throw .app(error)
        }

        let species = species
        let planned = await Task.detached { () -> Result<AppExport.Plan, AppExport.Failure> in
            do throws(AppExport.Failure) {
                return .success(try AppExport.plan(species: species, layout: layout, target: target))
            } catch {
                return .failure(error)
            }
        }.value
        return try unwrap(planned)
    }

    /// Writes `plan` into its app and reports what it did in `status`.
    func export(_ plan: AppExport.Plan) async throws(ExportFailure) {
        guard let layout else { throw .noCatalogue }
        let written = await Task.detached { () -> Result<Void, AppExport.Failure> in
            do throws(AppExport.Failure) {
                return .success(try AppExport.apply(plan, layout: layout))
            } catch {
                return .failure(error)
            }
        }.value
        try unwrap(written)
        status = .exported(plan.summary(dryRun: false))
    }

    /// The detached work hands back a `Result` because a task's own error is untyped; this
    /// turns it back into the typed failure the callers throw.
    private func unwrap<Value>(_ result: Result<Value, AppExport.Failure>) throws(ExportFailure) -> Value {
        switch result {
        case .success(let value): return value
        case .failure(.blocked(let blockers)): throw .blocked(blockers)
        case .failure(.unreadable(let detail)): throw .failed("Couldn't read the catalogue for export — \(detail)")
        case .failure(.unwritable(let detail)): throw .failed("Couldn't write into the app — \(detail)")
        }
    }

    enum AddFailure: Error, Equatable {
        case nameEmpty
        case duplicate(id: String)
    }

    /// Creates a skeleton entry from a common name and returns its id.
    ///
    /// Deliberately a skeleton, not a blank: caution defaults to `careRequired` so a new
    /// entry can never start out claiming to be safe, and the blocking issues on it act as
    /// the to-do list for filling it in.
    func addSpecies(commonName: String) throws(AddFailure) -> String {
        let trimmed = commonName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw .nameEmpty }

        let id = ForageSpecies.makeIdentifier(from: trimmed)
        guard !id.isEmpty else { throw .nameEmpty }
        guard !species.contains(where: { $0.id == id }) else { throw .duplicate(id: id) }

        let new = ForageSpecies(
            id: id,
            commonName: trimmed,
            scientificName: "",
            group: .greens,
            origin: .introduced,
            caution: .careRequired,
            summary: "",
            habitat: "",
            identification: "",
            edibleParts: "",
            preparation: ""
        )
        species.append(new)
        species.sort(by: ForageSpecies.displayOrder)
        revalidateAll()
        editedIds.insert(id)
        status = .edited(count: editedIds.count)
        return id
    }

    func delete(id: String) {
        guard let removed = species.first(where: { $0.id == id }) else { return }
        pendingPhotoDeletions.append(contentsOf: removed.photos)
        species.removeAll { $0.id == id }
        revalidateAll()
        editedIds.insert(id)
        status = .edited(count: editedIds.count)
    }

    /// How many entries would fail the build as they stand.
    var unpublishableCount: Int {
        species.count { !isPublishable($0.id) }
    }

    func issues(for id: String) -> [ValidationIssue] {
        issuesById[id] ?? []
    }

    func blockingIssues(for id: String) -> [ValidationIssue] {
        issues(for: id).filter { $0.severity == .blocking }
    }

    /// `true` when nothing about this entry would fail the build.
    func isPublishable(_ id: String) -> Bool {
        !issues(for: id).contains { $0.severity == .blocking }
    }

    /// Also the only way a reference to a deleted entry gets flagged, so adding and deleting
    /// call it too.
    private func revalidateAll() {
        let knownIDs = Set(species.map(\.id))
        issuesById = Dictionary(uniqueKeysWithValues: species.map { ($0.id, issues(of: $0, knownIDs: knownIDs)) })
    }

    private func issues(of entry: ForageSpecies, knownIDs: Set<String>) -> [ValidationIssue] {
        entry.validationIssues + CatalogueReferences.issues(for: entry, knownIDs: knownIDs)
    }

    func update(_ updated: ForageSpecies) {
        guard let index = species.firstIndex(where: { $0.id == updated.id }) else { return }
        species[index] = updated
        issuesById[updated.id] = issues(of: updated, knownIDs: Set(species.map(\.id)))

        if loaded[updated.id] == updated {
            editedIds.remove(updated.id)
        } else {
            editedIds.insert(updated.id)
        }
        status = editedIds.isEmpty ? .clean : .edited(count: editedIds.count)
    }

    /// Records that a photo's file should go when the catalogue is next saved.
    func schedulePhotoDeletion(_ photo: SpeciesPhoto) {
        pendingPhotoDeletions.append(photo)
    }

    var hasUnsavedChanges: Bool { !editedIds.isEmpty }

    /// Entries with no `sources`, worst-first — the queue this tool exists to empty.
    var unverified: [ForageSpecies] {
        species.filter { !$0.isVerified }.sorted { lhs, rhs in
            if lhs.reviewTier != rhs.reviewTier { return lhs.reviewTier < rhs.reviewTier }
            return ForageSpecies.displayOrder(lhs, rhs)
        }
    }

    private func message(for error: CatalogueFile.Failure, file name: String) -> String {
        switch error {
        case .unreadable(let detail): "Couldn't read \(name) — \(detail)"
        case .undecodable(let detail): "\(name) isn't valid catalogue JSON — \(detail)"
        case .unwritable(let detail): "Couldn't write \(name) — \(detail)"
        }
    }
}

/// Verification priority. Lethal claims first, because those are the entries where an
/// unchecked sentence can kill someone.
enum ReviewTier: Int, CaseIterable, Comparable {
    case lethalClaims
    case careRequired
    case straightforward

    var title: String {
        switch self {
        case .lethalClaims: "Lethal claims"
        case .careRequired: "Care required"
        case .straightforward: "Straightforward"
        }
    }

    static func < (lhs: ReviewTier, rhs: ReviewTier) -> Bool { lhs.rawValue < rhs.rawValue }
}

extension ForageSpecies {
    var reviewTier: ReviewTier {
        // Psychoactive entries sit in the top tier too. Not because the mushroom is lethal —
        // it is not — but because the claims on the page are legal ones, and the species they
        // are confused with kill.
        if caution == .doNotEat || caution == .psychoactive || hasDeadlyLookalikeAsEdible {
            return .lethalClaims
        }
        if caution == .careRequired { return .careRequired }
        return .straightforward
    }
}
