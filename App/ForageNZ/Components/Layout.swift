import DesignLibrary
import SwiftUI

/// Layout values that have no DesignLibrary token.
enum Layout {
    static let cardCornerRadius: CGFloat = 12

    /// Width of the leading icon gutter in a species row, so names align down the list.
    static let rowIconWidth: CGFloat = 28

    /// The drawn classification artwork inside a chip. The art is 24pt, sized for the row
    /// gutter; a chip sits at caption size and needs it brought down to the text.

    /// The smallest height for a tappable control: Apple's 44pt minimum hit target. Also the
    /// height of the system search field, which the app's own search bar matches.
    static let minimumTapHeight: CGFloat = 44

    /// A card row in a `List`: the screen's side margin, and a small gap between cards.
    static let cardListRowInsets = EdgeInsets(
        top: CommonPadding.xxSmall.rawValue,
        leading: CommonPadding.medium.rawValue,
        bottom: CommonPadding.xxSmall.rawValue,
        trailing: CommonPadding.medium.rawValue
    )

    /// The basket on the launch screen and the loading screen after it: the width
    /// `LaunchScreen.storyboard` gives it, so the two draw it the same size.
    static let launchLogoWidth: CGFloat = 200

    static let bannerBackgroundOpacity: Double = 0.12

    static let cardBackgroundOpacity: Double = 0.4

    /// Identification photo card. Wide enough to show a leaf margin, short enough that
    /// several fit on screen at once.
    static let photoWidth: CGFloat = CommonSizes.large.rawValue
    static let photoHeight: CGFloat = 150

    static var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cardCornerRadius)
    }

    /// List cards — a species row and a lookalike card — are drawn tighter than a photo or a
    /// banner. Kept distinct from `cardCornerRadius` rather than unified, because the two
    /// radii were chosen against different content.
    static let rowCardCornerRadius: CGFloat = 8

    static var rowCardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: rowCardCornerRadius)
    }

    /// The square thumbnail on a list card.
    static let thumbnailSize: CGFloat = 100


    /// Drop shadow shared by every list card.
    static let cardShadowRadius: CGFloat = 1

    /// Longest edge, in pixels, to decode a catalogue photo at for the identification strip —
    /// `photoWidth` at 3× with room to spare, so it stays sharp without decoding the file
    /// whole. See `BundledPhoto.loadedImage` for why decoding whole is not an option.
    static let photoDecodePixelSize = 720

    /// The same, for the square thumbnail on a list card.
    static let thumbnailDecodePixelSize = 360

    /// The same, for the full-screen zoomable viewer: the largest photo the catalogue holds
    /// (older files run to 1400 px), so every file decodes at its own size and zooming shows
    /// all the detail it has. A thumbnail decode never upscales, so smaller files are unharmed.
    static let fullScreenPhotoDecodePixelSize = 1400

    /// How far the full-screen viewer zooms in past fit-to-screen.
    static let fullScreenPhotoMaximumZoom: CGFloat = 5

    /// Lifts a find's pin off the map. Wider than a card's, which sits on a plain backdrop.
    static let findPinShadowRadius: CGFloat = 3

    /// How much the selected find's pin grows, so it stands out from its neighbours.
    static let selectedFindPinScale: CGFloat = 1.3

    /// One icon in the list-icon picker: the minimum tap target, so the grid stays tappable
    /// with thousands of icons packed into it.
    static let listSymbolCellSize: CGFloat = 44

    /// A photo chosen for the photo suggestions: three fit across the narrowest phone.
    static let chosenPhotoSize: CGFloat = 80

    /// The same at 3×, so the thumbnail decodes sharp without decoding the camera's full frame.
    static let chosenPhotoDecodeSize: CGFloat = 240
}
