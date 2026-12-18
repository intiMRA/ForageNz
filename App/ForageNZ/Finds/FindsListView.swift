import DesignLibrary
import SwiftUI

/// The finds as a list, newest first: readable when the map tiles cannot load.
struct FindsListView: View {
    let pins: [FindPinModel]
    /// Whether the search or a filter narrows the finds, so an empty list says that rather
    /// than "No finds yet".
    let isFiltering: Bool
    let query: String
    let onDelete: (FindPinModel.ID) -> Void
    let onSelect: (FindPinModel) -> Void

    /// The find a swipe asked to delete, held while the user confirms — as the map's card does.
    @State private var pendingDelete: FindPinModel.ID?

    var body: some View {
        if pins.isEmpty, isFiltering {
            SpeciesFilterEmptyState(query: query)
        } else if pins.isEmpty {
            ContentUnavailableView(
                "No finds yet",
                systemImage: "mappin.slash",
                description: Text("Save where you found a species from the map.")
            )
        } else {
            // A List rather than a scroll view: swipe actions only work on List rows. Its
            // separators and background are off so the cards draw as designed.
            List(pins.reversed()) { pin in
                Button {
                    onSelect(pin)
                } label: {
                    card(pin)
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        pendingDelete = pin.id
                    }
                    .accessibilityIdentifier("deleteFindSwipe")
                }
                .accessibilityIdentifier("findRow")
                .listRowInsets(Layout.cardListRowInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .alert(
                "Delete this find?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
            ) {
                Button("Delete", role: .destructive) {
                    if let pendingDelete { onDelete(pendingDelete) }
                    pendingDelete = nil
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func card(_ pin: FindPinModel) -> some View {
        SpeciesCard(background: pin.caution?.rowBackground ?? CautionLevel.plainRowBackground) {
            SpeciesThumbnail(fileName: pin.photoFileName)

            VStack(alignment: .leading, spacing: .empty) {
                Text(pin.commonName ?? String(localized: "No longer in the guide"))
                    .font(.headline)
                Text(pin.foundAt.formatted(date: .numeric, time: .omitted))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(coordinateText(pin.coordinate))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, .xxSmall)

            Spacer()

            if let caution = pin.caution, !caution.isHarvestable {
                Badge(
                    image: caution.badgeIcon,
                    title: caution.displayName,
                    size: .small,
                    color: caution.tintColor,
                    forgroundColor: caution.badgeForeground,
                    fontWeight: .regular
                )
            }
        }
    }

    private func coordinateText(_ coordinate: Coordinate) -> String {
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(5))
        return "\(coordinate.latitude.formatted(style)), \(coordinate.longitude.formatted(style))"
    }
}
