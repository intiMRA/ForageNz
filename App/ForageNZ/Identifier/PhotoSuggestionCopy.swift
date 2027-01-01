import Foundation

/// Every warning the photo suggestion screens show, in one place so the tests can pin each one
/// word for word (`docs/plans/plantnet.md`, "The rule this has to fit"). The owner reviews this
/// wording before the feature ships.
nonisolated enum PhotoSuggestionCopy {
    static let entryButton: LocalizedStringResource = "Suggest from a photo"

    // MARK: Warning page, shown every time

    static let warningTitle: LocalizedStringResource = "A photo is not an identification"
    static let warningPoints: [LocalizedStringResource] = [
        "Do not eat anything you are not 100% sure of. A suggestion only tells you which pages to check. If in doubt, do not eat it.",
        "Suggestions can be wrong, and the real species may not be in the list.",
        "Mushrooms cannot be identified from a photo. Many deadly species look like edible ones — check spore print, gills, ring and volva on the page.",
        "Nothing leaves your phone. Photos are only read for their pixels; they are not saved or sent anywhere. It runs on your phone, not on the internet, so no connection is needed once the models are downloaded."
    ]
    static let warningAcknowledge: LocalizedStringResource = "I understand — this is not an identification"

    // MARK: Download

    static func downloadExplanation(size: String) -> LocalizedStringResource {
        "Photo suggestions need a one-time download of \(size). Wi-Fi is suggested. After that they work without a signal."
    }
    /// The download is a foreground session: leaving the app can stop it, and it resumes from its resume data.
    static let downloadKeepOpen: LocalizedStringResource = "Keep ForageNZ open until it finishes. If you leave the app the download can stop; Try again carries on from where it stopped."
    static let downloadExplanationSizeUnknown: LocalizedStringResource = "Photo suggestions need a one-time download. Wi-Fi is suggested. After that they work without a signal."

    // MARK: Photos

    static let cameraOff: LocalizedStringResource = "Turn on camera access for ForageNZ in Settings to take a photo, or choose photos from your library."

    static let cameraRestricted: LocalizedStringResource = "The camera is restricted on this device. Choose photos from your library instead."

    static let photosInstruction: LocalizedStringResource = "Add 1 to 3 photos of the same plant or mushroom."

    // MARK: Results

    static let resultsBanner: LocalizedStringResource = "Not an identification. Do not eat anything you are not 100% sure of."
    static let poisonBanner: LocalizedStringResource = "One possible match is poisonous. Do not eat it on a photo match."
    static let mushroomWarning: LocalizedStringResource = "Mushrooms cannot be identified from a photo. Many deadly species look like edible ones — check spore print, gills, ring and volva on the page."
    static let lookalikePairWarning: LocalizedStringResource = "A photo can't tell these apart."
    static let possibleMatches: LocalizedStringResource = "Possible matches"
    static let possiblyPoisonous: LocalizedStringResource = "Possibly poisonous"
    static let noConfidentMatch: LocalizedStringResource = "No confident match"
    static let noConfidentMatchAdvice: LocalizedStringResource = "Work through the identification text and lookalikes in the guide."
    static let outOfSeason: LocalizedStringResource = "Out of season"

    // MARK: Species page opened from a suggestion

    static let arrivedWithLookalikes: LocalizedStringResource = "You got here from a photo guess. It could be one of the lookalikes."
    static let arrivedWithoutLookalikes: LocalizedStringResource = "You got here from a photo guess. Check everything on this page before you trust it."
}
