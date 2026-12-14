import DesignLibrary
import SwiftUI

/// `belowPhoto` is for cards that carry a little more than the listing — the map's find card
/// puts its date there. Lists leave it empty.
struct SpeciesRow<BelowPhoto: View>: View {
    /// The find card sits over the map with a delete button in its top trailing corner.
    enum Placement {
        case list
        case findCard
    }

    let model: ListingRowModel
    var placement: Placement = .list
    @ViewBuilder var belowPhoto: BelowPhoto

    var body: some View {
        SpeciesCard(background: model.caution.rowBackground) {
            leftView
            rightView
        }
    }

    var leftView: some View {
        VStack(alignment: .leading) {
            SpeciesThumbnail(fileName: model.photoFileName)
            belowPhoto
            Spacer()
            groupView
        }
    }
    
    var rightView: some View {
        VStack(alignment: .leading) {
            HStack(alignment: .top) {
                infoView
                Spacer()
                VStack(alignment: .trailing, spacing: .xxSmall) {
                    Badge(
                        image: model.caution.badgeIcon,
                        title: model.caution.shortLabel,
                        size: .small,
                        color: model.caution.tintColor,
                        forgroundColor: model.caution.badgeForeground
                    )
                    // Seen only in debug builds: `SpeciesStore` withholds drafts from a
                    // shipped build, so a shipped row is never unverified.
                    if model.isUnverified {
                        UnverifiedBadge()
                    }
                }
                // The find card's delete button is framed at `Layout.minimumTapHeight`.
                .padding(.top, placement == .findCard ? Layout.minimumTapHeight : .zero)
            }
            
            Spacer()
            
            switch placement {
            case .list:
                seasonAndHabitat(.grid)
            case .findCard:
                // Extra icon rows would make the card cover more of the map.
                ViewThatFits(in: .horizontal) {
                    seasonAndHabitat(.singleRow)
                    VStack(alignment: .leading, spacing: .xSmall) {
                        seasonView
                        // Trailing, where the row's habitats sit when they fit beside the season.
                        habitatView(.singleRow)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    seasonAndHabitat(.grid)
                }
            }
        }
    }

    private func seasonAndHabitat(_ arrangement: HabitatView.Arrangement) -> some View {
        HStack(alignment: .top) {
            seasonView
            Spacer()
            habitatView(arrangement)
        }
    }
    
    var groupView: some View {
        VStack(alignment: .leading, spacing: .xxxSmall) {
            Text("Group:")
                .bold()
                .font(.footnote)
            model.group.image
                .icon(size: .standard, color: .primary)
                .accessibilityLabel(Text(model.group.displayName))
        }

    }
    
    /// Nothing at all for an unclassified entry — an empty space where a line belongs reads
    /// as a missing value, so the label goes with the icons.
    @ViewBuilder
    func habitatView(_ arrangement: HabitatView.Arrangement) -> some View {
        if !model.habitats.isEmpty {
            VStack(alignment: .leading, spacing: .xxxSmall) {
                Text("Habitat:")
                    .bold()
                    .font(.footnote)
                HabitatView(
                    habitats: model.habitats,
                    layoutDirection: .rightToLeft,
                    arrangement: arrangement
                )
            }
        }
    }

    var seasonView: some View {
        VStack(alignment: .leading, spacing: .xxxSmall) {
            Text("Season:")
                .bold()
                .font(.footnote)
            Text(model.seasonDescription)
                .font(model.seasonDescription.contains(",") ? .caption2 : .footnote)
                .foregroundStyle(.secondary)
                .italic()
        }
    }
    
    var infoView: some View {
        VStack(alignment: .leading, spacing: .empty) {
            SpeciesCardTitle(
                commonName: model.commonName,
                scientificName: model.scientificName,
                accessibilityIdentifier: "speciesRow.\(model.speciesID.rawValue)"
            )

            Text(model.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .padding(.bottom, .medium)
        }
    }
}

extension SpeciesRow where BelowPhoto == EmptyView {
    init(model: ListingRowModel) {
        self.init(model: model, belowPhoto: { EmptyView() })
    }
}
