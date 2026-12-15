import Foundation
import Testing

@testable import ForageNZ

private func makeSpecies(
    _ id: SpeciesID,
    caution: CautionLevel = .straightforward,
    months: [ForageMonth] = [.december],
    photo: String? = nil,
    draft: Bool = false
) -> ForageSpecies {
    ForageSpecies(
        id: id.rawValue, commonName: id.rawValue.capitalized, scientificName: "Testus \(id.rawValue)",
        group: .fruit, origin: .introduced, caution: caution, months: months,
        summary: "A test.", habitat: "Somewhere.", identification: "Distinct.",
        edibleParts: "Fruit.", preparation: "Raw.",
        photos: [SpeciesPhoto(fileName: photo ?? "\(id.rawValue)-1.heic", caption: "Fruit.", credit: "Someone")],
        draft: draft
    )
}

/// Counts reloads and records which photos were asked for, so a test can tell a write from a skip.
private final class WriterProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var _reloads = 0
    private var _requested: [String] = []
    var reloads: Int { lock.withLock { _reloads } }
    var requested: [String] { lock.withLock { _requested } }

    func writer(container: URL?, failing: Set<String> = []) -> InSeasonSnapshotWriter {
        InSeasonSnapshotWriter(
            container: container,
            thumbnailData: { [self] name in
                lock.withLock { _requested.append(name) }
                return failing.contains(name) ? nil : Data(name.utf8)
            },
            reloadTimelines: { [self] in lock.withLock { _reloads += 1 } }
        )
    }
}

private func temporaryContainer() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "InSeasonWidgetTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func thumbnails(in container: URL) throws -> Set<String> {
    Set(try FileManager.default.contentsOfDirectory(atPath: container.appending(path: InSeasonSnapshot.thumbnailDirectory).path()))
}

@Suite("In-season widget")
struct InSeasonWidgetTests {
    @Test("The snapshot leaves out drafts, year-round species and anything nobody eats")
    func snapshotFilters() {
        let snapshot = InSeasonSnapshotWriter.snapshot(of: [
            makeSpecies(.blackberry),
            makeSpecies(.hemlock, caution: .doNotEat),
            makeSpecies(.dandelion, months: []),
            makeSpecies(.apricot, draft: true),
            makeSpecies(.elderflower, caution: .careRequired)
        ])
        #expect(snapshot.species.map(\.id) == [.blackberry, .elderflower])
        #expect(snapshot.species.map(\.thumbnail) == ["blackberry-1.jpg", "elderflower-1.jpg"])
    }

    @Test("Only species in the month are offered, and the start moves on each day")
    func featuredRotates() {
        let snapshot = InSeasonSnapshotWriter.snapshot(of: [
            makeSpecies(.blackberry), makeSpecies(.elderflower), makeSpecies(.apricot), makeSpecies(.nettle, months: [.june])
        ])
        #expect(snapshot.inSeason(.december).map(\.id) == [.blackberry, .elderflower, .apricot])
        #expect(snapshot.featured(in: .december, day: 0, count: 1).map(\.id) == [.blackberry])
        #expect(snapshot.featured(in: .december, day: 1, count: 1).map(\.id) == [.elderflower])
        #expect(snapshot.featured(in: .december, day: 1, count: 6).map(\.id) == [.blackberry, .elderflower, .apricot])
        #expect(snapshot.featured(in: .march, day: 0, count: 3).isEmpty)
    }

    @Test("A first update writes the snapshot and thumbnails and reloads; an unchanged one does nothing")
    func writesOnceThenSkips() async throws {
        let container = try temporaryContainer()
        defer { try? FileManager.default.removeItem(at: container) }
        let probe = WriterProbe()
        let species = [makeSpecies(.blackberry), makeSpecies(.elderflower)]

        try await probe.writer(container: container).update(from: species)
        #expect(try thumbnails(in: container) == ["blackberry-1.jpg", "elderflower-1.jpg"])
        let written = try Data(contentsOf: container.appending(path: InSeasonSnapshot.fileName))
        #expect(try JSONDecoder().decode(InSeasonSnapshot.self, from: written) == InSeasonSnapshotWriter.snapshot(of: species))
        #expect(probe.reloads == 1)

        try await probe.writer(container: container).update(from: species)
        #expect(probe.reloads == 1)
        #expect(probe.requested.count == 2)
    }

    @Test("A species that leaves the snapshot loses its thumbnail")
    func prunesThumbnails() async throws {
        let container = try temporaryContainer()
        defer { try? FileManager.default.removeItem(at: container) }
        let probe = WriterProbe()
        try await probe.writer(container: container).update(from: [makeSpecies(.blackberry), makeSpecies(.elderflower)])
        try await probe.writer(container: container).update(from: [makeSpecies(.blackberry)])
        #expect(try thumbnails(in: container) == ["blackberry-1.jpg"])
        #expect(probe.reloads == 2)
    }

    @Test("A thumbnail that cannot be made is reported, and retried on the next update")
    func missingThumbnailIsRetried() async throws {
        let container = try temporaryContainer()
        defer { try? FileManager.default.removeItem(at: container) }
        let probe = WriterProbe()
        let species = [makeSpecies(.blackberry), makeSpecies(.elderflower)]

        await #expect(throws: InSeasonSnapshotError.thumbnailsMissing(["elderflower-1.jpg"])) {
            try await probe.writer(container: container, failing: ["elderflower-1.heic"]).update(from: species)
        }
        try await probe.writer(container: container).update(from: species)
        #expect(try thumbnails(in: container) == ["blackberry-1.jpg", "elderflower-1.jpg"])
    }

    @Test("Without the App Group container the update says so")
    func noContainer() async {
        await #expect(throws: InSeasonSnapshotError.containerUnavailable) {
            try await WriterProbe().writer(container: nil).update(from: [makeSpecies(.blackberry)])
        }
    }

    @Test("A widget link survives the trip through its URL, and other URLs are not widget links")
    func linksRoundTrip() throws {
        for link in [WidgetLink.inSeason, .species(.hemlock)] {
            #expect(WidgetLink(url: try #require(link.url)) == link)
        }
        #expect(WidgetLink(url: try #require(URL(string: "forage://species/not-a-species"))) == nil)
        #expect(WidgetLink(url: try #require(URL(string: "https://example.org/species/hemlock"))) == nil)
    }
}
