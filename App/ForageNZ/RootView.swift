import DesignLibrary
import Dependencies
import os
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
    @State private var selectedTab = AppTab.inSeason

    @Dependency(\.inSeasonSnapshotStore) private var inSeasonSnapshot

    private static let logger = Logger(subsystem: Logging.subsystem, category: "widget")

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
        .task {
            await store.loadIfNeeded()
        }
        .task(id: store.loadState) {
            guard store.loadState == .loaded else { return }
            do {
                try await inSeasonSnapshot.update(from: store.species)
            } catch {
                Self.logger.error("In-season widget snapshot not written: \(String(describing: error), privacy: .public)")
            }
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
            Tab("In season", systemImage: "calendar", value: AppTab.inSeason) {
                NavigationStack(path: $inSeasonRouter.path) {
                    InSeasonView().speciesDestination()
                }
                .environment(\.router, inSeasonRouter)
            }

            Tab("Field guide", systemImage: "book", value: AppTab.fieldGuide) {
                NavigationStack(path: $fieldGuideRouter.path) {
                    BrowseView().speciesDestination()
                }
                .environment(\.router, fieldGuideRouter)
            }

            Tab("Lists", image: "list-add", value: AppTab.lists) {
                NavigationStack(path: $listsRouter.path) {
                    ListsView().speciesDestination()
                }
                .environment(\.router, listsRouter)
            }

            Tab("Map", systemImage: "map", value: AppTab.map) {
                NavigationStack(path: $mapRouter.path) {
                    FindsMapView().speciesDestination()
                }
                .environment(\.router, mapRouter)
            }

            Tab("Safety", systemImage: "exclamationmark.shield", value: AppTab.safety) {
                NavigationStack(path: $safetyRouter.path) {
                    SafetyView().speciesDestination()
                }
                .environment(\.router, safetyRouter)
            }
        }
        .onOpenURL { url in
            guard let link = WidgetLink(url: url) else { return }
            selectedTab = .inSeason
            switch link {
            case .inSeason:
                inSeasonRouter.popToRoot()
            case .species(let id):
                inSeasonRouter.push(.species(id), dropStack: true)
            }
        }
    }
}

private enum AppTab: Hashable {
    case inSeason
    case fieldGuide
    case lists
    case map
    case safety
}

