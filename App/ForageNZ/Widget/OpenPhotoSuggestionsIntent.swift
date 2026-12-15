import AppIntents
import Foundation

/// Opens the app on the camera for photo suggestions, from a Control Center or Lock Screen
/// control. In both the app and the widget targets, because an intent that opens the app runs there.
struct OpenPhotoSuggestionsIntent: AppIntent {
    static let title: LocalizedStringResource = "Photo suggestion"
    static let description = IntentDescription("Opens ForageNZ's camera to suggest what a plant might be.")
    static let openAppWhenRun = true

    enum OpenError: Error {
        case linkUnavailable
    }

    func perform() async throws -> some IntentResult & OpensIntent {
        guard let url = WidgetLink.photoSuggestions.url else { throw OpenError.linkUnavailable }
        return .result(opensIntent: OpenURLIntent(url))
    }
}
