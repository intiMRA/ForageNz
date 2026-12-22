import DesignLibrary
import SwiftUI

/// The parts one photo shows: tag one from the page's own words, circle it, confirm it.
struct PhotoMarksEditor: View {
    let species: ForageSpecies
    let photo: SpeciesPhoto
    let photoURL: URL?
    let onChange: (ForageSpecies) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: .xSmall) {
            ForEach(Array(photo.marks.enumerated()), id: \.offset) { _, mark in
                PhotoMarkRow(species: species, photo: photo, mark: mark, photoURL: photoURL) { replacement in
                    onChange(species.replacing(mark, with: replacement, onPhoto: photo.fileName))
                }
            }

            if !scopes.isEmpty {
                Menu("Tag part", systemImage: "tag") {
                    ForEach(scopes, id: \.self) { scope in
                        Section(scope.textName) {
                            ForEach(phrases(for: scope), id: \.self) { phrase in
                                Button(phrase.label) { add(phrase.label, scope: scope) }
                            }
                            Button("Other…") { add("", scope: scope) }
                        }
                    }
                }
                .fixedSize()
                .disabled(!photo.licenceAllowsMarks)
                .help(photo.licenceAllowsMarks
                    ? "Say which part this photo shows, in the page's own words"
                    : "This photo's licence doesn't clearly allow marking")
            }
        }
    }

    private var scopes: [PhotoMark.Scope] {
        species.partTexts.map(\.scope)
    }

    private func phrases(for scope: PhotoMark.Scope) -> [PartPhrase] {
        species.partTexts.first { $0.scope == scope }.map { PartText($0.text).phrases } ?? []
    }

    private func add(_ part: String, scope: PhotoMark.Scope) {
        let photos = species.photos.map { other in
            other.fileName == photo.fileName ? other.with(marks: other.marks + [PhotoMark(scope: scope, part: part)]) : other
        }
        onChange(species.with(photos: photos))
    }
}

/// One mark: its part, its ellipse, what is wrong with it, and whether a person has confirmed it.
struct PhotoMarkRow: View {
    let species: ForageSpecies
    let photo: SpeciesPhoto
    let mark: PhotoMark
    let photoURL: URL?
    /// `nil` removes the mark.
    let onChange: (PhotoMark?) -> Void

    @State private var isDrawing = false

    private var check: PhotoMarkCheck { species.markCheck(mark, on: photo) }

    var body: some View {
        VStack(alignment: .leading, spacing: .xxxSmall) {
            HStack(spacing: .xSmall) {
                Text(mark.scope.textName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Part, in the page's own words", text: Binding(
                    get: { mark.part },
                    set: { onChange(mark.with(part: $0)) }
                ))
                .textFieldStyle(.roundedBorder)

                Button(mark.region == nil ? "Circle…" : "Edit circle…") { isDrawing = true }
                    .disabled(photoURL == nil)

                if mark.reviewed {
                    Label("Confirmed", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                } else {
                    Button("Confirm") { onChange(mark.confirmed) }
                        .disabled(!check.problems.isEmpty)
                        .help("The photo shows this part, at the stage the text asks for")
                }

                Button {
                    onChange(nil)
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .help("Remove this tag")
                .accessibilityLabel("Remove this tag")
            }

            PhotoMarkCheckView(check: check)
        }
        .sheet(isPresented: $isDrawing) {
            if let photoURL {
                MarkRegionSheet(photoURL: photoURL, part: mark.part, region: mark.region) {
                    onChange(mark.with(region: $0))
                }
            }
        }
    }
}

/// Why a mark cannot be confirmed, and what to look at again before confirming it.
struct PhotoMarkCheckView: View {
    let check: PhotoMarkCheck

    var body: some View {
        ForEach(check.problems, id: \.self) { problem in
            Label(problem, systemImage: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        ForEach(check.doubts, id: \.self) { doubt in
            Label(doubt, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
