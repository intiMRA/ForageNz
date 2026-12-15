import Foundation

/// What the in-season widget shows. The app writes it into the App Group container it shares
/// with the widget, which cannot load the full catalogue within a widget's memory budget.
nonisolated struct InSeasonSnapshot: Codable, Equatable, Sendable {
    struct Species: Codable, Equatable, Sendable, Identifiable {
        let id: SpeciesID
        let commonName: String
        let caution: CautionLevel
        let months: [ForageMonth]
        /// The thumbnail's file name in `InSeasonSnapshot.thumbnailDirectory`; `nil` without a photo.
        let thumbnail: String?
    }

    let species: [Species]

    static let appGroup = "group.nz.co.intialbuquerque.ForageNZ"
    static let fileName = "in-season.json"
    static let thumbnailDirectory = "InSeasonThumbnails"

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    /// The species to show in `month`, in catalogue order.
    func inSeason(_ month: ForageMonth) -> [Species] {
        species.filter { $0.months.contains(month) }
    }

    /// `count` of the month's species, starting further along the list each day so the widget
    /// does not show the same few all month.
    func featured(in month: ForageMonth, day: Int, count: Int) -> [Species] {
        let candidates = inSeason(month)
        guard !candidates.isEmpty else { return [] }
        let start = (day * count) % candidates.count
        return (0..<min(count, candidates.count)).map { candidates[(start + $0) % candidates.count] }
    }
}
