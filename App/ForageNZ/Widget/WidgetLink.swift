import Foundation

/// Where a tap on the photo-suggestion widget or control opens the app.
nonisolated enum WidgetLink: Equatable {
    case photoSuggestions

    static let scheme = "forage"
    private static let photoSuggestionsHost = "photo"

    /// `forage://photo`. Optional because `URLComponents` is; it always builds.
    var url: URL? {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .photoSuggestions:
            components.host = Self.photoSuggestionsHost
        }
        return components.url
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme, url.host() == Self.photoSuggestionsHost else { return nil }
        self = .photoSuggestions
    }
}
