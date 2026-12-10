import DesignLibrary
import SwiftUI

struct SafetyView: View {
    @Environment(SpeciesStore.self) private var store
    @Environment(\.router) private var router

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: .small) {
                poisoning

                whereYouAre

                groundRules

                CollapsibleSpeciesList(accessibilityIDPrefix: "safety.doNotEat", title: "Do not eat", species: store.doNotEat)

                CollapsibleSpeciesList(accessibilityIDPrefix: "safety.psychoactive", title: "Psychoactive", species: store.psychoactive)

                CollapsibleSpeciesList(accessibilityIDPrefix: "safety.deadlyLookalikes", title: "Has deadly lookalikes", species: store.withDeadlyLookalikes)

                aboutLink
            }
            .padding(.horizontal, .medium)
        }
        .navigationTitle("Safety")
    }

    private var poisoning: some View {
        VStack(alignment: .leading, spacing: .xxSmall) {
            makeHeader(image: Image(.outlineExclamation), title: "If you suspect poisoning")
                .accessibilityIdentifier("safety.poisoningHeader")

            Text(Self.poisoningAdvice)
                .font(.callout)
                .italic()
                .foregroundStyle(.secondary)
            if let callURL = PoisonsCentre.callURL {
                Link("Call \(PoisonsCentre.displayNumber)", destination: callURL)
                    .font(.callout.weight(.semibold))
            }
        }
    }

    private var groundRules: some View {
        VStack(alignment: .leading) {
            makeHeader(image: Image(.outlineQuestion), title: "Ground rules")

            ForEach(Self.groundRuleLines.indices, id: \.self) { index in
                Text(Self.groundRuleLines[index])
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .italic()
            }
        }
    }

    private var whereYouAre: some View {
        VStack(alignment: .leading) {
            makeHeader(image: Image(systemName: "mappin.and.ellipse.circle.fill"), title: "Where you are")

            WhereYouAreSection()
        }
    }

    private var aboutLink: some View {
        Button {
            router.push(.about)
        } label: {
            HStack(spacing: .xxSmall) {
                Image(systemName: "info.circle")
                    .icon(size: .small, color: .secondary)
                Text(AboutCopy.title)
                    .font(.callout)
            }
        }
        .padding(.vertical, .small)
        .accessibilityIdentifier("safety.about")
    }

    private func makeHeader(image: Image, title: LocalizedStringKey) -> some View {
        HStack(spacing: .xxSmall) {
            image
                .icon(size: .small, color: .primary)

            Text(title)
                .font(.title3)
                .bold()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// One localised sentence with a link run on the number, rather than markdown: the `tel:`
    /// address comes from `PoisonsCentre`, and a link target interpolated into a
    /// `LocalizedStringKey` is not parsed as markdown.
    static var poisoningAdvice: AttributedString {
        var advice = AttributedString(localized: "Call the National Poisons Centre on \(PoisonsCentre.displayNumber). Do not wait for symptoms — the most dangerous species in this guide have delayed onset.")
        if let callURL = PoisonsCentre.callURL,
           let number = advice.range(of: PoisonsCentre.displayNumber) {
            advice[number].link = callURL
        }
        return advice
    }

    /// Resources, not plain strings: `Text(String)` shows a string as written and never looks
    /// it up in the string catalogue, so these rules would stay English in any translation.
    private static let groundRuleLines: [LocalizedStringResource] = [
        "This app describes what to check. It cannot identify a plant for you, and a photo is not an identification.",
        "Never eat anything you have not confirmed with an experienced forager or a reliable field guide.",
        "Eat a small amount of anything new the first time, and only one new species at a time.",
        "Harvesting plant material on public conservation land needs a DOC permit. Most accessible native bush is DOC land.",
        "Check for a rāhui before gathering, especially on the coast. Respect it — it is there for a reason.",
        "Avoid roadside verges, railway corridors and council-maintained ground: they are routinely sprayed.",
        "Never harvest shellfish or seaweed without checking MPI's current biotoxin warnings for that stretch of coast."
    ]
}

/// A titled list of species that opens and closes in place.
///
/// Drawn by hand rather than with a `DisclosureGroup`: closing one did not clip its content,
/// so the 400 pt list slid down over the rows below it and the tab bar before it vanished
/// (owner 10/12/2026). Here the list's frame is what animates, from its full height to
/// nothing, and the rows are clipped to it. The list stays in the hierarchy while closed, so
/// it opens again where it was left.
private struct CollapsibleSpeciesList: View {
    let accessibilityIDPrefix: String
    let title: LocalizedStringKey
    let species: [ForageSpecies]
    static let viewSize: CGFloat = 400
    @State private var isExpanded = false

    var body: some View {
        if !species.isEmpty {
            VStack(alignment: .leading, spacing: .empty) {
                Button {
                    withAnimation { isExpanded.toggle() }
                } label: {
                    HStack {
                        Text(title)
                            .font(.title3)
                            .bold()
                        Spacer()
                        Image(.chevronRight)
                            .icon(size: .small, color: .primary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: Layout.minimumTapHeight)
                    .contentShape(.rect)
                }
                .accessibilityIdentifier("\(accessibilityIDPrefix).toggle")
                .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))

                ScrollView {
                    LazyVStack {
                        ForEach(species) { item in
                            SpeciesRowButton(species: item)
                        }
                    }
                }
                .frame(height: isExpanded ? Self.viewSize : 0)
                .clipped()
                .accessibilityHidden(!isExpanded)
                .accessibilityIdentifier("\(accessibilityIDPrefix).list")
            }
        }
    }
}
