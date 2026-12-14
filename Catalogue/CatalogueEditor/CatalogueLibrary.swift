import Foundation
import Observation

/// The catalogues this editor has opened, most recent first, kept between launches.
@Observable
@MainActor
final class CatalogueLibrary {
    private static let recentsKey = "recentCatalogueRoots"
    private static let limit = 8

    private let defaults: UserDefaults
    private(set) var recents: [URL]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        recents = (defaults.stringArray(forKey: Self.recentsKey) ?? [])
            .map { URL(fileURLWithPath: $0) }
            .filter { CatalogueLayout(root: $0).exists() }
    }

    var lastOpened: URL? { recents.first }

    func record(_ root: URL) {
        let root = root.standardizedFileURL
        recents = Array(([root] + recents.filter { $0.path != root.path }).prefix(Self.limit))
        defaults.set(recents.map(\.path), forKey: Self.recentsKey)
    }
}
