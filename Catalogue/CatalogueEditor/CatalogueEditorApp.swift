import SwiftUI

@main
struct CatalogueEditorApp: App {
    @State private var session: EditorSession

    init() {
        let library = CatalogueLibrary()
        _session = State(initialValue: EditorSession(library: library, initial: Self.initialLayout(library: library)))
    }

    /// A `--catalogue` argument wins, then the catalogue open last time, then the one in the
    /// repo this editor was built from.
    private static func initialLayout(library: CatalogueLibrary) -> CatalogueLayout? {
        if !CommandLine.arguments.contains("--catalogue"), let last = library.lastOpened {
            return CatalogueLayout(root: last)
        }
        return CatalogueLocator.resolve().map(CatalogueLayout.init(speciesFile:))
    }

    var body: some Scene {
        WindowGroup {
            EditorRootView(session: session)
                .frame(minWidth: EditorLayout.windowMinimum.width, minHeight: EditorLayout.windowMinimum.height)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Catalogue…") { session.command = .newCatalogue }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Button("Open Catalogue…") { session.command = .openCatalogue }
                    .keyboardShortcut("o")
                Menu("Open Recent") {
                    ForEach(session.library.recents, id: \.self) { root in
                        Button(root.lastPathComponent) { session.command = .open(root) }
                            .help(root.path(percentEncoded: false))
                    }
                }
                .disabled(session.library.recents.isEmpty)
            }
            CommandGroup(replacing: .saveItem) {
                Button("Save Catalogue") { session.store.save() }
                    .keyboardShortcut("s")
                    .disabled(!session.store.hasUnsavedChanges)
                Divider()
                Button("Export to App…") { session.command = .export }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(session.store.layout == nil || session.store.hasUnsavedChanges)
                Button("Choose Export App…") { session.command = .chooseExportApp }
                    .disabled(session.store.layout == nil)
            }
        }
    }
}
