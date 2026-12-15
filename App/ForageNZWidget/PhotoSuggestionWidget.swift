import DesignLibrary
import SwiftUI
import WidgetKit

struct PhotoSuggestionWidget: Widget {
    static let kind = "PhotoSuggestion"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: PhotoSuggestionProvider()) { _ in
            PhotoSuggestionWidgetView()
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(WidgetLink.photoSuggestions.url)
        }
        .configurationDisplayName("Photo suggestion")
        .description("Opens the camera to suggest what a plant might be. It never identifies one.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct PhotoSuggestionControl: ControlWidget {
    static let kind = "PhotoSuggestionControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenPhotoSuggestionsIntent()) {
                Label("Photo suggestion", systemImage: "camera.viewfinder")
            }
        }
        .displayName("Photo suggestion")
        .description("Opens ForageNZ's camera for photo suggestions.")
    }
}

struct PhotoSuggestionEntry: TimelineEntry {
    let date: Date
}

/// Nothing on the widget changes, so one entry serves for good.
struct PhotoSuggestionProvider: TimelineProvider {
    func placeholder(in context: Context) -> PhotoSuggestionEntry {
        PhotoSuggestionEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (PhotoSuggestionEntry) -> Void) {
        completion(PhotoSuggestionEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PhotoSuggestionEntry>) -> Void) {
        completion(Timeline(entries: [PhotoSuggestionEntry(date: .now)], policy: .never))
    }
}

struct PhotoSuggestionWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "camera.viewfinder")
                .icon(size: .large, color: .primary)
                .accessibilityLabel("Photo suggestion")
        default:
            VStack(alignment: .leading, spacing: .xSmall) {
                Image(systemName: "camera.viewfinder")
                    .icon(size: .large, color: .accentColor)
                    .accessibilityHidden(true)
                Spacer()
                Text("Photo suggestion")
                    .font(.headline)
                Text("Point at a plant")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
