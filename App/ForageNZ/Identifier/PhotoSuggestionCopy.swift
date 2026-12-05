import Foundation

/// Every warning the photo suggestion screens show, in one place so the tests can pin each one
/// word for word (`docs/plans/plantnet.md`, "The rule this has to fit"). The owner reviews this
/// wording before the feature ships.
nonisolated enum PhotoSuggestionCopy {
    static let entryButton: LocalizedStringResource = "Suggest from a photo"

    // MARK: Warning page, shown every time

    static let warningTitle: LocalizedStringResource = "A photo is not an identification"
    static let warningPoints: [LocalizedStringResource] = [
        "Do not eat anything you are not 100% sure of. A suggestion only tells you which pages to check. If any doubt is left after the page's identification text and every lookalike, do not eat it.",
        "Deadly plants look like food in photos. Hemlock, tutu, foxglove, ongaonga and celery-leaved buttercup look like wild carrot, cow parsley, elderflower, docks, nettle and celery, and a photo can miss the feature that tells them apart.",
        "The suggestions were wrong in testing on real photos: hemlock was named as celery and as wild fennel, karaka as lilly pilly, and skirt webcap as tawaka. Even when both models agreed, about 1 list in 20 did not hold the right species.",
        "Mushrooms cannot be identified from a photo. Many deadly species look like edible ones — check spore print, gills, ring and volva on the page.",
        "Nothing leaves your phone. Photos are only read for their pixels; they are not saved or sent anywhere."
    ]
    static let warningAcknowledge: LocalizedStringResource = "I understand — this is not an identification"

    // MARK: Download

    static func downloadExplanation(size: String) -> LocalizedStringResource {
        "Photo suggestions need a one-time download of \(size). Wi-Fi is suggested. After that they work without a signal."
    }
    static let downloadExplanationSizeUnknown: LocalizedStringResource = "Photo suggestions need a one-time download. Wi-Fi is suggested. After that they work without a signal."

    // MARK: Photos

    static let photosInstruction: LocalizedStringResource = "Add 1 to 3 photos of the same plant or mushroom."

    // MARK: Results

    static let resultsBanner: LocalizedStringResource = "Not an identification. Check the page and every lookalike. Do not eat anything you are not 100% sure of."
    static let poisonBanner: LocalizedStringResource = "One possible match is poisonous. Do not eat this plant on a photo match."
    static let mushroomWarning: LocalizedStringResource = "Mushrooms cannot be identified from a photo. Many deadly species look like edible ones — check spore print, gills, ring and volva on the page."
    static let lookalikePairWarning: LocalizedStringResource = "A photo can't tell these apart."
    static let possibleMatches: LocalizedStringResource = "Possible matches"
    static let possiblyPoisonous: LocalizedStringResource = "Possibly poisonous"
    static let noConfidentMatch: LocalizedStringResource = "No confident match"
    static let noConfidentMatchAdvice: LocalizedStringResource = "Work through the identification text and lookalikes in the guide."
    static let outOfSeason: LocalizedStringResource = "Out of season"

    // MARK: Species page opened from a suggestion

    static let arrivedWithLookalikes: LocalizedStringResource = "You got here from a photo guess. Rule out every lookalike below."
    static let arrivedWithoutLookalikes: LocalizedStringResource = "You got here from a photo guess. Check everything on this page before you trust it."
}
