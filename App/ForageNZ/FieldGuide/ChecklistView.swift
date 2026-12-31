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
        ScrollView {
            VStack(alignment: .leading) {
                    Text("Tick a point only once you have checked it on the plant in front of you.")
                    .padding(.bottom, .xxxSmall)
                
                    Text("\(viewModel.checked.count) of \(viewModel.model.itemCount) checked")
                    .font(.footnote)
                        .accessibilityIdentifier("checklist.progress")
                        .padding(.bottom, .xSmall)
                
                ForEach(viewModel.model.sections) { section in
                    VStack(alignment: .leading){
                        SectionHeader(image: section.kind.image, title: section.kind.displayName)
                        ForEach(section.items) { item in
                            row(item)
                        }
                        Divider()
                    }
                }
                
                if viewModel.isComplete {
                    completion
                }
            }
            .padding(.horizontal, .medium)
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
                (isChecked ? Image(.check) : Image(systemName: "circle"))
                    .icon(size: .standard, color: isChecked ? .accent : .secondary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: .xxSmall) {
                    if let lookalike = item.lookalike {
                        HStack {
                            lookalike.risk.badgeIcon.image
                                .icon(size: .standard, color: isChecked ? .accent : .primary)
                            Text("Not \(lookalike.name)")
                                .foregroundStyle(isChecked ? .accent : .secondary)
                            
                        }
                    }
                    Text(item.text)
                        .font(.callout)
                        .foregroundStyle(isChecked ? .accent : .secondary)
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
