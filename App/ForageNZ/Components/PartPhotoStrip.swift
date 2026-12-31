import DesignLibrary
import SwiftUI

/// The photos that show the part a text names, under that text.
struct PartPhotoStrip: View {
    let photos: [MarkedPhotoModel]
    /// Whether the page has lookalike cards. A photo of a part is not an identification.
    let hasLookalikes: Bool
    /// Tells this strip's photos from the same ones elsewhere on the page, for UI tests.
    let identifierPrefix: String

    var body: some View {
        if !photos.isEmpty {
            VStack(alignment: .leading, spacing: .xSmall) {
                if hasLookalikes {
                    Text("Check How to find it and Lookalikes first.")
                        .font(.footnote)
                        .italic()
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("partPhoto.lookalikeNote")
                }
                PhotoStrip(photos: photos, identifierPrefix: identifierPrefix)
            }
            .padding(.top, .xSmall)
        }
    }
}

/// A sideways row of photo cards. Tapping one opens it full screen among the others here.
struct PhotoStrip: View {
    let photos: [MarkedPhotoModel]
    let identifierPrefix: String

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: .small) {
                ForEach(photos) { photo in
                    PhotoCard(model: photo, identifier: "\(identifierPrefix).\(photo.id)") {
                        FullScreenPhotoViewer.present(photos: photos, selection: photo.id)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// One photo with the parts it shows, its caption and its credit.
private struct PhotoCard: View {
    let model: MarkedPhotoModel
    let identifier: String
    let onTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: .xxSmall) {
            Button(action: onTap) {
                BundledPhoto(fileName: model.photo.fileName)
                    .frame(width: Layout.photoWidth, height: Layout.photoHeight)
                    .clipShape(Layout.cardShape)
                    .contentShape(Layout.cardShape)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.accessibilityLabel)
            .accessibilityHint("Opens the photo full screen")
            .accessibilityIdentifier(identifier)

            ForEach(model.labels, id: \.self) { label in
                Text(label)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, .xSmall)
                    .padding(.vertical, .xxSmall)
                    .background(Color(.standardbadge), in: Layout.rowCardShape)
                    // Read out with the photo.
                    .accessibilityHidden(true)
            }

            Text(model.photo.caption)
                .font(.caption)
                // Read out with the photo.
                .accessibilityHidden(true)

            Text(model.photo.credit)
                .font(.caption)
                .foregroundStyle(.secondary)
                .italic()
        }
        .frame(width: Layout.photoWidth)
    }
}
