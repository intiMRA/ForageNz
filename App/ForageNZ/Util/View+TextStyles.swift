//
//  View+TextStyles.swift
//  ForageNZ
//

import SwiftUI

/// The app's repeated text treatments, named for what they are. DesignLibrary has no
/// typography tokens, so they live here.
extension View {
    /// Small italic grey text: a caveat, credit or aside under the main text.
    func noteStyle(_ font: Font = .footnote) -> some View {
        self.font(font)
            .italic()
            .foregroundStyle(.secondary)
    }

    /// Bold italic label for a block of notes, grey unless a caution colour is given.
    func noteHeadingStyle(color: Color = .secondary) -> some View {
        self.font(.footnote)
            .italic()
            .bold()
            .foregroundStyle(color)
    }

    func secondaryTextStyle(_ font: Font) -> some View {
        self.font(font)
            .foregroundStyle(.secondary)
    }

    func emphasisedStyle(_ font: Font) -> some View {
        self.font(font)
            .bold()
    }
}
