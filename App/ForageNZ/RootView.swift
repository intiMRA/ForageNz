import DesignLibrary
import SwiftUI

struct RootView: View {
    @State private var store = SpeciesStore()
    @State private var whereYouAre = WhereYouAreStore()
    @State private var lists = ListsStore()
    @State private var finds = FindsStore()

    // One router per tab, so the stacks stay independent and each keeps its place when
    // the user switches away and back — the behaviour the implicit stacks had.
    @State private var inSeasonRouter = Router()
    @State private var fieldGuideRouter = Router()
    @State private var listsRouter = Router()
    @State private var mapRouter = Router()
    @State private var safetyRouter = Router()
    /// Set once the loading screen has been up for `minimumLoadingTime`.
    @State private var hasShownLoading = false
    /// A widget link that arrived before the tabs were on screen, or is waiting to be opened.
    @State private var pendingLink: WidgetLink?
    @State private var photoSuggestions: PhotoSuggestionRequest?
    @State private var selectedTab = RootTab.inSeason
    /// A species page's "Add to map", waiting for the Map tab to put the cross up.
    @State private var mapPlacement: SpeciesID?

    /// The launch screen's basket (`UILaunchScreen` in Info.plist) at the same size, place and
    /// colour, with the spinner and its line below. The launch screen is a still image and
    /// cannot carry them, so they appear here; the screen then stays up for at least
    /// `minimumLoadingTime`, so the line is read rather than flashed.
    private var loading: some View {
        Image(.launchLogo)
            .resizable()
            .scaledToFit()
            .frame(width: Layout.launchLogoWidth)
            .overlay(alignment: .bottom) {
                VStack(spacing: .xSmall) {
                    ProgressView()
                        .tint(Color(uiColor: .label))
                    Text("Loading the field guide…")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Color(uiColor: .label))
                }
                .fixedSize()
                .alignmentGuide(.bottom) { dimensions in dimensions[.top] - CommonPadding.xLarge.rawValue }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.launchBackground))
            .ignoresSafeArea()
            .task {
                try? await Task.sleep(for: Self.minimumLoadingTime)
                hasShownLoading = true
            }
    }

    private static let minimumLoadingTime: Duration = .seconds(2)

    var body: some View {
        Group {
            switch store.loadState {
            case .idle, .loading:
                loading
            case .failed(let message):
                ContentUnavailableView {
                    Label("Field guide unavailable", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try again") {
                        Task { await store.loadIfNeeded() }
                    }
                }
            case .loaded where !hasShownLoading:
                loading
            case .loaded:
                tabs
            }
        }
        .onOpenURL { url in
            pendingLink = WidgetLink(url: url)
        }
        .task {
            await store.loadIfNeeded()
        }
        .task {
            await lists.loadIfNeeded()
        }
        .task {
            await finds.loadIfNeeded()
        }
        .listEditor()
        .environment(store)
        .environment(whereYouAre)
        .environment(lists)
        .environment(finds)
        .environment(\.speciesModels, CatalogueSpeciesModelFactory(store: store))
        .debugDrawer(store: store)
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            Tab("In season", systemImage: "calendar", value: RootTab.inSeason) {
                NavigationStack(path: $inSeasonRouter.path) {
                    InSeasonView().speciesDestination()
                }
                .environment(\.router, inSeasonRouter)
            }

            Tab("Field guide", systemImage: "book", value: RootTab.fieldGuide) {
                NavigationStack(path: $fieldGuideRouter.path) {
                    BrowseView().speciesDestination()
                }
                .environment(\.router, fieldGuideRouter)
            }

            Tab("Lists", image: "list-add", value: RootTab.lists) {
                NavigationStack(path: $listsRouter.path) {
                    ListsView().speciesDestination()
                }
                .environment(\.router, listsRouter)
            }

            Tab("Map", systemImage: "map", value: RootTab.map) {
                NavigationStack(path: $mapRouter.path) {
                    FindsMapView(requestedPlacement: $mapPlacement).speciesDestination()
                }
                .environment(\.router, mapRouter)
            }

            Tab("Safety", systemImage: "exclamationmark.shield", value: RootTab.safety) {
                NavigationStack(path: $safetyRouter.path) {
                    SafetyView().speciesDestination()
                }
                .environment(\.router, safetyRouter)
            }
        }
        // `initial`, so a link that launched the app is opened once the tabs first appear.
        .onChange(of: pendingLink, initial: true) {
            guard let link = pendingLink else { return }
            pendingLink = nil
            open(link)
        }
        .fullScreenCover(item: $photoSuggestions) { request in
            PhotoSuggestionFlow(catalogue: request.catalogue, ordering: .inSeasonFirst(store.currentMonth))
        }
        // After the cover, so the photo suggestions a widget opens can add to the map too.
        .environment(\.addToMap, AddToMapAction { species in
            mapRouter.popToRoot()
            mapPlacement = species
            selectedTab = .map
        })
    }

    private enum RootTab: Hashable {
        case inSeason, fieldGuide, lists, map, safety
    }

    private func open(_ link: WidgetLink) {
        switch link {
        case .photoSuggestions:
            photoSuggestions = PhotoSuggestionRequest(catalogue: IdentifierCatalogue(species: store.species))
        }
    }
}

