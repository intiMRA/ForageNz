import Foundation
import Testing

@testable import ForageNZ

@Suite("About page credits")
struct AboutCopyTests {
    /// The credits are what the two models' licences require; an edit to one fails here.
    @Test("Each model is credited with its makers, licence, changes and source")
    func pinnedCredits() {
        let credits = Dictionary(uniqueKeysWithValues: AboutCopy.modelCredits.map {
            ($0.id, (name: String(localized: $0.name), credit: String(localized: $0.credit), url: $0.url))
        })
        #expect(credits.count == 2)

        #expect(credits["bioclip2"]?.name == "BioCLIP 2")
        #expect(credits["bioclip2"]?.credit == "Jianyang Gu, Samuel Stevens and others, Imageomics Institute (2025). MIT licence. Converted to Core ML with 8-bit weights.")
        #expect(credits["bioclip2"]?.url == "https://huggingface.co/imageomics/bioclip-2")

        #expect(credits["waikato"]?.name == "Aotearoa Species Classifier")
        #expect(credits["waikato"]?.credit == "University of Waikato, small 2023 model. Licensed under Creative Commons Attribution-NonCommercial 4.0 (CC BY-NC 4.0). Changed: converted to Core ML and limited to its plant, fungus and chromist classes. Built on the EfficientNetV2 checkpoint timm/tf_efficientnetv2_s.in21k (Apache License 2.0).")
        #expect(credits["waikato"]?.url == "https://github.com/Waikato/aotearoa-species-classifier")
    }

    @Test("The page says the models download once and photos stay on the phone")
    func offlineNote() {
        #expect(String(localized: AboutCopy.photoSuggestionsOffline) == "Photo suggestions use the two models below. They are downloaded once, the first time you use the feature, and then run on your phone without a signal. Your photos never leave your phone.")
    }
}
