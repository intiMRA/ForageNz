import DesignLibrary
import MapKit
import SwiftUI

/// The user's finds on a map. "+" puts a cross in the middle of the map; the user moves the map
/// until the cross is where they found something, then picks the species.
struct FindsMapView: View {
    /// A species page's "Add to map": the cross goes up for it, and this goes back to `nil`.
    @Binding var requestedPlacement: SpeciesID?

    @Environment(FindsStore.self) private var finds
    @Environment(SpeciesStore.self) private var store
    @Environment(\.speciesModels) private var models
    @State private var viewModel = FindsMapViewModel()

    var body: some View {
        let pins = viewModel.visiblePins(
            finds.finds.map(models.createFindPinModel),
            species: store.species,
            index: store.searchIndex.wordsOnly,
            currentMonth: store.currentMonth
        )
        Group {
            if case .failed(let message) = finds.loadState {
                ContentUnavailableView {
                    Label("Finds unavailable", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try again") {
                        Task { await finds.loadIfNeeded() }
                    }
                }
            } else if viewModel.showsList {
                FindsListView(pins: pins, isFiltering: viewModel.isFiltering, query: viewModel.filter.query) { id in
                    Task { await finds.deleteFind(id) }
                } onSelect: { pin in
                    viewModel.hasSelected(coordinate: pin.coordinate)
                }
            } else {
                map(pins)
            }
        }
        .safeAreaInset(edge: .top, spacing: .zero) {
            if !viewModel.isPlacing {
                SearchBar(
                    text: $viewModel.filter.query,
                    prompt: "Search your finds",
                    accessibilityIdentifier: "map.search"
                ) {
                    PhotoSuggestionButton(ordering: .bestMatchFirst)
                }
                .padding(.horizontal, .medium)
                .padding(.bottom, .xSmall)
            }
        }
        .navigationTitle("Map")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .onChange(of: requestedPlacement, initial: true) {
            guard let species = requestedPlacement else { return }
            requestedPlacement = nil
            viewModel.startPlacing(species)
        }
        .sheet(isPresented: $viewModel.showsSpeciesPicker) {
            SpeciesPickerView { species in
                Task { await save(species) }
            }
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(
                get: { finds.errorMessage != nil },
                set: { if !$0 { finds.errorMessage = nil } }
            )
        ) {
            if finds.errorNeedsSettings {
                OpenSettingsButton()
            }
            Button("OK", role: .cancel) {}
        } message: {
            Text(finds.errorMessage ?? "")
        }
        .onChange(of: finds.loadState, initial: true) {
            guard finds.loadState == .loaded, !finds.finds.isEmpty else { return }
            viewModel.loadingStateHasChanged()
        }
    }

    private func map(_ pins: [FindPinModel]) -> some View {
        // Read here, in the body: the map's content closure is not tracked for observation,
        // so a selection read only inside it never redraws the pins.
        let selectedFindID = viewModel.selectedFindID
        return Map(position: $viewModel.position, selection: $viewModel.selectedFindID) {
            // The blue dot, once the user has allowed location. Nothing is stored or sent.
            UserAnnotation()
            ForEach(pins) { pin in
                Annotation(pin.commonName ?? String(localized: "No longer in the guide"), coordinate: CLLocationCoordinate2D(pin.coordinate), anchor: .center) {
                    FindPinView(group: pin.group, caution: pin.caution, isSelected: pin.id == selectedFindID)
                }
                .tag(pin.id)
            }
        }
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        // Our own button, not `MapUserLocationButton`: that one never asks for permission, so
        // on a fresh install it spins forever. This goes through the same one-fix path as
        // placing a find, which asks, waits for a good fix and says why when it cannot.
        .overlay(alignment: .topTrailing) {
            locationButton
        }
        .onMapCameraChange(frequency: .continuous) { context in
            viewModel.cameraHasChanged(region: context.region)
        }
        .overlay {
            if viewModel.isPlacing {
                Image(systemName: "plus")
                    .font(.largeTitle)
                    .foregroundStyle(.tint)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .safeAreaInset(edge: .bottom) {
            bottomPanel(pins)
        }
    }

    @ViewBuilder
    private func bottomPanel(_ pins: [FindPinModel]) -> some View {
        if viewModel.isPlacing {
            placementPanel
        } else if let id = viewModel.selectedFindID, let pin = pins.first(where: { $0.id == id }) {
            FindCard(pin: pin) {
                viewModel.selectedFindID = nil
                Task { await finds.deleteFind(pin.id) }
            }
        } else if pins.isEmpty, finds.loadState == .loaded {
            Text(viewModel.isFiltering ? LocalizedStringKey("No finds match the search or filters.") : LocalizedStringKey("Tap + to save where you found a species."))
                .font(.subheadline)
                .padding(.all, .medium)
                .conditionalGlass(in: Layout.cardShape)
                .padding(.all, .medium)
        }
    }

    private var placementPanel: some View {
        VStack(spacing: .small) {
            Text(placementPrompt)
                .font(.subheadline)
                .multilineTextAlignment(.center)
            ViewThatFits(in: .horizontal) {
                placementButtons(locationLabelStyle: .titleAndIcon)
                placementButtons(locationLabelStyle: .iconOnly)
            }
        }
        .padding(.all, .medium)
        .conditionalGlass(in: Layout.cardShape)
        .padding(.all, .medium)
    }

    private func placementButtons(locationLabelStyle: some LabelStyle) -> some View {
        HStack {
            Button("Cancel", role: .cancel) {
                viewModel.cancelPlacing()
            }
            Spacer()
            Button {
                Task { await moveToCurrentLocation() }
            } label: {
                Label("My location", systemImage: "location")
                    .labelStyle(locationLabelStyle)
                    .frame(minWidth: Layout.minimumTapHeight, minHeight: Layout.minimumTapHeight)
                    .contentShape(.rect)
            }
            .disabled(finds.isLocating)
            Spacer()
            if let species = viewModel.placingSpecies {
                Button("Save here") {
                    Task { await save(species) }
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("saveFindHere")
            } else {
                Button("Choose species") {
                    viewModel.showsSpeciesPicker = true
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("chooseFindSpecies")
            }
        }
        .lineLimit(1)
    }

    private var placementPrompt: String {
        if let name = viewModel.placingSpecies.flatMap(store.species(for:))?.commonName {
            String(localized: "Move the map until the cross is where you found \(name).")
        } else {
            String(localized: "Move the map until the cross is where you found it.")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            SyncSettingsButton()
        }
        ToolbarItem(placement: .topBarTrailing) {
            SpeciesFilterMenu(filter: $viewModel.filter)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                viewModel.toggleList()
            } label: {
                Label(
                    viewModel.showsList ? "Show map" : "Show as list",
                    systemImage: viewModel.showsList ? "map" : "list.bullet"
                )
            }
            .accessibilityIdentifier("toggleFindsList")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                viewModel.startPlacing()
            } label: {
                Label("Add a find", systemImage: "plus")
            }
            .disabled(viewModel.isPlacing)
            .accessibilityIdentifier("addFind")
        }
    }

    private var locationButton: some View {
        Button {
            Task { await moveToCurrentLocation() }
        } label: {
            Group {
                if finds.isLocating {
                    ProgressView()
                } else {
                    Image(systemName: "location")
                        .icon(size: .standard, color: .accent)
                }
            }
            .frame(width: Layout.minimumTapHeight, height: Layout.minimumTapHeight)
            .conditionalGlass(in: Circle(), isInteractive: true)
        }
        .disabled(finds.isLocating)
        .accessibilityLabel(Text("Show my location"))
        .accessibilityIdentifier("showMyLocation")
        .padding(.all, .medium)
    }

    private func moveToCurrentLocation() async {
        guard let coordinate = await finds.currentLocation() else { return }
        viewModel.positionHasChanged(coordinate: coordinate)
    }

    private func save(_ species: SpeciesID) async {
        guard let find = await finds.saveFind(of: species, at: viewModel.centre) else { return }
        viewModel.save(find: find)
    }
}
