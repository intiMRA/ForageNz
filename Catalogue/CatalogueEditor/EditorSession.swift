import Foundation
import Observation

/// Which catalogue the window is editing, and what the menus have asked it to do.
@Observable
@MainActor
final class EditorSession {
    /// A menu's request. The window carries it out, because confirming unsaved changes and
    /// picking a folder are things only a view can present.
    enum Command: Equatable {
        case newCatalogue
        case openCatalogue
        case open(URL)
        case export
        case chooseExportApp
    }

    enum OpenFailure: Error, Equatable {
        case notACatalogue(String)
        case alreadyACatalogue(String)
        case unwritable(String)

        var message: String {
            switch self {
            case .notACatalogue(let path):
                "\(path) holds no \(CatalogueLocator.relativePath), so it is not a catalogue. "
                    + "New Catalogue… makes one in a folder you choose."
            case .alreadyACatalogue(let path):
                "\(path) already holds a catalogue. Open Catalogue… opens it."
            case .unwritable(let detail): "Couldn't create the catalogue — \(detail)"
            }
        }
    }

    private(set) var store: CatalogueStore
    let library: CatalogueLibrary
    var command: Command?

    init(library: CatalogueLibrary, initial: CatalogueLayout?) {
        self.library = library
        store = CatalogueStore(layout: initial)
        store.load()
        if let initial { library.record(initial.root) }
    }

    /// Whether `root` holds a catalogue, which decides between opening it and creating one.
    func holdsCatalogue(_ root: URL) -> Bool {
        CatalogueLayout(root: root).exists()
    }

    func open(root: URL) throws(OpenFailure) {
        let layout = CatalogueLayout(root: root)
        guard layout.exists() else { throw .notACatalogue(root.path(percentEncoded: false)) }
        show(layout)
    }

    func create(at root: URL, settings: CatalogueSettings) throws(OpenFailure) {
        do {
            show(try CatalogueLayout.create(at: root, settings: settings))
        } catch {
            switch error {
            case .alreadyACatalogue(let path): throw .alreadyACatalogue(path)
            case .unwritable(let detail): throw .unwritable(detail)
            }
        }
    }

    private func show(_ layout: CatalogueLayout) {
        store = CatalogueStore(layout: layout)
        store.load()
        library.record(layout.root)
    }
}
