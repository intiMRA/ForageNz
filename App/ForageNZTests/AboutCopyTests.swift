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

    @Test("The page says what happens to the reader's data")
    func privacyNote() {
        #expect(String(localized: AboutCopy.privacy) == "ForageNZ collects nothing about you. It has no accounts, no advertising and no tracking. Your lists and finds are kept on your phone and, if you use iCloud, in your own iCloud, where only you can read them. Your location is used on your phone to show where you are and what land you are on. It is not sent anywhere.")
    }

    @Test("The page says the app is free and non-commercial, which its licences depend on")
    func nonCommercialNote() {
        #expect(String(localized: AboutCopy.sources).hasPrefix("ForageNZ is free and non-commercial."))
    }

    @Test("Each source is credited with its licence", arguments: [
        ("flora", ["CC BY-NC-SA 4.0", "CC BY 3.0 NZ", "Manaaki Whenua – Landcare Research"]),
        ("wikipedia", ["CC BY-SA 4.0"]),
        ("nztcs", ["CC BY 4.0", "Department of Conservation"]),
        ("teara", ["CC BY-NC 3.0 NZ"]),
        ("inaturalist", ["CC0", "CC BY", "CC BY-NC", "resized"])
    ])
    func contentCredits(id: String, mentions: [String]) throws {
        let credit = try #require(AboutCopy.contentCredits.first { $0.id == id })
        let text = String(localized: credit.credit)
        for mention in mentions {
            #expect(text.contains(mention), "\(id) does not mention \(mention)")
        }
        #expect(URL(string: credit.url) != nil)
    }

    @Test("Each library is credited with its copyright holder and licence, and the MIT notice is carried in full")
    func softwareCredits() {
        let credits = Dictionary(uniqueKeysWithValues: AboutCopy.softwareCredits.map { ($0.id, String(localized: $0.credit)) })
        #expect(credits["pointfree"] == "Copyright © Point-Free, Inc. MIT licence, below.")
        #expect(credits["lottie"] == "Copyright © Airbnb, Inc. Apache License 2.0.")
        #expect(credits["swiftCollections"] == "Copyright © Apple Inc. and the Swift project authors. Apache License 2.0 with Runtime Library Exception.")
        #expect(credits["minilm"] == "By the sentence-transformers project. Apache License 2.0. Converted to Core ML with 8-bit weights; ranks search results by meaning.")
        #expect(AboutCopy.mitLicence.contains("The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software."))
        #expect(AboutCopy.mitLicence.contains("WITHOUT WARRANTY OF ANY KIND"))
    }

    @Test("The app carries a version and build number, and the page shows them")
    func version() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        #expect(version?.isEmpty == false)
        #expect(build?.isEmpty == false)
        #expect(AboutCopy.version(of: .main) == "Version \(version ?? "") (\(build ?? ""))")
    }
}
