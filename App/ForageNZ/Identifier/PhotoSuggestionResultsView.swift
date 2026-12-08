import DesignLibrary
import SwiftUI

/// "Possible matches", under a banner that cannot be dismissed or scrolled away. No scores, no
/// edibility, no best match: each row only opens a page to check.
struct PhotoSuggestionResultsView: View {
    let model: PhotoSuggestionsModel
    let onTryOtherPhotos: () -> Void
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            // The stack is only as wide as its text, and a scroll view centres that; the
            // spacer pushes it to the leading edge.
            HStack(spacing: .empty) {
                VStack(alignment: .leading, spacing: .medium) {
                    if model.showsPoisonBanner {
                        DangerLine(text: PhotoSuggestionCopy.poisonBanner, identifier: "photoSuggestion.poisonBanner")
                    }
                    if model.showsMushroomWarning {
                        DangerLine(text: PhotoSuggestionCopy.mushroomWarning, identifier: "photoSuggestion.mushroomWarning")
                    }
                    if !model.lookalikePairs.isEmpty {
                        lookalikePairs
                    }

                    if model.hasConfidentMatch {
                        section(PhotoSuggestionCopy.possibleMatches, rows: model.matches)
                    } else {
                        noConfidentMatch
                    }

                    if !model.dangers.isEmpty {
                        section(PhotoSuggestionCopy.possiblyPoisonous, rows: model.dangers)
                    }

                    Button(action: onTryOtherPhotos) {
                        Text("Try other photos")
                            .frame(minHeight: Layout.minimumTapHeight)
                            .contentShape(.rect)
                    }
                        .accessibilityIdentifier("photoSuggestion.tryAgain")
                }
                Spacer(minLength: .zero)
            }
            .padding(.all, .medium)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            fixedBanner
        }
        .navigationTitle(Text(model.hasConfidentMatch ? PhotoSuggestionCopy.possibleMatches : PhotoSuggestionCopy.noConfidentMatch))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var fixedBanner: some View {
        HStack(alignment: .top, spacing: .xxSmall) {
            CautionLevel.careRequired.image
                .icon(size: .small, color: CautionLevel.careRequired.color)
            Text(PhotoSuggestionCopy.resultsBanner)
                .font(.footnote)
                .bold()
        }
        .padding(.all, .xSmall)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("photoSuggestion.resultsBanner")
    }

    private var lookalikePairs: some View {
        VStack(alignment: .leading, spacing: .xxxSmall) {
            DangerLine(text: PhotoSuggestionCopy.lookalikePairWarning, identifier: "photoSuggestion.lookalikePairs")
            ForEach(model.lookalikePairs) { pair in
                Text("\(pair.first) and \(pair.second)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var noConfidentMatch: some View {
        VStack(alignment: .leading, spacing: .xSmall) {
            Text(PhotoSuggestionCopy.noConfidentMatch)
                .font(.headline)
            Text(PhotoSuggestionCopy.noConfidentMatchAdvice)
                .font(.callout)
                .foregroundStyle(.secondary)
            Button(action: onClose) {
                Text("Back to the guide")
                    .frame(minHeight: Layout.minimumTapHeight)
                    .contentShape(.rect)
            }
        }
        .accessibilityIdentifier("photoSuggestion.noMatch")
    }

    private func section(_ title: LocalizedStringResource, rows: [PhotoSuggestionRowModel]) -> some View {
        VStack(alignment: .leading, spacing: .xSmall) {
            Text(title)
                .font(.headline)
            ForEach(rows) { row in
                PhotoSuggestionRow(model: row)
            }
        }
    }
}

private struct DangerLine: View {
    let text: LocalizedStringResource
    let identifier: String

    var body: some View {
        HStack(alignment: .top, spacing: .xxSmall) {
            CautionLevel.doNotEat.image
                .icon(size: .small, color: CautionLevel.doNotEat.color)
            Text(text)
                .font(.footnote)
                .bold()
                .foregroundStyle(CautionLevel.doNotEat.color)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

private struct PhotoSuggestionRow: View {
    let model: PhotoSuggestionRowModel

    @Environment(\.router) private var router

    var body: some View {
        Button {
            router.push(.speciesFromPhoto(model.speciesID))
        } label: {
            SpeciesCard(background: model.caution.rowBackground) {
                SpeciesThumbnail(fileName: model.photoFileName)
                VStack(alignment: .leading, spacing: .xxSmall) {
                    SpeciesCardTitle(
                        commonName: model.commonName,
                        scientificName: model.scientificName,
                        accessibilityIdentifier: model.accessibilityIdentifier
                    )
                    if let danger = model.dangerBadge {
                        Badge(
                            image: danger.badgeIcon,
                            title: danger.shortLabel,
                            size: .small,
                            color: danger.tintColor,
                            forgroundColor: danger.badgeForeground
                        )
                    }
                    if model.isOutOfSeason {
                        Text(PhotoSuggestionCopy.outOfSeason)
                            .font(.footnote)
                            .italic()
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("\(model.accessibilityIdentifier).outOfSeason")
                    }
                    Spacer()
                }
                Spacer()
            }
        }
        .buttonStyle(.plain)
    }
}
