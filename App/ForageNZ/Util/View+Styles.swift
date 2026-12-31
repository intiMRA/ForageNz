//
//  View+Styles.swift
//  ForageNZ
//

import DesignLibrary
import SwiftUI

extension View {
    /// At least the minimum tap height, tappable across its whole frame.
    func tapTarget() -> some View {
        self.frame(minHeight: Layout.minimumTapHeight)
            .contentShape(.rect)
    }

    /// A glass panel floating over the map, inset from the screen edges.
    func floatingPanel() -> some View {
        self.padding(.all, .medium)
            .conditionalGlass(in: Layout.cardShape)
            .padding(.all, .medium)
    }
}

extension Image {
    /// A glyph beside text that already says what it means, so VoiceOver skips it.
    func decorativeIcon(size: IconSize, color: Color) -> some View {
        self.icon(size: size, color: color)
            .accessibilityHidden(true)
    }
}
