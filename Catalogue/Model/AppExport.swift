import Foundation

/// Copies a finished catalogue into an app: the only link between the two.
///
/// The app's species file is not a byte copy. The catalogue's `sources` hold citations and a
/// working log, and only the citations ship (see `PublicSources`). Nothing is written while any
/// entry has a blocking issue, because an app does not carry the validation rules itself.
public nonisolated enum AppExport {
    /// A blocking issue that stops the export.
    public struct Blocker: Sendable, Equatable, Identifiable {
        public let speciesID: String
        public let issue: ValidationIssue

        public var id: String { "\(speciesID)|\(issue.id)" }
        public var description: String { "\(speciesID) · \(issue.label): \(issue.message)" }
    }

    public enum Failure: Error, Sendable, Equatable {
        case blocked([Blocker])
        case unreadable(String)
        case unwritable(String)
    }

    /// What an export would change. Holds the bytes to write, so applying it writes exactly
    /// what was shown.
    public struct Plan: Sendable, Equatable {
        public let target: AppTarget
        /// `nil` when the app's file already matches.
        public let speciesFile: Data?
        /// `nil` when the app's file already matches.
        public let speciesID: Data?
        public let photosToCopy: [String]
        public let photosToDelete: [String]

        /// The data files that would change, relative to the app folder.
        public var changedFiles: [String] {
            var files: [String] = []
            if speciesFile != nil { files.append(target.relativePath(of: target.speciesFile)) }
            if speciesID != nil { files.append(target.relativePath(of: target.speciesIDFile)) }
            return files
        }

        public var changesNothing: Bool {
            changedFiles.isEmpty && photosToCopy.isEmpty && photosToDelete.isEmpty
        }

        public func summary(dryRun: Bool) -> String {
            let verb = dryRun ? "Would update" : "Updated"
            let files = changedFiles.isEmpty ? "no data files" : changedFiles.joined(separator: .commaSeparator)
            return "\(verb) \(target.name): \(files); photos added \(photosToCopy.count), removed \(photosToDelete.count)"
        }
    }

    /// Every blocking issue in the catalogue, drafts included, and every reference to an entry
    /// it does not have.
    public static func blockers(in species: [ForageSpecies]) -> [Blocker] {
        let dangling = CatalogueReferences.dangling(in: species)
        return species.flatMap { entry in
            (entry.blockingIssues + (dangling[entry.id] ?? [])).map { Blocker(speciesID: entry.id, issue: $0) }
        }
    }

    /// The catalogue as an app ships it: the same entries, their sources cut to citations and
    /// their photos carrying only the marks a person has confirmed.
    public static func publicCatalogue(_ species: [ForageSpecies]) throws(Failure) -> Data {
        do {
            let encoded = try CatalogueFile.encoder().encode(species.map(\.withReviewedMarksOnly))
            guard let entries = try JSONSerialization.jsonObject(with: encoded) as? [[String: Any]] else {
                throw Failure.unreadable("The catalogue did not encode as a list of entries.")
            }
            let cleaner = PublicSources()
            let data = try JSONSerialization.data(
                withJSONObject: entries.map(cleaner.publicEntry),
                options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            )
            return data + Data(String.newline.utf8)
        } catch let failure as Failure {
            throw failure
        } catch {
            throw .unreadable(String(describing: error))
        }
    }

    /// What exporting `species` from `layout` to `target` would change. Refused while anything
    /// blocks.
    public static func plan(
        species: [ForageSpecies],
        layout: CatalogueLayout,
        target: AppTarget,
        fileManager: FileManager = .default
    ) throws(Failure) -> Plan {
        let blockers = blockers(in: species)
        guard blockers.isEmpty else { throw .blocked(blockers) }

        let speciesFile = try publicCatalogue(species)
        let speciesID = Data(SpeciesIDGenerator.render(ids: species.map(\.id)).utf8)
        let wanted = try photoNames(in: layout.photos, fileManager: fileManager)
        let present = fileManager.fileExists(atPath: target.photos.path)
            ? try photoNames(in: target.photos, fileManager: fileManager)
            : []

        return Plan(
            target: target,
            speciesFile: try differs(speciesFile, from: target.speciesFile, fileManager: fileManager) ? speciesFile : nil,
            speciesID: try differs(speciesID, from: target.speciesIDFile, fileManager: fileManager) ? speciesID : nil,
            photosToCopy: wanted.sorted().filter { name in
                !present.contains(name) || !fileManager.contentsEqual(
                    atPath: layout.photos.appending(path: name).path,
                    andPath: target.photos.appending(path: name).path
                )
            },
            photosToDelete: present.subtracting(wanted).sorted()
        )
    }

    /// Writes what `plan` shows, reading photos from `layout`.
    public static func apply(
        _ plan: Plan,
        layout: CatalogueLayout,
        fileManager: FileManager = .default
    ) throws(Failure) {
        let target = plan.target
        do {
            if let data = plan.speciesFile {
                try data.write(to: target.speciesFile, options: .atomic)
            }
            if let data = plan.speciesID {
                try fileManager.createDirectory(
                    at: target.speciesIDFile.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try data.write(to: target.speciesIDFile, options: .atomic)
            }
            try fileManager.createDirectory(at: target.photos, withIntermediateDirectories: true)
            for name in plan.photosToCopy {
                let destination = target.photos.appending(path: name)
                if fileManager.fileExists(atPath: destination.path) {
                    try fileManager.removeItem(at: destination)
                }
                try fileManager.copyItem(at: layout.photos.appending(path: name), to: destination)
            }
            for name in plan.photosToDelete {
                try fileManager.removeItem(at: target.photos.appending(path: name))
            }
        } catch {
            throw .unwritable(String(describing: error))
        }
    }

    /// A missing file differs; one that is there but cannot be read is a failure, not a
    /// difference to overwrite.
    private static func differs(_ data: Data, from url: URL, fileManager: FileManager) throws(Failure) -> Bool {
        guard fileManager.fileExists(atPath: url.path) else { return true }
        do {
            return try Data(contentsOf: url) != data
        } catch {
            throw .unreadable(String(describing: error))
        }
    }

    /// The regular, visible files in `directory`: a photo folder's hidden files and subfolders
    /// are not photos.
    private static func photoNames(in directory: URL, fileManager: FileManager) throws(Failure) -> Set<String> {
        do {
            let urls = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
            return Set(try urls.filter { try $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true }
                .map(\.lastPathComponent))
        } catch {
            throw .unreadable(String(describing: error))
        }
    }
}
