import DesignLibrary
import SwiftUI

/// Offered the first time the photo suggestions open on this phone.
struct PhotoSuggestionDownloadView: View {
    let bytes: Int64?
    let message: String?
    let onDownload: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: .medium) {
            Text(explanation)
                .font(.body)
                .accessibilityIdentifier("photoSuggestion.downloadExplanation")

            if let message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("photoSuggestion.downloadMessage")
            }

            Button(action: onDownload) {
                Text(message == nil ? "Download" : "Try again")
                    .frame(maxWidth: .infinity, minHeight: Layout.minimumTapHeight)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("photoSuggestion.download")

            Spacer()
        }
        .padding(.all, .medium)
        .navigationTitle("Download photo suggestions")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var explanation: LocalizedStringResource {
        guard let bytes else { return PhotoSuggestionCopy.downloadExplanationSizeUnknown }
        return PhotoSuggestionCopy.downloadExplanation(size: ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
    }
}

struct PhotoSuggestionDownloadProgressView: View {
    let progress: IdentifierDownloadProgress
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: .medium) {
            ProgressView(value: progress.fraction) {
                Text("Downloading")
            } currentValueLabel: {
                Text("\(Self.size(progress.completedBytes)) of \(Self.size(progress.totalBytes))")
            }
            .accessibilityIdentifier("photoSuggestion.downloadProgress")

            Text(PhotoSuggestionCopy.downloadKeepOpen)
                .font(.callout)
                .foregroundStyle(.secondary)

            Button(role: .cancel, action: onCancel) {
                Text("Stop download")
                    .frame(minHeight: Layout.minimumTapHeight)
                    .contentShape(.rect)
            }
                .accessibilityIdentifier("photoSuggestion.stopDownload")

            Spacer()
        }
        .padding(.all, .medium)
        .navigationTitle("Download photo suggestions")
        .navigationBarTitleDisplayMode(.inline)
    }

    private static func size(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
