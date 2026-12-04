import DesignLibrary
import SwiftUI

/// What the app is, how photo suggestions reach the phone, and the credits their two models'
/// licences require. Opened from the foot of the Safety tab.
struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: .medium) {
                Text(AboutCopy.summary)
                    .font(.body)

                VStack(alignment: .leading, spacing: .xSmall) {
                    Text(AboutCopy.photoSuggestionsHeading)
                        .font(.title3.weight(.bold))
                    Text(AboutCopy.photoSuggestionsOffline)
                        .font(.body)
                }

                ForEach(AboutCopy.modelCredits) { credit in
                    ModelCreditView(credit: credit)
                }
            }
            .padding(.all, .medium)
        }
        .navigationTitle(Text(AboutCopy.title))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ModelCreditView: View {
    let credit: AboutCopy.ModelCredit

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
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("about.credit.\(credit.id)")
    }
}

/// The About page's wording, pinned word for word by `AboutCopyTests`: the credits are what the
/// models' licences require, so a change to one is a change the tests should catch.
nonisolated enum AboutCopy {
    struct ModelCredit: Identifiable {
        let id: String
        let name: LocalizedStringResource
        let credit: LocalizedStringResource
        let url: String
    }

    static let title: LocalizedStringResource = "About ForageNZ"
    static let summary: LocalizedStringResource = "An offline field guide to wild food in Aotearoa — what's in season, how to identify it, and what will hurt you. It describes what to check; it does not identify anything for you."
    static let photoSuggestionsHeading: LocalizedStringResource = "Photo suggestions"
    static let photoSuggestionsOffline: LocalizedStringResource = "Photo suggestions use the two models below. They are downloaded once, the first time you use the feature, and then run on your phone without a signal. Your photos never leave your phone."

    static let modelCredits: [ModelCredit] = [
        ModelCredit(
            id: "bioclip2",
            name: "BioCLIP 2",
            credit: "Jianyang Gu, Samuel Stevens and others, Imageomics Institute (2025). MIT licence. Converted to Core ML with 8-bit weights.",
            url: "https://huggingface.co/imageomics/bioclip-2"
        ),
        ModelCredit(
            id: "waikato",
            name: "Aotearoa Species Classifier",
            credit: "University of Waikato, small 2023 model. Licensed under Creative Commons Attribution-NonCommercial 4.0 (CC BY-NC 4.0). Changed: converted to Core ML and limited to its plant, fungus and chromist classes. Built on the EfficientNetV2 checkpoint timm/tf_efficientnetv2_s.in21k (Apache License 2.0).",
            url: "https://github.com/Waikato/aotearoa-species-classifier"
        )
    ]
}
