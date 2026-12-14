import DesignLibrary
import SwiftUI

/// The card over the bottom of the map for the selected find. Tapping the species opens its page.
struct FindCard: View {
    let pin: FindPinModel
    let onDelete: () -> Void

    @Environment(\.speciesModels) private var models
    @Environment(\.router) private var router

    @State private var confirmsDelete = false

    var body: some View {
        Group {
            if let id = pin.speciesID, let model = models.createListingRowModel(id: id) {
                // The row's `Spacer`s take every point they are offered, and a safe-area inset
                // offers the whole screen; pinning to the ideal height makes it the list's card.
                SpeciesRow(model: model, placement: .findCard) {
                    foundDate
                }
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
                .onTapGesture { router.push(.species(id)) }
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { router.push(.species(id)) }
                .accessibilityIdentifier("findCard")
                // Over the card, not inside it: a control inside a tappable row gets the
                // row's tap instead of its own.
                .overlay(alignment: .topTrailing) {
                    deleteButton {
                        Image(systemName: "xmark")
                            .icon(size: .small, color: .primary)
                            .padding(.all, .xSmall)
                            .conditionalGlass(in: Circle(), isInteractive: true)
                            .padding(.all, .xSmall)
                    }
                }
            } else {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: .xxSmall) {
                        Text("No longer in the guide")
                            .font(.headline)
                        foundDate
                    }
                    Spacer()
                    deleteButton {
                        Image(systemName: "xmark.circle.fill")
                            .icon(size: .standard, color: .secondary)
                    }
                }
                .padding(.all, .small)
                .conditionalGlass(in: Layout.cardShape)
            }
        }
        .padding(.all, .medium)
    }

    private var foundDate: some View {
        Text("Found \(pin.foundAt.formatted(date: .numeric, time: .omitted))")
            .font(.caption2)
            .foregroundStyle(.secondary)
    }

    private func deleteButton(@ViewBuilder icon: () -> some View) -> some View {
        Button {
            confirmsDelete = true
        } label: {
            icon()
                .frame(minWidth: Layout.minimumTapHeight, minHeight: Layout.minimumTapHeight)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Delete")
        .accessibilityIdentifier("deleteFind")
        .alert("Delete this find?", isPresented: $confirmsDelete) {
            Button("Delete", role: .destructive, action: onDelete)
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// A find on the map: its species' group on the same colour as its species' card.
struct FindPinView: View {
    let group: ForageGroup?
    let caution: CautionLevel?
    let isSelected: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        icon
            .padding(.all, .xxSmall)
            .background { background }
            .compositingGroup()
            .shadow(color: .shadow, radius: Layout.findPinShadowRadius)
            .scaleEffect(isSelected ? Layout.selectedFindPinScale : 1)
            .animation(.snappy, value: isSelected)
    }

    /// Opaque, unlike the card: the list's backdrop goes under the card's fill, as
    /// `SpeciesCard` does for its ramp, so the map never shows through.
    private var background: some View {
        Circle()
            .fill(Color(uiColor: .systemGroupedBackground))
            .overlay {
                if let caution {
                    Circle().fill(caution.rowBackground.style(.card, in: colorScheme))
                }
            }
    }

    @ViewBuilder
    private var icon: some View {
        if let group {
            group.image.icon(size: .standard, color: .primary)
        } else {
            Image(systemName: "questionmark").icon(size: .standard, color: .secondary)
        }
    }
}
