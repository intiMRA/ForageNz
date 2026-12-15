import Foundation
import UIKit
import WidgetKit

nonisolated enum InSeasonSnapshotError: Error, Equatable {
    /// The App Group container is missing: the entitlement is not in this build.
    case containerUnavailable
    case writeFailed(description: String)
    /// The snapshot was written, but these thumbnails could not be made; the next update retries them.
    case thumbnailsMissing([String])
}

/// Keeps the widget's snapshot in step with the catalogue.
protocol InSeasonSnapshotStore: Sendable {
    func update(from species: [ForageSpecies]) async throws(InSeasonSnapshotError)
}

/// Writes the snapshot and its thumbnails into a container, and asks the widget to reload when
/// they change.
nonisolated struct InSeasonSnapshotWriter: InSeasonSnapshotStore {
    /// Large enough for the large widget's tiles at 3x, small enough that 300-odd stay a few MB.
    static let thumbnailPixelSize = 240
    private static let thumbnailQuality = 0.7

    let container: URL?
    /// JPEG data for a catalogue photo file name, or `nil` if it cannot be made.
    let thumbnailData: @Sendable (_ photoFileName: String) -> Data?
    let reloadTimelines: @Sendable () -> Void

    static let live = InSeasonSnapshotWriter(
        container: InSeasonSnapshot.containerURL,
        thumbnailData: { name in
            BundledPhoto.image(named: name, maxPixelSize: thumbnailPixelSize)?.jpegData(compressionQuality: thumbnailQuality)
        },
        reloadTimelines: { WidgetCenter.shared.reloadAllTimelines() }
    )

    /// The species the widget may show: ones somebody may eat, with a season to be in. A
    /// year-round species never "comes into season", and a do-not-eat one is no prompt to go
    /// looking.
    static func snapshot(of species: [ForageSpecies]) -> InSeasonSnapshot {
        InSeasonSnapshot(species: species.compactMap { entry in
            guard !entry.draft, entry.caution.isHarvestable, !entry.isYearRound, let id = entry.typedID else { return nil }
            return InSeasonSnapshot.Species(
                id: id,
                commonName: entry.commonName,
                caution: entry.caution,
                months: entry.months,
                thumbnail: entry.photos.first.map { thumbnailName(for: $0.fileName) }
            )
        })
    }

    /// Does nothing when the snapshot on disk matches and every thumbnail it names exists, so a
    /// normal launch costs one read.
    @concurrent
    func update(from species: [ForageSpecies]) async throws(InSeasonSnapshotError) {
        guard let container else { throw .containerUnavailable }
        let snapshot = Self.snapshot(of: species)
        let snapshotURL = container.appending(path: InSeasonSnapshot.fileName)
        let thumbnails = container.appending(path: InSeasonSnapshot.thumbnailDirectory, directoryHint: .isDirectory)
        let wanted = Set(snapshot.species.compactMap(\.thumbnail))

        if let existing = try? Data(contentsOf: snapshotURL),
           (try? JSONDecoder().decode(InSeasonSnapshot.self, from: existing)) == snapshot,
           missing(wanted, in: thumbnails).isEmpty {
            return
        }

        do {
            try FileManager.default.createDirectory(at: thumbnails, withIntermediateDirectories: true)
            try writeThumbnails(for: species, wanted: wanted, into: thumbnails)
            try JSONEncoder().encode(snapshot).write(to: snapshotURL, options: .atomic)
        } catch {
            throw .writeFailed(description: String(describing: error))
        }
        reloadTimelines()

        let stillMissing = missing(wanted, in: thumbnails)
        guard stillMissing.isEmpty else { throw .thumbnailsMissing(stillMissing.sorted()) }
    }

    private func missing(_ names: Set<String>, in directory: URL) -> Set<String> {
        names.filter { !FileManager.default.fileExists(atPath: directory.appending(path: $0).path()) }
    }

    private func writeThumbnails(for species: [ForageSpecies], wanted: Set<String>, into directory: URL) throws {
        for existing in try FileManager.default.contentsOfDirectory(atPath: directory.path()) where !wanted.contains(existing) {
            try FileManager.default.removeItem(at: directory.appending(path: existing))
        }
        for photo in species.compactMap(\.photos.first?.fileName) {
            let url = directory.appending(path: Self.thumbnailName(for: photo))
            guard wanted.contains(url.lastPathComponent),
                  !FileManager.default.fileExists(atPath: url.path()),
                  let data = thumbnailData(photo)
            else { continue }
            try data.write(to: url, options: .atomic)
        }
    }

    /// Named after the photo rather than the species, so a changed first photo gets a new file.
    private static func thumbnailName(for photoFileName: String) -> String {
        "\((photoFileName as NSString).deletingPathExtension).jpg"
    }
}
