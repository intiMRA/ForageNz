import DesignLibrary
import SwiftUI

/// What the app is, what it does with the reader's data, how photo suggestions reach the phone,
/// and the credits its sources' and libraries' licences require. Opened from the foot of the
/// Safety tab.
struct AboutView: View {
    var body: some View {
        ScrollView {
            // The stack is only as wide as its longest line, and a scroll view centres that;
            // the spacer pushes it to the leading edge on a screen wider than the text.
            HStack(spacing: .empty) {
                VStack(alignment: .leading, spacing: .medium) {
                    Text(AboutCopy.summary)
                        .font(.body)

                    section(AboutCopy.privacyHeading, text: AboutCopy.privacy)

                    section(AboutCopy.photoSuggestionsHeading, text: AboutCopy.photoSuggestionsOffline)
                    credits(AboutCopy.modelCredits)

                    section(AboutCopy.sourcesHeading, text: AboutCopy.sources)
                    credits(AboutCopy.contentCredits)

                    section(AboutCopy.softwareHeading, text: AboutCopy.software)
                    credits(AboutCopy.softwareCredits)
                    Text(AboutCopy.mitLicence)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("about.mitLicence")

                    if let version = AboutCopy.version(of: .main) {
                        Text(version)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("about.version")
                    }
                }
                Spacer(minLength: .zero)
            }
            .padding(.all, .medium)
        }
        .navigationTitle(Text(AboutCopy.title))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ heading: LocalizedStringResource, text: LocalizedStringResource) -> some View {
        VStack(alignment: .leading, spacing: .xSmall) {
            Text(heading)
                .font(.title3.weight(.bold))
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.body)
        }
    }

    private func credits(_ credits: [AboutCopy.Credit]) -> some View {
        ForEach(credits) { credit in
            CreditView(credit: credit)
        }
    }
}

private struct CreditView: View {
    let credit: AboutCopy.Credit

    var body: some View {
        VStack(alignment: .leading, spacing: .xxSmall) {
            Text(credit.name)
                .font(.headline)
            Text(credit.credit)
                .font(.callout)
                .foregroundStyle(.secondary)
            if let url = URL(string: credit.url) {
                Link(destination: url) {
                    Text(credit.url)
                        .font(.callout)
                        .frame(minHeight: Layout.minimumTapHeight, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("about.credit.\(credit.id)")
    }
}

/// The About page's wording, pinned word for word by `AboutCopyTests`: the credits are what the
/// licences of the models, sources and libraries require, so a change to one is a change the
/// tests should catch.
nonisolated enum AboutCopy {
    struct Credit: Identifiable {
        let id: String
        let name: LocalizedStringResource
        let credit: LocalizedStringResource
        let url: String
    }

    static let title: LocalizedStringResource = "About ForageNZ"
    static let summary: LocalizedStringResource = "An offline field guide to wild food in Aotearoa — what's in season, how to identify it, and what will hurt you. It describes what to check; it does not identify anything for you."
    static let photoSuggestionsHeading: LocalizedStringResource = "Photo suggestions"
    static let photoSuggestionsOffline: LocalizedStringResource = "Photo suggestions use the two models below. They are downloaded once, the first time you use the feature, and then run on your phone without a signal. Your photos never leave your phone."

    static let modelCredits: [Credit] = [
        Credit(
            id: "bioclip2",
            name: "BioCLIP 2",
            credit: "Jianyang Gu, Samuel Stevens and others, Imageomics Institute (2025). MIT licence. Converted to Core ML with 8-bit weights.",
            url: "https://huggingface.co/imageomics/bioclip-2"
        ),
        Credit(
            id: "waikato",
            name: "Aotearoa Species Classifier",
            credit: "University of Waikato, small 2023 model. Licensed under Creative Commons Attribution-NonCommercial 4.0 (CC BY-NC 4.0). Changed: converted to Core ML and limited to its plant, fungus and chromist classes. Built on the EfficientNetV2 checkpoint timm/tf_efficientnetv2_s.in21k (Apache License 2.0).",
            url: "https://github.com/Waikato/aotearoa-species-classifier"
        )
    ]

    static let privacyHeading: LocalizedStringResource = "Privacy"
    static let privacy: LocalizedStringResource = "ForageNZ collects nothing about you. It has no accounts, no advertising and no tracking. Your lists and finds are kept on your phone and, if you use iCloud, in your own iCloud, where only you can read them. Your location is used on your phone to show where you are and what land you are on. It is not sent anywhere."

    static let sourcesHeading: LocalizedStringResource = "Sources and licences"
    static let sources: LocalizedStringResource = "ForageNZ is free and non-commercial. Some of its text and photos, and one of its models, are licensed for non-commercial use only. Each species page lists where its text comes from under Sources, with any changes made to it, and each photo names its photographer and licence."

    static let contentCredits: [Credit] = [
        Credit(
            id: "flora",
            name: "Flora of New Zealand",
            credit: "Manaaki Whenua – Landcare Research. Text from the Flora of New Zealand Series is used under Creative Commons Attribution-NonCommercial-ShareAlike 4.0 (CC BY-NC-SA 4.0), and text adapted from it stays under that licence. Text from Flora of New Zealand Online is used under Creative Commons Attribution 3.0 New Zealand (CC BY 3.0 NZ).",
            url: "https://floraseries.landcareresearch.co.nz"
        ),
        Credit(
            id: "wikipedia",
            name: "Wikipedia",
            credit: "Wikipedia contributors. Text is used under Creative Commons Attribution-ShareAlike 4.0 (CC BY-SA 4.0), and text adapted from it stays under that licence.",
            url: "https://en.wikipedia.org"
        ),
        Credit(
            id: "nztcs",
            name: "New Zealand Threat Classification System",
            credit: "Department of Conservation. Conservation status and origin, used under Creative Commons Attribution 4.0 (CC BY 4.0).",
            url: "https://nztcs.org.nz"
        ),
        Credit(
            id: "teara",
            name: "Te Ara – the Encyclopedia of New Zealand",
            credit: "Manatū Taonga Ministry for Culture and Heritage. Used under Creative Commons Attribution-NonCommercial 3.0 New Zealand (CC BY-NC 3.0 NZ).",
            url: "https://teara.govt.nz"
        ),
        Credit(
            id: "inaturalist",
            name: "iNaturalist photos",
            credit: "Photos are by iNaturalist observers, used under the licence each observer chose: public domain (CC0), Creative Commons Attribution (CC BY) or Attribution-NonCommercial (CC BY-NC). Photos are resized and re-encoded.",
            url: "https://inaturalist.nz"
        )
    ]

    static let softwareHeading: LocalizedStringResource = "Software"
    static let software: LocalizedStringResource = "ForageNZ is built with these open-source libraries."

    static let softwareCredits: [Credit] = [
        Credit(
            id: "pointfree",
            name: "Dependencies, SwiftUI Navigation and supporting libraries",
            credit: "Copyright © Point-Free, Inc. MIT licence, below.",
            url: "https://github.com/pointfreeco"
        ),
        Credit(
            id: "lottie",
            name: "Lottie",
            credit: "Copyright © Airbnb, Inc. Apache License 2.0.",
            url: "https://www.apache.org/licenses/LICENSE-2.0"
        ),
        Credit(
            id: "swiftCollections",
            name: "Swift Collections",
            credit: "Copyright © Apple Inc. and the Swift project authors. Apache License 2.0 with Runtime Library Exception.",
            url: "https://github.com/apple/swift-collections"
        ),
        Credit(
            id: "minilm",
            name: "all-MiniLM-L6-v2",
            credit: "By the sentence-transformers project. Apache License 2.0. Converted to Core ML with 8-bit weights; ranks search results by meaning.",
            url: "https://huggingface.co/sentence-transformers/all-MiniLM-L6-v2"
        )
    ]

    /// The MIT licence's own words, which it requires to travel with the software. Not for
    /// translation: the notice is a legal text.
    static let mitLicence = """
        MIT License. Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions: The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
        """

    /// "Version 1.0 (1)", or nil when the bundle carries no version.
    static func version(of bundle: Bundle) -> String? {
        guard let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        else { return nil }
        return String(localized: "Version \(version) (\(build))")
    }
}
