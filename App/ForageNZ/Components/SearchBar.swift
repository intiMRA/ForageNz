import DesignLibrary
import SwiftUI

/// A search field drawn by the app rather than by `.searchable`, so it can carry a trailing
/// accessory — the photo button in the field guide. `.searchable` offers no slot inside its
/// field, and inside the app's `TabView` its toolbar placement is taken by the tab bar.
///
/// Pin it over a scroll view with `.safeAreaBar(edge: .top)`. The clear button shows while
/// there is text, and Cancel while editing.
///
/// The text field is only on screen while editing; otherwise a placeholder showing the query
/// stands in for it. UIKit gives the first responder back to a screen when a sheet over it
/// closes, so a field that stayed on screen would bring the keyboard back up over the tab bar
/// after, say, adding a species to a new list. `.searchable` avoids that inside UIKit; this is
/// the same approach as the Wellington Events app's search bar.
struct SearchBar<Accessory: View>: View {
    @Binding var text: String
    let prompt: LocalizedStringResource
    /// Identifies the text field; the placeholder gets the same with a `.placeholder` suffix.
    let accessibilityIdentifier: String
    @ViewBuilder let accessory: () -> Accessory

    @State private var isEditing = false
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: .small) {
            HStack(spacing: .xSmall) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                if isEditing {
                    field
                } else {
                    placeholder
                }
                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .frame(minWidth: Layout.minimumTapHeight, minHeight: Layout.minimumTapHeight)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel(Text("Clear search"))
                }
                accessory()
                    .labelStyle(.iconOnly)
            }
            .padding(.horizontal, .medium)
            .frame(minHeight: Layout.minimumTapHeight)
            .conditionalGlass(in: Capsule(), isInteractive: true)

            if isEditing {
                Button("Cancel") {
                    isFocused = false
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .onChange(of: isFocused) { _, focused in
            if !focused {
                isEditing = false
            }
        }
        // The keyboard goes away for a sheet, a pushed page, a scroll or the user hiding it;
        // each of those ends editing.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isFocused = false
        }
        .animation(.default, value: isEditing)
        .animation(.default, value: text.isEmpty)
    }

    private var field: some View {
        TextField(text: $text, prompt: Text(prompt)) {
            Text(prompt)
        }
        .focused($isFocused)
        .submitLabel(.search)
        .autocorrectionDisabled()
        .onAppear { isFocused = true }
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    private var placeholder: some View {
        Button {
            isEditing = true
        } label: {
            Text(text.isEmpty ? String(localized: prompt) : text)
                .foregroundStyle(text.isEmpty ? .secondary : .primary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: Layout.minimumTapHeight, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(prompt))
        .accessibilityValue(Text(text))
        .accessibilityIdentifier("\(accessibilityIdentifier).placeholder")
    }
}
