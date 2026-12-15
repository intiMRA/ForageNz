import DesignLibrary
import SwiftUI

/// One entry, split across tabs.
///
/// A single scrolling form buried the photo importer ten sections down. Tabs keep every
/// part one click away, and each tab carries its own blocking-issue count so it's obvious
/// where the gaps are without opening them.
struct SpeciesEditorView: View {
    let species: ForageSpecies
    /// The entry's validation issues, from the store's cache.
    let issues: [ValidationIssue]
    /// Every id in the open catalogue, for the lookalike and partner page pickers.
    let speciesIDs: [String]
    let photoDirectory: URL?
    /// Where the photo fetcher's candidates wait, when there are any.
    let stagingDirectory: URL?
    /// The catalogue on disk, which the photo fetcher reads when asked for more candidates.
    let catalogueURL: URL?
    /// Where the catalogue's photos come from.
    let region: CatalogueSettings.Region
    let onChange: (ForageSpecies) -> Void
    /// The file is not deleted here; the store deletes it when the catalogue is saved.
    let onRemovePhoto: (SpeciesPhoto) -> Void

    @State private var tab: EditorTab = .entry

    var body: some View {
        VStack(spacing: .empty) {
            Picker("Section", selection: $tab) {
                ForEach(EditorTab.allCases) { candidate in
                    Text(label(for: candidate)).tag(candidate)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, .medium)
            .padding(.vertical, .small)

            Divider()

            Form {
                switch tab {
                case .entry: entryTab
                case .photos: photosTab
                case .safety: safetyTab
                case .provenance: provenanceTab
                }

                let tabIssues = issues.filter { tab.owns(field: $0.field) }
                if !tabIssues.isEmpty {
                    Section("Still to fill in here") {
                        ForEach(tabIssues) { issue in
                            HStack(alignment: .firstTextBaseline, spacing: .xSmall) {
                                Image(systemName: issue.severity == .blocking
                                    ? "exclamationmark.circle.fill" : "info.circle")
                                    .foregroundStyle(issue.severity == .blocking ? .red : .secondary)
                                Text(issue.message)
                                Spacer(minLength: CommonPadding.empty.rawValue)
                                Text(issue.label)
                                    .font(.caption)
                                    .monospaced()
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .navigationTitle(species.commonName.isEmpty ? "Untitled species" : species.commonName)
        .navigationSubtitle(species.id)
    }

    private func label(for tab: EditorTab) -> String {
        let blocking = issues.count { $0.severity == .blocking && tab.owns(field: $0.field) }
        return blocking == 0 ? tab.title : "\(tab.title) (\(blocking))"
    }

    // MARK: - Tabs

    @ViewBuilder
    private var entryTab: some View {
        Section("Names") {
            LabelledField("Common name", text: binding(\.commonName) { $0.with(commonName: $1) })
            LabelledField("Te reo Māori name", text: optionalBinding(\.maoriName) { $0.with(maoriName: $1) })
            LabelledField(
                "Scientific name",
                text: binding(\.scientificName) { $0.with(scientificName: $1) },
                italic: true
            )
        }

        Section("Classification") {
            Picker("Group", selection: binding(\.group) { $0.with(group: $1) }) {
                ForEach(ForageGroup.allCases) { Text($0.displayName).tag($0) }
            }
            Picker("Origin", selection: binding(\.origin) { $0.with(origin: $1) }) {
                ForEach(ForageOrigin.allCases) { Text($0.displayName).tag($0) }
            }
            Picker("Caution", selection: binding(\.caution) { $0.with(caution: $1) }) {
                ForEach(CautionLevel.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            Toggle("Draft — hidden from the app until finished", isOn: binding(\.draft) { $0.with(draft: $1) })
        }

        Section {
            MonthPicker(months: species.months) { onChange(species.with(months: $0)) }
        } header: {
            Text("Season")
        } footer: {
            Text("Shows in the app as “\(species.seasonDescription)”. Leave every month off for year-round.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("Description") {
            LabelledField(
                "Summary",
                text: binding(\.summary.text) { $0.with(summary: $0.summary.with(text: $1)) },
                lines: 2...4,
                help: "One line. It's the subtitle in every list."
            )
            LabelledField("Habitat", text: binding(\.habitat.text) { $0.with(habitat: $0.habitat.with(text: $1)) }, lines: 3...8)
            LabeledContent("Where it grows") {
                HabitatPicker(habitats: species.habitats) { onChange(species.with(habitats: $0)) }
            }
            LabelledField(
                "Identification",
                text: binding(\.identification.text) { $0.with(identification: $0.identification.with(text: $1)) },
                lines: 4...12,
                help: "What to check in the field."
            )
        }

        Section {
            AssociationEditor(associations: species.associations, owner: species.id, speciesIDs: speciesIDs) {
                onChange(species.with(associations: $0))
            }
        } header: {
            Text("Grows with")
        } footer: {
            Text("Only partners this species needs — a root partner, host or parasite, or the one tree whose dead wood it rots. Add the reverse link on the partner's entry too.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("Use") {
            LabelledField(
                "Edible parts",
                text: binding(\.edibleParts.text) { $0.with(edibleParts: $0.edibleParts.with(text: $1)) },
                lines: 2...6,
                help: species.caution.isHarvestable
                    ? nil
                    : "Must say exactly “\(ForageSpecies.noEdibleParts)” for a \(species.caution == .doNotEat ? "do-not-eat" : species.caution == .notFood ? "not-food" : "psychoactive") entry."
            )
            LabelledField(
                "Preparation",
                text: binding(\.preparation.text) { $0.with(preparation: $0.preparation.with(text: $1)) },
                lines: 3...8
            )
        }

        Section {
            LabeledContent("Planned") {
                HStack(spacing: .small) {
                    ForEach(UseKind.allCases) { kind in
                        Toggle(isOn: Binding(
                            get: { species.plannedUses.contains(kind) },
                            set: { isOn in
                                let next = UseKind.allCases.filter {
                                    $0 == kind ? isOn : species.plannedUses.contains($0)
                                }
                                onChange(species.with(plannedUses: next))
                            }
                        )) {
                            Text(kind.displayName)
                        }
                        .toggleStyle(.checkbox)
                    }
                }
            }
            UseEditor(uses: species.uses) { onChange(species.with(uses: $0)) }
        } header: {
            Text("Other uses")
        } footer: {
            Text("Fibre, dye, craft and cosmetics — never medicinal. Every part and method needs its source; cosmetics make no medical claim. An entry with a planned or written use stays a draft until reviewed.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var photosTab: some View {
        Section {
            PhotoSectionView(
                species: species,
                photoDirectory: photoDirectory,
                stagingDirectory: stagingDirectory,
                catalogueURL: catalogueURL,
                region: region,
                onChange: onChange,
                onRemovePhoto: onRemovePhoto
            )
        } footer: {
            Text("Photos ship inside the app: each stays under \(CataloguePhotos.maximumBytesPerPhoto / 1024) KB. Imports are downscaled and re-encoded automatically.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var safetyTab: some View {
        Section {
            LookalikeEditor(lookalikes: species.lookalikes, owner: species.id, speciesIDs: speciesIDs) { onChange(species.with(lookalikes: $0)) }
        } header: {
            Text("Lookalikes")
        } footer: {
            Text("The field-critical part. Give a difference someone can check while holding the plant.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section {
            FieldCheckEditor(
                checks: species.checks,
                lookalikes: species.lookalikes,
                defaultSources: species.identification.sources
            ) { onChange(species.with(checks: $0)) }
        } header: {
            Text("Before you eat")
        } footer: {
            Text("One feature per check, restated from a sourced sentence on this page with its credit. Every deadly lookalike needs a check that rules it out.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("Warnings") {
            StringListEditor(
                values: species.warnings,
                addLabel: "Add warning",
                placeholder: "What will hurt someone, and how",
                lines: 2...6
            ) { onChange(species.with(warnings: $0)) }
        }

        Section("Harvesting & tikanga") {
            LabelledField(
                "Guidance",
                text: optionalBinding(\.harvestEthics?.text) { species, text in
                    species.with(harvestEthics: text.map { species.harvestEthics?.with(text: $0) ?? SourcedText($0) })
                },
                lines: 3...8,
                help: species.origin.isIndigenous ? "Required for native and endemic species." : nil
            )
        }
    }

    @ViewBuilder
    private var provenanceTab: some View {
        Section {
            StringListEditor(
                values: species.sources,
                addLabel: "Add source",
                placeholder: "Langlands, Foraging New Zealand (2024), p. 112",
                lines: 1...3
            ) { onChange(species.with(sources: $0)) }
        } header: {
            Text("Sources")
        } footer: {
            Text("Book and page. An entry with no source shows a “not yet checked” banner in the app.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section {
            LabelledField(
                "Still owed",
                text: optionalBinding(\.sourcingNote) { $0.with(sourcingNote: $1) },
                lines: 2...4,
                help: "What this entry is still owed, and by whom."
            )
        } header: {
            Text("Sourcing")
        } footer: {
            Text("For example a book to check, or safety text a person still has to write.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("Recipes") {
            RecipeEditor(recipes: species.recipes) { onChange(species.with(recipes: $0)) }
        }
    }

    // MARK: - Bindings

    private func binding<Value>(
        _ keyPath: KeyPath<ForageSpecies, Value>,
        _ apply: @escaping (ForageSpecies, Value) -> ForageSpecies
    ) -> Binding<Value> {
        Binding(
            get: { species[keyPath: keyPath] },
            set: { onChange(apply(species, $0)) }
        )
    }

    private func optionalBinding(
        _ keyPath: KeyPath<ForageSpecies, String?>,
        _ apply: @escaping (ForageSpecies, String?) -> ForageSpecies
    ) -> Binding<String> {
        Binding(
            get: { species[keyPath: keyPath] ?? "" },
            set: { onChange(apply(species, $0.isEmpty ? nil : $0)) }
        )
    }
}

/// Which tab owns a validation field, so each tab can report its own gaps.
enum EditorTab: String, CaseIterable, Identifiable {
    case entry
    case photos
    case safety
    case provenance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .entry: "Entry"
        case .photos: "Photos"
        case .safety: "Safety"
        case .provenance: "Sources"
        }
    }

    /// Exhaustive on purpose: a new `ValidationField` that no tab claims is a compile error,
    /// not an issue the editor silently never shows.
    static func tab(owning field: ValidationField) -> EditorTab {
        switch field {
        case .id, .commonName, .scientificName, .summary, .habitat, .habitats, .identification,
             .associations, .edibleParts, .preparation, .caution, .months, .uses:
            .entry
        case .photos:
            .photos
        case .lookalikes, .checks, .warnings, .harvestEthics:
            .safety
        case .sources, .sourcingNote, .recipes:
            .provenance
        }
    }

    func owns(field: ValidationField) -> Bool {
        Self.tab(owning: field) == self
    }
}
