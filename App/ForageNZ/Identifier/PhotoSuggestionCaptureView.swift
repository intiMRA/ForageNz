import DesignLibrary
import OSLog
import PhotosUI
import SwiftUI

/// One to three photos of the same thing, from the camera or the library.
struct PhotoSuggestionCaptureView: View {
    let suggestions: PhotoSuggestionStore
    let message: String?
    let onSuggest: () -> Void

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showsCamera = false
    /// Why the camera could not open, for the alert; `nil` when there is nothing to say.
    @State private var blockedCamera: CameraAccess?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: .medium) {
                Text(PhotoSuggestionCopy.photosInstruction)
                    .font(.body)

                if !suggestions.photos.isEmpty {
                    HStack(spacing: .xSmall) {
                        ForEach(Array(suggestions.photos.enumerated()), id: \.element.id) { index, photo in
                            ChosenPhotoThumbnail(photo: photo, number: index + 1, count: suggestions.photos.count) {
                                suggestions.removePhoto(photo.id)
                            }
                        }
                    }
                }

                if suggestions.canAddPhotos {
                    addButtons
                }

                if let message {
                    Text(message)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("photoSuggestion.photoMessage")
                }

                Button(action: onSuggest) {
                    Text("Suggest matches")
                        .frame(maxWidth: .infinity, minHeight: Layout.minimumTapHeight)
                }
                .buttonStyle(.borderedProminent)
                .disabled(suggestions.photos.isEmpty)
                .accessibilityIdentifier("photoSuggestion.suggest")
            }
            .padding(.all, .medium)
        }
        .navigationTitle("Add photos")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: pickerItems) {
            guard !pickerItems.isEmpty else { return }
            await add(pickerItems)
            pickerItems = []
        }
        .fullScreenCover(isPresented: $showsCamera) {
            CameraCapture { data in
                guard let data else { return suggestions.reportUnreadablePhoto() }
                suggestions.addPhoto(data)
            }
            .ignoresSafeArea()
        }
        .alert(
            "Camera unavailable",
            isPresented: Binding(get: { blockedCamera != nil }, set: { if !$0 { blockedCamera = nil } }),
            presenting: blockedCamera
        ) { access in
            if access == .off {
                OpenSettingsButton()
            }
            Button("OK", role: .cancel) {}
        } message: { access in
            Text(access == .off ? PhotoSuggestionCopy.cameraOff : PhotoSuggestionCopy.cameraRestricted)
        }
    }

    private func openCamera() async {
        let access = await suggestions.cameraAccess()
        switch access {
        case .granted: showsCamera = true
        case .off, .restricted: blockedCamera = access
        }
    }

    private var addButtons: some View {
        HStack(spacing: .small) {
            if CameraCapture.isAvailable {
                Button {
                    Task { await openCamera() }
                } label: {
                    Label("Take a photo", systemImage: "camera")
                        .frame(minHeight: Layout.minimumTapHeight)
                }
                .buttonStyle(.bordered)
            }

            PhotosPicker(
                selection: $pickerItems,
                maxSelectionCount: suggestions.remainingPhotoSlots,
                matching: .images
            ) {
                Label("Choose photos", systemImage: "photo.on.rectangle")
                    .frame(minHeight: Layout.minimumTapHeight)
            }
            .buttonStyle(.bordered)
        }
    }

    private static let logger = Logger(subsystem: Logging.subsystem, category: "photoSuggestions")

    private func add(_ items: [PhotosPickerItem]) async {
        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    suggestions.reportUnreadablePhoto()
                    continue
                }
                suggestions.addPhoto(data)
            } catch {
                guard !Task.isCancelled else { return }
                Self.logger.error("Photo from the library unreadable: \(String(describing: error), privacy: .public)")
                suggestions.reportUnreadablePhoto()
            }
        }
    }
}

private struct ChosenPhotoThumbnail: View {
    let photo: ChosenPhoto
    /// Its place among the chosen photos, so VoiceOver can tell the remove buttons apart.
    let number: Int
    let count: Int
    let onRemove: () -> Void

    @State private var image: UIImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color.secondary.opacity(Layout.cardBackgroundOpacity)
                }
            }
            .frame(width: Layout.chosenPhotoSize, height: Layout.chosenPhotoSize)
            .clipShape(Layout.rowCardShape)
            .accessibilityElement()
            .accessibilityLabel(Text("Photo \(number) of \(count)"))

            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .icon(size: .standard, color: .primary)
                    .frame(width: Layout.minimumTapHeight, height: Layout.minimumTapHeight)
                    .contentShape(.rect)
            }
            .accessibilityLabel(Text("Remove photo \(number) of \(count)"))
        }
        .task(id: photo.id) {
            let size = CGSize(width: Layout.chosenPhotoDecodeSize, height: Layout.chosenPhotoDecodeSize)
            image = await UIImage(data: photo.data)?.byPreparingThumbnail(ofSize: size)
        }
    }
}
