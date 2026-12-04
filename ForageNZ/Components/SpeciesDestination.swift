import SwiftUI

extension View {
    /// Installs the app's routes on a `NavigationStack`. The only place a `Destination`
    /// becomes a screen.
    func speciesDestination() -> some View {
        modifier(SpeciesDestination())
    }
}

private struct SpeciesDestination: ViewModifier {
    @Environment(\.speciesModels) private var factory

    func body(content: Content) -> some View {
        content.navigationDestination(for: Destination.self) { destination in
            switch destination {
            case .species(let id):
                speciesPage(id, arrivedFromPhoto: false)
            case .speciesFromPhoto(let id):
                speciesPage(id, arrivedFromPhoto: true)
            case .list(let id):
                ListDetailView(listID: id)
            case .about:
                AboutView()
            }
        }
    }

    @ViewBuilder
    private func speciesPage(_ id: SpeciesID, arrivedFromPhoto: Bool) -> some View {
        if let model = factory.createInfoPageModel(id: id) {
            SpeciesDetailView(model: model, arrivedFromPhoto: arrivedFromPhoto)
        } else {
            ContentUnavailableView(
                "Entry missing",
                systemImage: "questionmark.folder",
                description: Text("The guide has no page for “\(id.rawValue)” in this build.")
            )
        }
    }
}
