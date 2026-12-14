import DesignLibrary
import SwiftUI

/// The new-catalogue form's own state, so it lives and dies with the presentation.
struct NewCatalogueDraft: Identifiable {
    let id = UUID()
    let folder: URL
    var name: String
    var regionName = ""
    var placeID = ""
    var error: String?

    init(folder: URL) {
        self.folder = folder
        name = folder.lastPathComponent
    }

    /// The settings the form describes, or `nil` while a field is missing or not a number.
    var settings: CatalogueSettings? {
        let name = name.trimmingCharacters(in: .whitespaces)
        let regionName = regionName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !regionName.isEmpty, let placeID = Int(placeID), placeID > 0 else { return nil }
        return CatalogueSettings(name: name, region: .init(name: regionName, inaturalistPlaceID: placeID))
    }
}

struct NewCatalogueSheet: View {
    @Binding var draft: NewCatalogueDraft
    let onCreate: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: .medium) {
            Text("New catalogue")
                .font(.headline)
            Text(draft.folder.path(percentEncoded: false))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.head)

            TextField("Name", text: $draft.name)
            TextField("Region", text: $draft.regionName, prompt: Text("United Kingdom"))
            TextField("iNaturalist place number", text: $draft.placeID)
                .onSubmit(onCreate)

            Text("The region decides where the photo fetcher looks. The place number is the one in the region's iNaturalist address: New Zealand is \(CatalogueSettings.Region.newZealand.inaturalistPlaceID).")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let error = draft.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Create", action: onCreate)
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.settings == nil)
            }
        }
        .padding(.all, .large)
        .frame(width: EditorLayout.addSheetWidth)
    }
}

/// An export on its way: being worked out, ready to confirm, refused, or being written.
struct ExportPreview: Identifiable {
    enum State {
        case planning
        case ready(AppExport.Plan)
        case blocked([AppExport.Blocker])
        case refused(String)
        case writing(AppExport.Plan)
    }

    let id = UUID()
    let appFolder: URL
    var state: State = .planning
}

struct ExportSheet: View {
    let preview: ExportPreview
    let onExport: (AppExport.Plan) -> Void
    let onChangeApp: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: .medium) {
            Text("Export to app")
                .font(.headline)
            Text(preview.appFolder.path(percentEncoded: false))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.head)
                .textSelection(.enabled)

            content

            HStack {
                Button("Change App…", action: onChangeApp)
                    .disabled(isWriting)
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .disabled(isWriting)
                Button("Export") {
                    if case .ready(let plan) = preview.state { onExport(plan) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canExport)
            }
        }
        .padding(.all, .large)
        .frame(width: EditorLayout.exportSheetWidth)
    }

    private var isWriting: Bool {
        if case .writing = preview.state { return true }
        return false
    }

    private var canExport: Bool {
        if case .ready(let plan) = preview.state { return !plan.changesNothing }
        return false
    }

    @ViewBuilder
    private var content: some View {
        switch preview.state {
        case .planning:
            progress("Comparing the catalogue with the app…")
        case .writing:
            progress("Writing into the app…")
        case .ready(let plan):
            changes(plan)
        case .refused(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        case .blocked(let blockers):
            blocked(blockers)
        }
    }

    private func progress(_ label: String) -> some View {
        HStack(spacing: .small) {
            ProgressView()
                .controlSize(.small)
            Text(label)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func changes(_ plan: AppExport.Plan) -> some View {
        if plan.changesNothing {
            Label("\(plan.target.name) already has this catalogue.", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else {
            VStack(alignment: .leading, spacing: .xSmall) {
                ForEach(plan.changedFiles, id: \.self) { file in
                    Label(file, systemImage: "doc")
                }
                if !plan.photosToCopy.isEmpty {
                    Label("\(plan.photosToCopy.count) photo(s) added or replaced", systemImage: "photo.badge.plus")
                }
                if !plan.photosToDelete.isEmpty {
                    Label("\(plan.photosToDelete.count) photo(s) removed", systemImage: "trash")
                }
            }
            .font(.callout)
        }
    }

    private func blocked(_ blockers: [AppExport.Blocker]) -> some View {
        VStack(alignment: .leading, spacing: .xSmall) {
            Label(
                "\(blockers.count) blocking issue(s). Nothing is exported until they are fixed.",
                systemImage: "exclamationmark.triangle.fill"
            )
            .foregroundStyle(.red)
            .font(.callout)

            ScrollView {
                VStack(alignment: .leading, spacing: .xxSmall) {
                    ForEach(blockers) { blocker in
                        Text(blocker.description)
                            .font(.caption)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
            }
            .frame(maxHeight: EditorLayout.blockerListMaximumHeight)
        }
    }
}
