import DesignLibrary
import SwiftUI

/// The full-page warning that opens every run. There is no way past it but the button, and
/// no "don't show again".
struct PhotoSuggestionWarningView: View {
    let onAcknowledge: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: .medium) {
                HStack(alignment: .top, spacing: .xSmall) {
                    CautionLevel.doNotEat.image
                        .icon(size: .standard, color: CautionLevel.doNotEat.color)
                    Text(PhotoSuggestionCopy.warningTitle)
                        .font(.title2.weight(.bold))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("photoSuggestion.warningTitle")

                ForEach(PhotoSuggestionCopy.warningPoints.indices, id: \.self) { index in
                    HStack(alignment: .top, spacing: .xSmall) {
                        Text(String.bullet)
                            .accessibilityHidden(true)
                        Text(PhotoSuggestionCopy.warningPoints[index])
                    }
                    .font(.body)
                }

                Button(action: onAcknowledge) {
                    Text(PhotoSuggestionCopy.warningAcknowledge)
                        .frame(maxWidth: .infinity, minHeight: Layout.minimumTapHeight)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("photoSuggestion.acknowledge")
            }
            .padding(.all, .medium)
        }
        .navigationTitle(Text(PhotoSuggestionCopy.entryButton))
        .navigationBarTitleDisplayMode(.inline)
    }
}
