import SwiftUI

/// The finds as a list, newest first: readable when the map tiles cannot load.
struct FindsListView: View {
    let pins: [FindPinModel]
    let onDelete: (FindPinModel.ID) -> Void

    @Environment(\.router) private var router
    /// The find a swipe asked to delete, held while the user confirms — as the map's card does.
    @State private var pendingDelete: FindPinModel.ID?

    var body: some View {
        if pins.isEmpty {
            ContentUnavailableView(
                "No finds yet",
                systemImage: "mappin.slash",
                description: Text("Save where you found a species from the map.")
            )
        } else {
            List(pins.reversed()) { pin in
                Button {
                    guard let id = pin.speciesID else { return }
                    router.push(.species(id))
                } label: {
                    VStack(alignment: .leading) {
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
                }
                .disabled(pin.speciesID == nil)
                .swipeActions {
                    Button("Delete", role: .destructive) {
                        pendingDelete = pin.id
                    }
                }
            }
            .confirmationDialog(
                "Delete this find?",
                isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let pendingDelete { onDelete(pendingDelete) }
                    pendingDelete = nil
                }
            }
        }
    }

    private func coordinateText(_ coordinate: Coordinate) -> String {
        let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(5))
        return "\(coordinate.latitude.formatted(style)), \(coordinate.longitude.formatted(style))"
    }
}
