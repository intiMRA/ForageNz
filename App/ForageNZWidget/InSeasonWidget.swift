import DesignLibrary
import SwiftUI
import UIKit
import WidgetKit

/// What's worth looking for this month, from the snapshot the app writes. Do-not-eat and
/// year-round species are never in it (see `InSeasonSnapshotWriter`).
struct InSeasonWidget: Widget {
    static let kind = "InSeason"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: InSeasonProvider()) { entry in
            InSeasonWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("In season")
        .description("Wild food worth looking for this month.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

struct InSeasonEntry: TimelineEntry {
    let date: Date
    let month: ForageMonth
    let species: [InSeasonSnapshot.Species]
    /// `false` until the app has run once and written the snapshot.
    let hasSnapshot: Bool
}

struct InSeasonProvider: TimelineProvider {
    /// One entry a day, so the small widget moves on to another species each morning.
    private static let daysPerTimeline = 14

    func placeholder(in context: Context) -> InSeasonEntry {
        InSeasonEntry(date: .now, month: ForageMonth.containing(.now), species: [], hasSnapshot: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (InSeasonEntry) -> Void) {
        completion(entry(for: .now, family: context.family, snapshot: Self.loadSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<InSeasonEntry>) -> Void) {
        let snapshot = Self.loadSnapshot()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let dates = [Date.now] + (1..<Self.daysPerTimeline).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        completion(Timeline(entries: dates.map { entry(for: $0, family: context.family, snapshot: snapshot) }, policy: .atEnd))
    }

    private func entry(for date: Date, family: WidgetFamily, snapshot: InSeasonSnapshot?) -> InSeasonEntry {
        let month = ForageMonth.containing(date)
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        let species = snapshot?.featured(in: month, day: day, count: Self.speciesCount(for: family)) ?? []
        return InSeasonEntry(date: date, month: month, species: species, hasSnapshot: snapshot != nil)
    }

    private static func speciesCount(for family: WidgetFamily) -> Int {
        switch family {
        case .systemSmall: 1
        case .systemMedium: 3
        case .systemLarge: 6
        default: 3
        }
    }

    /// `nil` before the app has written one; the widget then asks for the app to be opened.
    private static func loadSnapshot() -> InSeasonSnapshot? {
        guard let url = InSeasonSnapshot.containerURL?.appending(path: InSeasonSnapshot.fileName),
              let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(InSeasonSnapshot.self, from: data)
    }
}

struct InSeasonWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: InSeasonEntry

    private static let largeColumnCount = 2

    var body: some View {
        if !entry.hasSnapshot {
            Text("Open ForageNZ once to see what's in season.")
                .font(.footnote)
                .widgetURL(WidgetLink.inSeason.url)
        } else if entry.species.isEmpty {
            Text("Nothing listed for \(entry.month.displayName).")
                .font(.footnote)
                .widgetURL(WidgetLink.inSeason.url)
        } else {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .systemSmall:
            if let species = entry.species.first {
                SpeciesTile(species: species)
                    .widgetURL(WidgetLink.species(species.id).url)
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: .empty) {
                Text("In season").font(.headline)
                Text(entry.species.map(\.commonName).joined(separator: ", "))
                    .font(.caption)
            }
            .widgetURL(WidgetLink.inSeason.url)
        case .systemLarge:
            VStack(alignment: .leading, spacing: .xSmall) {
                header
                // Rows of plain stacks rather than a grid: a grid sizes rows to their content,
                // and a tile has none of its own height, so the rows would collapse.
                VStack(spacing: .xSmall) {
                    ForEach(Array(stride(from: 0, to: entry.species.count, by: Self.largeColumnCount)), id: \.self) { start in
                        HStack(spacing: .xSmall) {
                            ForEach(entry.species[start..<min(start + Self.largeColumnCount, entry.species.count)]) { species in
                                linked(WidgetLink.species(species.id).url) { SpeciesTile(species: species) }
                            }
                        }
                    }
                }
            }
        default:
            VStack(alignment: .leading, spacing: .xSmall) {
                header
                HStack(spacing: .xSmall) {
                    ForEach(entry.species) { species in
                        linked(WidgetLink.species(species.id).url) { SpeciesTile(species: species) }
                    }
                }
            }
        }
    }

    private var header: some View {
        linked(WidgetLink.inSeason.url) {
            Text("In season · \(entry.month.displayName)")
                .font(.headline)
                .foregroundStyle(.primary)
        }
        .tint(.primary)
    }

    @ViewBuilder
    private func linked<Content: View>(_ url: URL?, @ViewBuilder content: () -> Content) -> some View {
        if let url {
            Link(destination: url, label: content)
        } else {
            content()
        }
    }
}

private struct SpeciesTile: View {
    @Environment(\.colorScheme) private var colorScheme
    let species: InSeasonSnapshot.Species

    /// The photo sits in an overlay so it fills the tile without deciding the tile's size;
    /// laid out directly, a filled photo pushes its neighbours and the header out of the widget.
    var body: some View {
        Color.clear
            .overlay { thumbnail }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: .xxSmall) {
                    Text(species.caution.shortLabel)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(species.caution.badgeForeground)
                        .padding(.horizontal, .xxSmall)
                        .background(species.caution.tintColor.style(.badge, in: colorScheme), in: Capsule())
                    Text(species.commonName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .shadow(radius: Layout.cardShadowRadius)
                }
                .padding(.all, .xxSmall)
            }
            .clipShape(Layout.rowCardShape)
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let name = species.thumbnail,
           let url = InSeasonSnapshot.containerURL?.appending(path: InSeasonSnapshot.thumbnailDirectory).appending(path: name),
           let image = UIImage(contentsOfFile: url.path()) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Rectangle().fill(.quaternary)
        }
    }
}
