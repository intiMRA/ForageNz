import Foundation

nonisolated enum WidgetLink: Equatable {
    case inSeason
    case species(SpeciesID)

    static let scheme = "forage"
    private static let inSeasonHost = "in-season"
    private static let speciesHost = "species"

    /// `forage://in-season` or `forage://species/<id>`. Optional because `URLComponents` is;
    /// every case builds a valid URL.
    var url: URL? {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .inSeason:
            components.host = Self.inSeasonHost
        case .species(let id):
            components.host = Self.speciesHost
            components.path = "/\(id.rawValue)"
        }
        return components.url
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme else { return nil }
        switch url.host() {
        case Self.inSeasonHost:
            self = .inSeason
        case Self.speciesHost:
            guard let id = SpeciesID(rawValue: url.lastPathComponent) else { return nil }
            self = .species(id)
        default:
            return nil
        }
    }
}
