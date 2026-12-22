import AppKit
import DesignLibrary
import SwiftUI

/// The unconfirmed part marks, one at a time, beside the text each must agree with. Confirm is
/// the only way one reaches the app.
struct PartReviewSheet: View {
    let store: CatalogueStore
    /// Leaves the review and shows the entry, for a text that needs fixing first.
    let onOpen: (ForageSpecies) -> Void

    @State private var group: ForageGroup?
    /// Set aside until the review is next opened.
    @State private var skipped: Set<PartProposal> = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let waiting = PartReview.queue(in: store.species, group: group)
        let queue = waiting.filter { !skipped.contains($0) }

        VStack(alignment: .leading, spacing: .medium) {
            HStack {
                Text("Part photos to review")
                    .font(.headline)
                Spacer()
                Picker("Group", selection: $group) {
                    Text("All groups").tag(ForageGroup?.none)
                    ForEach(ForageGroup.allCases) { Text($0.displayName).tag(ForageGroup?.some($0)) }
                }
                .fixedSize()
            }
            Text("\(waiting.count) waiting, \(waiting.count - queue.count) skipped")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()

            if let proposal = queue.first,
               let species = store.species.first(where: { $0.id == proposal.speciesID }),
               let photo = species.photos.first(where: { $0.fileName == proposal.photoFileName }) {
                proposalView(proposal, species: species, photo: photo)
            } else {
                ContentUnavailableView(
                    "Nothing left to review here",
                    systemImage: "checkmark.seal",
                    description: Text(skipped.isEmpty ? "Every tag in this group is confirmed or removed." : "Only skipped tags are left.")
                )
            }

            HStack {
                Button("Show skipped again") { skipped = [] }
                    .disabled(skipped.isEmpty)
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(.all, .large)
        .frame(width: EditorLayout.reviewSheetSize.width, height: EditorLayout.reviewSheetSize.height)
    }

    private func proposalView(_ proposal: PartProposal, species: ForageSpecies, photo: SpeciesPhoto) -> some View {
        let photoURL = store.photoDirectory?.appending(path: photo.fileName)
        let check = species.markCheck(proposal.mark, on: photo)

        return HStack(alignment: .top, spacing: .medium) {
            reviewPhoto(at: photoURL, region: proposal.mark.region)

            VStack(alignment: .leading, spacing: .small) {
                VStack(alignment: .leading, spacing: .xxxSmall) {
                    Text(species.commonName)
                        .font(.title3)
                        .bold()
                    Text(species.scientificName)
                        .italic()
                        .foregroundStyle(.secondary)
                    Text("Caption: \(photo.caption)")
                        .font(.caption)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: .small) {
                        text(proposal.mark.scope.textName, partText(for: proposal.mark.scope, in: species))
                        text("Season", species.seasonDescription)
                        if !species.warnings.isEmpty {
                            text("Warnings", species.warnings.joined(separator: .newline))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                PhotoMarkRow(species: species, photo: photo, mark: proposal.mark, photoURL: photoURL) { replacement in
                    store.update(species.replacing(proposal.mark, with: replacement, onPhoto: photo.fileName))
                }
                // A new proposal is a new row: its drawing sheet must not outlive it.
                .id(photo.fileName)

                HStack {
                    Button("Open entry") {
                        dismiss()
                        onOpen(species)
                    }
                    Spacer()
                    Button("Reject", role: .destructive) {
                        store.update(species.replacing(proposal.mark, with: nil, onPhoto: photo.fileName))
                    }
                    .keyboardShortcut("d")
                    .help("The photo does not show this part, or not at the right stage (⌘D)")
                    Button("Skip") { skipped.insert(proposal) }
                        .keyboardShortcut("k")
                        .help("Decide later (⌘K)")
                    Button("Confirm") {
                        store.update(species.replacing(proposal.mark, with: proposal.mark.confirmed, onPhoto: photo.fileName))
                    }
                    .keyboardShortcut(.return)
                    .buttonStyle(.borderedProminent)
                    .disabled(!check.problems.isEmpty)
                    .help("The photo shows this part, at the stage the text asks for (⌘↩)")
                }
            }
        }
    }

    @ViewBuilder
    private func reviewPhoto(at url: URL?, region: UnitRect?) -> some View {
        if let url, let image = NSImage(contentsOf: url) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .overlay { PhotoMarkOverlay(regions: [region].compactMap(\.self)) }
                .clipShape(EditorLayout.insetShape)
                .frame(maxWidth: EditorLayout.reviewPhotoMaximumWidth, maxHeight: .infinity, alignment: .top)
        } else {
            ContentUnavailableView("The photo could not be read", systemImage: "photo")
        }
    }

    private func partText(for scope: PhotoMark.Scope, in species: ForageSpecies) -> String {
        species.partTexts.first { $0.scope == scope }?.text ?? ""
    }

    private func text(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: .xxxSmall) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(body)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
