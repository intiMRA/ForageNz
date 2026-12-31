import SwiftUI
import DesignLibrary

struct BrowseView: View {
    @Environment(SpeciesStore.self) private var store
    @State private var viewModel = BrowseViewModel()

    var body: some View {
        let shown = viewModel.searchAndResults(
            in: store.species,
            index: store.searchIndex,
            currentMonth: store.currentMonth
        )
        let search = shown.search
        let results = shown.results
        ScrollView {
            LazyVStack {
                OriginGuidance(origin: viewModel.filter.origin)
                if viewModel.isReading {
                    HStack(spacing: .xxSmall) {
                        Spacer()
                        ProgressView()
                        Text("Processing your search")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    plainWordsButton(foundNothing: results.isEmpty)
                    if let note = viewModel.note {
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .accessibilityIdentifier("plainWordsNote")
                    }
                    SearchUnderstoodLine(search: search, isReading: viewModel.currentReading != nil)
                }
                GroupedSpeciesList(species: results, isRanked: search.ranksByWords)

                if results.isEmpty {
                    SpeciesFilterEmptyState(query: viewModel.filter.query)
                }
            }
            .padding(.horizontal, .medium)
        }
        // Scrolling the list ends editing, as `.searchable` did.
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle("Field guide")
        // The app's own search bar rather than `.searchable`, which has no slot for the photo
        // button inside its field. An inset rather than a `safeAreaBar`, where the bar's focus
        // state does not work (see `SearchBar`) and the large title was washed out. Nothing
        // sits behind the bar: its glass floats over the rows, as the tab bar's does
        // (owner 10/12/2026, after a solid band behind it looked wrong).
        .safeAreaInset(edge: .top, spacing: .zero) {
            SearchBar(
                text: $viewModel.filter.query,
                prompt: "Search names, months or habitats",
                accessibilityIdentifier: "fieldGuide.search"
            ) {
                PhotoSuggestionButton(ordering: .bestMatchFirst)
            }
            .padding(.horizontal, .medium)
            .padding(.bottom, .xSmall)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .onChange(of: viewModel.filter.query) { viewModel.queryChanged() }
        .onDisappear { viewModel.stopReading() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                SpeciesFilterMenu(filter: $viewModel.filter)
            }
        }
    }

    /// A button rather than Return, which gives no hint that it searches differently from typing.
    @ViewBuilder
    private func plainWordsButton(foundNothing: Bool) -> some View {
        if viewModel.offersPlainWords(foundNothing: foundNothing) {
            Button {
                viewModel.readPlainWords(currentMonth: store.currentMonth)
            } label: {
                HStack(spacing: .xxSmall) {
                    Spacer()
                    Image(systemName: "sparkle.magnifyingglass")
                        .icon(size: .small, color: .accent)
                        .accessibilityHidden(true)
                    Text("Search in plain words")
                        .font(.caption)
                        .foregroundStyle(.accent)
                }
                .frame(minHeight: Layout.minimumTapHeight)
                .contentShape(.rect)
            }
            .accessibilityIdentifier("plainWordsButton")
        }
    }
}
