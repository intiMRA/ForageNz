import DesignLibrary
import SwiftUI

struct PhotoSuggestionButton: View {
    let ordering: SuggestionOrdering

    @Environment(SpeciesStore.self) private var store
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Image(systemName: "camera.viewfinder")
                .icon(size: .standard, color: .primary)
        }
        .accessibilityLabel(Text(PhotoSuggestionCopy.entryButton))
        .accessibilityIdentifier("photoSuggestion.open")
        .fullScreenCover(isPresented: $isPresented) {
            PhotoSuggestionFlow(catalogue: IdentifierCatalogue(species: store.species), ordering: ordering)
        }
    }
}

/// The screens of one run, in their own navigation stack so a suggestion opens its species
/// page inside the cover and Back returns to the list.
struct PhotoSuggestionFlow: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.speciesModels) private var factory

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
        .onDisappear { work?.cancel() }
    }

    @ViewBuilder
    private var stage: some View {
        switch suggestions.stage {
        case .warning:
            PhotoSuggestionWarningView { run { await suggestions.acknowledgeWarning() } }
        case .checkingInstall:
            ProgressView()
        case let .needsDownload(bytes, message):
            PhotoSuggestionDownloadView(bytes: bytes, message: message) { run { await suggestions.download() } }
        case .downloading(let progress):
            PhotoSuggestionDownloadProgressView(progress: progress) { work?.cancel() }
        case .choosingPhotos(let message):
            PhotoSuggestionCaptureView(suggestions: suggestions, message: message) {
                run { await suggestions.suggest() }
            }
        case .checking:
            ProgressView("Checking the photos…")
                .accessibilityIdentifier("photoSuggestion.checking")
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
