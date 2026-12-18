import DesignLibrary
import SwiftUI

struct PhotoSuggestionButton: View {
    let ordering: SuggestionOrdering

    @Environment(SpeciesStore.self) private var store
    /// Built when the button is tapped rather than in the cover's content, which SwiftUI
    /// re-evaluates on every redraw of the screen behind it.
    @State private var presented: PhotoSuggestionRequest?

    var body: some View {
        Button {
            presented = PhotoSuggestionRequest(catalogue: IdentifierCatalogue(species: store.species))
        } label: {
            Image(systemName: "camera.viewfinder")
                .icon(size: .standard, color: .primary)
        }
        .accessibilityLabel(Text(PhotoSuggestionCopy.entryButton))
        .accessibilityIdentifier("photoSuggestion.open")
        .fullScreenCover(item: $presented) { presented in
            PhotoSuggestionFlow(catalogue: presented.catalogue, ordering: ordering)
        }
    }
}

/// One opening of the photo suggestions; a fresh id each tap gives each run a fresh store.
struct PhotoSuggestionRequest: Identifiable {
    let id = UUID()
    let catalogue: IdentifierCatalogue
}

/// The screens of one run, in their own navigation stack so a suggestion opens its species
/// page inside the cover and Back returns to the list.
struct PhotoSuggestionFlow: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.speciesModels) private var factory
    @Environment(\.addToMap) private var addToMap

    @State private var suggestions: PhotoSuggestionStore
    @State private var router = Router()
    /// The step in flight, kept so closing the screen or starting another step stops it.
    @State private var work: Task<Void, Never>?

    init(catalogue: IdentifierCatalogue, ordering: SuggestionOrdering) {
        _suggestions = State(initialValue: PhotoSuggestionStore(
            catalogue: catalogue,
            ordering: ordering,
            photos: IdentifierUITestStub.initialPhotos
        ))
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            stage
                .speciesDestination()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                            .accessibilityIdentifier("photoSuggestion.close")
                    }
                }
        }
        .environment(\.router, router)
        // The map is behind this cover: close it first, or the placement starts out of sight.
        .environment(\.addToMap, addToMap.map { addToMap in
            AddToMapAction { species in
                dismiss()
                addToMap(species)
            }
        })
        .onDisappear { work?.cancel() }
    }

    @ViewBuilder
    private var stage: some View {
        switch suggestions.stage {
        case .warning:
            PhotoSuggestionWarningView { run { await suggestions.acknowledgeWarning() } }
        case .checkingInstall:
            ProgressView("Getting ready…")
        case let .needsDownload(bytes, message):
            PhotoSuggestionDownloadView(bytes: bytes, message: message) { run { await suggestions.download() } }
        case .downloading(let progress):
            PhotoSuggestionDownloadProgressView(progress: progress) { work?.cancel() }
        case .choosingPhotos(let message):
            PhotoSuggestionCaptureView(suggestions: suggestions, message: message) {
                run { await suggestions.suggest() }
            }
        case .checking:
            VStack(spacing: .medium) {
                ProgressView("Checking the photos…")
                    .accessibilityIdentifier("photoSuggestion.checking")
                Button(role: .cancel) {
                    work?.cancel()
                } label: {
                    Text("Stop")
                        .frame(minHeight: Layout.minimumTapHeight)
                        .contentShape(.rect)
                }
            }
        case .results(let result):
            PhotoSuggestionResultsView(
                model: factory.createPhotoSuggestionsModel(result),
                onTryOtherPhotos: suggestions.startOver,
                onClose: { dismiss() }
            )
        }
    }

    private func run(_ operation: @escaping @MainActor () async -> Void) {
        work?.cancel()
        work = Task { await operation() }
    }
}
