import DesignLibrary
import SwiftUI

/// The "Before you eat" sheet: every check on the species page, ticked one by one with the
/// plant in hand. Finishing it never says the plant is safe, only that the guide's checks are done.
struct ChecklistView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel: ChecklistViewModel

    init(model: ChecklistModel) {
        _viewModel = State(initialValue: ChecklistViewModel(model: model))
    }

    var body: some View {
        List {
            Section {
                Text("Tick a point only once you have checked it on the plant in front of you.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } footer: {
                Text("\(viewModel.checked.count) of \(viewModel.model.itemCount) checked")
                    .accessibilityIdentifier("checklist.progress")
            }

            ForEach(viewModel.model.sections) { section in
                Section {
                    ForEach(section.items) { item in
                        row(item)
                    }
                } header: {
                    Text(section.kind.displayName)
                }
            }

            if viewModel.isComplete {
                completion
            }
        }
        .navigationTitle("Before you eat")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
    }

    private func row(_ item: ChecklistModel.Item) -> some View {
        let isChecked = viewModel.isChecked(item.id)
        return Button {
            viewModel.toggle(item.id)
        } label: {
            HStack(alignment: .top, spacing: .small) {
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .icon(size: .standard, color: isChecked ? .accent : .secondary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: .xxSmall) {
                    if let lookalike = item.lookalike {
                        Badge(
                            image: lookalike.risk.badgeIcon,
                            title: "Not \(lookalike.name)",
                            size: .small,
                            color: lookalike.risk.tintColor,
                            forgroundColor: lookalike.risk.badgeForeground,
                            fontWeight: .regular
                        )
                    }
                    Text(item.text)
                        .font(.callout)
                        .foregroundStyle(.primary)
                }
            }
            .frame(minHeight: Layout.minimumTapHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
        .accessibilityIdentifier("checklist.item.\(item.id)")
    }

    private var completion: some View {
        Section {
            VStack(alignment: .leading, spacing: .xSmall) {
                Text("You've checked everything this guide lists. If any check was uncertain, don't eat it.")
                    .font(.callout)
                    .bold()
                if let callURL = PoisonsCentre.callURL {
                    Link("If you suspect poisoning, call the National Poisons Centre on \(PoisonsCentre.displayNumber).", destination: callURL)
                        .font(.footnote)
                }
            }
            .accessibilityIdentifier("checklist.complete")
        }
    }
}
