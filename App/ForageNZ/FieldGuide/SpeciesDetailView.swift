import DesignLibrary
import SwiftUI

struct SpeciesDetailView: View {
    let model: InfoPageModel
    /// Opened from a photo suggestion: a banner at the top says the page was reached from a
    /// photo guess and could be one of the lookalikes. The sections keep their usual order.
    var arrivedFromPhoto = false

    private var species: ForageSpecies { model.species }
    
    @State private var sheet: Sheet?
    @Environment(\.router) private var router
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: .medium) {
                header

                if arrivedFromPhoto {
                    photoGuessBanner
                }

                beforeYouEat

                description
                
                habitat

                growsWith
                
                howToFindIt
                
                if species.caution != .doNotEat {
                    edibleParts
                    preparation
                }
                
                safety

                lookALike
                
                recipes

                otherUses
                
                ethics
                
                disclaimer
                
                sources
            }
            .padding(.all, .medium)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(species.commonName)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $sheet) { presented in
            NavigationStack {
                switch presented {
                case .recipes:
                    RecipeView(recipies: model.species.recipes)
                case .useRecipes(_, let recipes):
                    RecipeView(recipies: recipes)
                case .partners:
                    AssociationListView(speciesName: species.commonName, cards: model.associationCards)
                case .checklist(let checklist):
                    ChecklistView(model: checklist)
                }
            }
        }
        .toolbar {
            if let id = model.species.typedID {
                HStack(spacing: .xxxSmall) {
                    AddToMapButton(speciesID: id)
                    AddToListMenu(speciesID: id, hasCircleBackground: false)
                }
            }
        }
    }
    
    private var header: some View {
        VStack(alignment: .leading, spacing: .empty) {
            Text(species.commonName)
                .font(.largeTitle.weight(.bold))
                .padding(.bottom, .xSmall)
            
            if let maoriName = species.maoriName {
                Text(maoriName)
                    .font(.title3)
                    .bold()
                    .padding(.bottom, .xxxSmall)
            }
            
            Text(species.scientificName)
                .font(.body)
                .accessibilityIdentifier("speciesDetail.scientificName")
                .italic()
                .foregroundStyle(.secondary)
                .padding(.bottom, .xxSmall)
            
            HStack(spacing: .xSmall) {
                Badge(
                    image: species.caution.badgeIcon,
                    title: species.caution.displayName,
                    size: .small,
                    color: species.caution.tintColor,
                    forgroundColor: species.caution.badgeForeground
                )
                
                Badge(image: .tinted(species.group.image), title: species.group.displayName, size: .small)
                
                Badge(image: .tinted(species.origin.image), title: species.origin.displayName, size: .small)
            }
            .padding(.bottom, .xSmall)

            // Seen only in debug builds, which can show drafts: `SpeciesStore` withholds them
            // from a shipped build, so a shipped page is never a draft. On its own line rather than
            // in the row above, which already carries three badges and has no room to wrap.
            if species.draft {
                UnverifiedBadge()
                .padding(.bottom, .xSmall)
            }
            
            if !species.photos.isEmpty || species.moreImagesURL != nil {
                SpeciesPhotoStrip(photos: model.identificationPhotos, moreImagesURL: species.moreImagesURL)
                    .padding(.bottom, .xSmall)
            }
            season
        }
    }
    
    private var season: some View {
        SectionHeader(image: Image(.calendar), title: "Season", subTitle: species.seasonDescription)
    }
    
    private var description: some View {
        textSection(
            image: Image(systemName: "pencil.and.list.clipboard"),
            title: "Description",
            text: species.summary.text
        )
    }
    
    /// Not a `textSection`: the classification icons sit between the header and the prose.
    /// The header is drawn here rather than inside `HabitatView` so it survives an entry with
    /// no classified habitats — `HabitatView` renders nothing at all in that case, which would
    /// otherwise leave this section's prose with no title.
    private var habitat: some View {
        VStack(alignment: .leading, spacing: .xxxSmall) {
            SectionHeader(image: Image(.mapSearch), title: "Habitat")
            HabitatView(habitats: species.habitats, layoutDirection: .leftToRight, includeName: true)
            Text(species.habitat.text)
                .font(.callout)
        }
    }
    
    private var howToFindIt: some View {
        textSection(image: Image(.search), title: "How to find it", text: species.identification.text)
    }

    @ViewBuilder
    private var edibleParts: some View {
        if !species.edibleParts.isBlank {
            VStack(alignment: .leading, spacing: .empty) {
                textSection(image: Image(.forkKnife), title: "Edible parts", text: species.edibleParts.text)
                PartPhotoStrip(
                    photos: model.ediblePartPhotos,
                    hasLookalikes: !species.lookalikes.isEmpty,
                    identifierPrefix: "ediblePart"
                )
            }
        }
    }

    @ViewBuilder
    private var preparation: some View {
        if !species.preparation.isBlank {
            textSection(image: Image(.pot), title: "Preparation", text: species.preparation.text)
        }
    }
    
    /// The banners and the warnings list.
    ///
    /// A section of its own, and not — as it was — the top half of `lookALike`. Nested there
    /// it inherited that section's gate, so an entry with warnings and no lookalike card drew
    /// none of them: 26 shipped entries, including `karaka`, whose four do-not-eat warnings
    /// rendered nowhere, and `liberty-cap`, whose Class A statement did the same. A warning
    /// that depends on the entry happening to have a lookalike is not a warning.
    @ViewBuilder
    private var safety: some View {
        if showsSafety {
            VStack(alignment: .leading, spacing: .empty) {
                SectionHeader(image: Image(.outlineExclamation), title: "Safety")
                    .padding(.bottom, .xSmall)

                VStack(alignment: .leading, spacing: .xxSmall) {
                    ForEach(species.warnings, id: \.self) { warning in
                        // The styling is set once on the row: `font`, `italic` and
                        // `foregroundStyle` are inherited by both `Text`s.
                        HStack(alignment: .top, spacing: .xSmall) {
                            Text(String.bullet)
                                .accessibilityHidden(true)

                            Text(AttributedString(linkingSpeciesIn: warning))
                        }
                        .font(.footnote)
                        .italic()
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(.bottom, .xxSmall)
                .environment(\.openURL, OpenURLAction { url in
                    guard url.scheme == SpeciesLink.scheme else { return .systemAction }
                    guard let id = SpeciesLink.speciesID(from: url) else { return .discarded }
                    router.push(.species(id), dropStack: true)
                    return .handled
                })
                
                if species.caution == .doNotEat {
                    doNotEatBanner
                        .padding(.bottom, .xxxSmall)
                }
                else if species.caution == .psychoactive {
                    psychoactiveBanner
                        .padding(.bottom, .xxxSmall)
                }
                else if species.caution == .notFood {
                    notFoodBanner
                        .padding(.bottom, .xxxSmall)
                }
                else if species.hasDeadlyLookalikeAsEdible {
                    deadlyLookalikeBanner
                        .padding(.bottom, .xxxSmall)
                }
            }
        }
    }

    /// Shown for anything with a warning to give, and for the two caution levels whose banner
    /// is the warning — a `doNotEat` or `psychoactive` entry says something the reader needs
    /// even when nobody has written a `warnings` line for it yet.
    private var showsSafety: Bool {
        !species.warnings.isEmpty
            || species.caution == .doNotEat
            || species.caution == .psychoactive
            || species.caution == .notFood
            || species.hasDeadlyLookalikeAsEdible
    }

    @ViewBuilder
    private var lookALike: some View {
        if !species.lookalikes.isEmpty {
            VStack(alignment: .leading, spacing: .empty) {
                SectionHeader(image: Image(.outlineQuestion), title: "Lookalikes")
                    .padding(.bottom, .xSmall)

                cardStrip(model.lookalikeCards) { LookalikeCardView(model: $0) }
            }
        }
    }

    /// Living partners this species needs — the tree a fungus fruits under, the fungi under a
    /// tree. Placed after Habitat because a partner is the best clue to where to look.
    @ViewBuilder
    private var growsWith: some View {
        if !model.associationCards.isEmpty {
            VStack(alignment: .leading, spacing: .empty) {
                SectionHeader(image: Image(systemName: "tree"), title: "Grows with")
                    .padding(.bottom, .xSmall)

                cardStrip(model.associationStripCards) { AssociationCardView(model: $0) }

                if model.hasMoreAssociations {
                    Button {
                        sheet = .partners
                    } label: {
                        HStack(spacing: .xxSmall) {
                            Image(systemName: "apple.meditate")
                                .icon(size: .small, color: .accent)
                                .accessibilityHidden(true)
                            Text("More symbiosis partners · \(model.associationCards.count) in all")
                            Spacer()
                            Image(.chevronRight)
                                .icon(size: .small, color: .accent)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: Layout.minimumTapHeight)
                        .contentShape(.rect)
                    }
                    .accessibilityIdentifier("speciesDetail.morePartners")
                }
            }
            .accessibilityIdentifier("speciesDetail.growsWith")
        }
    }

    /// A paged horizontal row of cards, each a little narrower than the page so the next one
    /// peeks in and shows there is more.
    private func cardStrip<Card: Identifiable, CardView: View>(
        _ cards: [Card],
        @ViewBuilder card: @escaping (Card) -> CardView
    ) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: .xSmall) {
                ForEach(cards) { model in
                    card(model)
                        .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in
                            width - CommonPadding.xSmall.rawValue
                        }
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
    }
    
    @ViewBuilder
    private var beforeYouEat: some View {
        if let checklist = model.checklist {
            Button {
                sheet = .checklist(checklist)
            } label: {
                HStack(spacing: .xxSmall) {
                    Image(.clipboardListOutline)
                        .icon(size: .small, color: .accent)
                        .accessibilityHidden(true)
                    Text("Before you eat: ^[\(checklist.itemCount) check](inflect: true)")
                    Spacer()
                    Image(.chevronRight)
                        .icon(size: .small, color: .accent)
                        .accessibilityHidden(true)
                }
                // No minimum tap height here, unlike the links further down: between the season
                // and the description it would open a gap twice the page's section spacing.
                .contentShape(.rect)
            }
            .accessibilityIdentifier("speciesDetail.checklist")
        }
    }

    @ViewBuilder
    private var recipes: some View {
        if !species.recipes.isEmpty {
            Button {
                sheet = .recipes
            } label: {
                HStack(spacing: .xxSmall) {
                    Image(.chefHat)
                        .icon(size: .small, color: .accent)
                        .accessibilityHidden(true)
                    Text("How can I cook it? \(model.species.recipes.count) recipes")
                    Spacer()
                    Image(.chevronRight)
                        .icon(size: .small, color: .accent)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: Layout.minimumTapHeight)
                .contentShape(.rect)
            }
        }
    }
    
    /// Fibre, dye, craft and cosmetics (`docs/plans/useful-plants.md`). Shown on every caution
    /// level: a plant nobody may eat can still be worth gathering for dye, and each use's own
    /// warnings say what handling it asks of you.
    @ViewBuilder
    private var otherUses: some View {
        if !species.uses.isEmpty {
            VStack(alignment: .leading, spacing: .small) {
                SectionHeader(image: Image(.basket2), title: "Other uses")

                ForEach(Array(species.uses.enumerated()), id: \.offset) { index, use in
                    useView(use, index: index)
                }
            }
        }
    }

    private func useView(_ use: SpeciesUse, index: Int) -> some View {
        VStack(alignment: .leading, spacing: .xSmall) {
            SectionHeader(
                image: use.kind.image,
                title: use.kind.displayName,
                subTitle: use.months.seasonDescription,
                alignment: .top
            )

            Text(use.parts.text)
                .font(.callout)
            PartPhotoStrip(
                photos: model.partPhotos(for: use),
                hasLookalikes: !species.lookalikes.isEmpty,
                identifierPrefix: "usePart.\(use.kind.rawValue)"
            )
            Text(use.method.text)
                .font(.callout)

            ForEach(use.warnings, id: \.self) { warning in
                HStack(alignment: .top, spacing: .xSmall) {
                    Image(.outlineExclamation)
                        .icon(size: .small, color: .primary)
                        .accessibilityHidden(true)
                    Text(warning)
                }
                .font(.footnote)
                .italic()
                .foregroundStyle(.secondary)
            }

            if !use.recipes.isEmpty {
                Button {
                    sheet = .useRecipes(index: index, recipes: use.recipes)
                } label: {
                    HStack(spacing: .xxSmall) {
                        use.kind.image
                            .icon(size: .small, color: .accent)
                            .accessibilityHidden(true)
                        Text("How can I make it? \(use.recipes.count) recipes")
                        Spacer()
                        Image(.chevronRight)
                            .icon(size: .small, color: .accent)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: Layout.minimumTapHeight)
                    .contentShape(.rect)
                }
                .accessibilityIdentifier("speciesDetail.useRecipes.\(index)")
            }
        }
        // The link's tap height leaves room below it; a use without one gets the same room,
        // so the next use (or section) starts the same distance down either way.
        .padding(.bottom, use.recipes.isEmpty ? .small : .empty)
    }

    @ViewBuilder
    private var ethics: some View {
        if species.harvestEthics != nil {
            textSection(
                image: Image(systemName: "hands.sparkles"),
                title: "Harvesting & tikanga",
                text: species.harvestEthics?.text ?? ""
            )
        }
    }
    
    @ViewBuilder
    private var sources: some View {
        
        VStack(alignment: .leading, spacing: .xxxSmall) {
            SectionHeader(image: Image(systemName: "book.closed"), title: "Sources")
            if species.isVerified {
                ForEach(species.sources, id: \.self) { source in
                    Text(AttributedString(linkingWebAddressesIn: source))
                        .font(.caption)
                        .italic()
                        .foregroundStyle(.secondary)
                }
            }
            else {
                HStack(alignment: .top, spacing: .xxSmall) {
                    CautionLevel.careRequired.image
                        .icon(size: .small, color: CautionLevel.careRequired.color)
                        .accessibilityHidden(true)
                    Text("This entry has not been verified against a published field guide. Treat it as a starting point for your own identification, not an authority.")
                        .font(.caption)
                        .italic()
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
    
    /// A titled section whose body is one block of catalogue prose. Five of the page's
    /// sections are exactly this and differ only in their icon, title and field.
    private func textSection(image: Image, title: LocalizedStringResource, text: String) -> some View {
        VStack(alignment: .leading, spacing: .xxxSmall) {
            SectionHeader(image: image, title: title)
            Text(text)
                .font(.callout)
        }
    }

    private var doNotEatBanner: some View {
        HStack(alignment: .top, spacing: .xxSmall) {
            CautionLevel.doNotEat.image
                .icon(size: .small, color: CautionLevel.doNotEat.color)
                .accessibilityHidden(true)
            // An entry with a use is not only here to be avoided (Antarctic beech, owner 07/12/2026).
            Text(species.uses.isEmpty
                 ? "Do not eat, this entry is here so you can recognise this species and avoid it."
                 : "Do not eat. This entry is here so you can recognise this species, and for its other uses below.")
                .font(.footnote)
                .italic()
                .bold()
                .foregroundStyle(.secondary)
        }
    }
    
    /// The plain fact a not-food page needs: it is here for its other uses, not as food. Drawn
    /// like the do-not-eat banner, in the not-food badge's colour.
    private var notFoodBanner: some View {
        HStack(alignment: .top, spacing: .xxSmall) {
            CautionLevel.notFood.image
                .icon(size: .small, color: CautionLevel.notFood.color)
                .accessibilityHidden(true)
            Text("This is not food. It is in the guide for its other uses.")
                .font(.footnote)
                .italic()
                .bold()
                .foregroundStyle(.secondary)
        }
    }

    /// Neither of the other banners fits a `psychoactive` entry: "do not eat" is the wrong
    /// reason, since nothing here is poisonous, and "before you harvest this" is the wrong
    /// instruction for a species whose active compounds are controlled drugs. The artwork keeps
    /// its own colours, so it is sized by hand rather than tinted with `.icon`.
    private var psychoactiveBanner: some View {
        HStack(alignment: .top, spacing: .xxSmall) {
            CautionLevel.psychoactive.image
                .resizable()
                .scaledToFit()
                .frame(width: IconSize.small.value(), height: IconSize.small.value())
            Text("This is not food. Its active compounds are controlled drugs — read the safety notes below.")
                .font(.footnote)
                .italic()
                .bold()
                .foregroundStyle(.secondary)
        }
    }

    private var photoGuessBanner: some View {
        HStack(alignment: .top, spacing: .xxSmall) {
            CautionLevel.doNotEat.image
                .icon(size: .small, color: CautionLevel.doNotEat.color)
                .accessibilityHidden(true)
            Text(species.lookalikes.isEmpty ? PhotoSuggestionCopy.arrivedWithoutLookalikes : PhotoSuggestionCopy.arrivedWithLookalikes)
                .font(.footnote)
                .italic()
                .bold()
                .foregroundStyle(CautionLevel.doNotEat.color)
        }
        .accessibilityIdentifier("speciesDetail.photoGuessBanner")
    }

    private var deadlyLookalikeBanner: some View {
        HStack(alignment: .top, spacing: .xxSmall) {
            CautionLevel.doNotEat.image
                .icon(size: .small, color: CautionLevel.doNotEat.color)
                .accessibilityHidden(true)
            Text("Has a deadly lookalike, read the lookalikes section below before you harvest this.")
                .font(.footnote)
                .italic()
                .bold()
                .foregroundStyle(CautionLevel.doNotEat.color)
        }
    }
    
    private var disclaimer: some View {
        Text(
            """
            This guide describes what to check — it cannot identify a plant for you. \
            Never eat anything you have not positively identified.\
             If you suspect poisoning, call the National Poisons Centre on \
            \(PoisonsCentre.displayNumber).
            """
        )
        .font(.footnote)
        .italic()
        .foregroundStyle(.secondary)
    }
    
}

/// The sheets the species page can show, one at a time.
private enum Sheet: Identifiable {
    /// The food recipes.
    case recipes
    /// One use's recipes. `index` is the use's position on the page; two uses of one kind are
    /// allowed.
    case useRecipes(index: Int, recipes: [Recipe])
    /// Every species this one grows with.
    case partners
    /// The "Before you eat" checklist.
    case checklist(ChecklistModel)

    var id: String {
        switch self {
        case .recipes: "recipes"
        case .useRecipes(let index, _): "useRecipes.\(index)"
        case .partners: "partners"
        case .checklist: "checklist"
        }
    }
}
