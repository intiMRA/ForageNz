import DesignLibrary
import SwiftUI

/// A search field drawn by the app rather than by `.searchable`, so it can carry a trailing
/// accessory — the photo button in the field guide. `.searchable` offers no slot inside its
/// field, and inside the app's `TabView` its toolbar placement is taken by the tab bar.
///
/// Pin it over a scroll view with `.safeAreaInset(edge: .top)`, not `.safeAreaBar`: with a
/// `safeAreaBar` the focus state never reads true, even with the keyboard up and whether the
/// bar or the screen owns it (checked 09–10/12/2026 on iOS 26.3), so the bar never heard
/// that editing had ended and Cancel did nothing. The clear button shows while there is text,
/// and Cancel while editing.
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
                            // The icon sits at the trailing edge of its tap area, next to the
                            // accessory; centred, the area's width read as a gap between them.
                            .frame(minWidth: Layout.minimumTapHeight, minHeight: Layout.minimumTapHeight, alignment: .trailing)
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
                // On glass like the field: the bar floats over the rows, and bare text is lost
                // against them (owner 10/12/2026).
                Button {
                    isFocused = false
                    isEditing = false
                } label: {
                    Text("Cancel")
                        .padding(.horizontal, .medium)
                        .frame(minHeight: Layout.minimumTapHeight)
                        .contentShape(.capsule)
                }
                .conditionalGlass(in: Capsule(), isInteractive: true)
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        // Focus goes for a sheet, a pushed page, a scroll, Return or the user hiding the
        // keyboard; each of those ends editing. The keyboard's own notifications are not
        // used: with a hardware keyboard the system reports the keyboard hiding as the field
        // takes focus, which ends editing the moment it begins (owner 10/12/2026).
        .onChange(of: isFocused) { _, focused in
            if !focused {
                isEditing = false
            }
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
