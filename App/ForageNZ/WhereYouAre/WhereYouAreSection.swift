import DesignLibrary
import SwiftUI

/// Every string in here is deliberately hedged. The map is good enough to tell someone to
/// stop and check, and not good enough to tell them anything is allowed — so no state of
/// this view ever says yes.
struct WhereYouAreSection: View {
    @Environment(WhereYouAreStore.self) private var store

    var body: some View {
        VStack(alignment: .leading) {
            switch store.state {
            case .idle:
                checkButton(title: "Check where I am")
            case .checking:
                HStack(spacing: .xSmall) {
                    ProgressView()
                    Text("Getting a fix…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            case .read(let reading):
                ForEach(Self.verdicts(for: reading), id: \.title) { verdict in
                    VerdictRow(verdict: verdict)
                }
                checkButton(title: "Check again")
            case .failed(let message):
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if store.locationIsOff {
                    OpenSettingsButton()
                        .font(.callout.weight(.semibold))
                        .padding(.bottom, .xxSmall)
                }
                checkButton(title: "Try again")
            }

            Text("Works offline. Boundaries are [DOC's](https://doc-deptconservation.opendata.arcgis.com/datasets/72354ba9bf7a4706af3fdfe60f86eea1_0/about), generalised to about \(LandStatusMap.approximateResolutionMetres) m — a prompt to check, never a legal answer. Private land, rāhui and council bylaws are not in this map.")
                .font(.footnote)
                .italic()
                .foregroundStyle(.secondary)
        }
    }

    private func checkButton(title: LocalizedStringKey) -> some View {
        Button(title) {
            Task { await store.check() }
        }
        .font(.callout.weight(.semibold))
        .disabled(store.isChecking)
        .padding(.bottom, .xxSmall)
    }
}

// MARK: - Verdicts

extension WhereYouAreSection {
    struct Verdict: Equatable {
        let imageName: ImageResource
        let tint: Color
        let title: String
        let detail: String
    }

    /// A reading can carry both flags at once, so this returns a list rather than one answer.
    static func verdicts(for reading: WhereYouAreStore.Reading) -> [Verdict] {
        guard case .inside(let status) = reading else {
            return [
                Verdict(
                    imageName: .globe,
                    tint: .secondary,
                    title: String(localized: "Outside the map"),
                    detail: String(localized: "This map covers New Zealand only.")
                )
            ]
        }

        var verdicts: [Verdict] = []
        if status.contains(.marineReserve) {
            verdicts.append(
                Verdict(
                    imageName: LandStatus.marineReserve.imageName,
                    tint: LandStatus.marineReserve.tintColor,
                    title: String(localized: "Probably a marine reserve"),
                    detail: String(localized: "Taking anything is prohibited here — seaweed and shellfish included. No permit covers it.")
                )
            )
        }
        if status.contains(.conservation) {
            verdicts.append(
                Verdict(
                    imageName: LandStatus.conservation.imageName,
                    tint: LandStatus.conservation.tintColor,
                    title: String(localized: "Probably conservation land"),
                    detail: String(localized: "Harvesting plant material on DOC land needs a permit. Confirm the boundary before you pick.")
                )
            )
        }
        guard verdicts.isEmpty else { return verdicts }

        return [
            Verdict(
                imageName: LandStatus().imageName,
                tint: LandStatus().tintColor,
                title: String(localized: "Nothing recorded here"),
                detail: String(localized: "No conservation land or marine reserve within about \(LandStatusMap.approximateResolutionMetres) m. That is not permission to harvest — check who owns the ground.")
            )
        ]
    }

    struct VerdictRow: View {
        let verdict: Verdict

        var body: some View {
            HStack(alignment: .top, spacing: .small) {
                Image(verdict.imageName)
                    .icon(size: .standard, color: verdict.tint)
                    .frame(width: Layout.rowIconWidth)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: .xxSmall) {
                    Text(verdict.title)
                        .font(.callout)
                    Text(verdict.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, .xxSmall)
            .accessibilityElement(children: .combine)
        }
    }
}

extension LandStatus {
    /// Note what is missing: no `cautionSafe`. Green here would read as "you may harvest",
    /// and this map only knows about two restrictions — it says nothing about private land,
    /// a rāhui, or a regional bylaw. Nothing recorded is the absence of an answer, not a yes.
    var tintColor: Color {
        if contains(.marineReserve) { return CautionLevel.doNotEat.color }
        if contains(.conservation) { return CautionLevel.careRequired.color }
        return .secondary
    }

    var imageName: ImageResource {
        if contains(.marineReserve) { return .fish }
        if contains(.conservation) { return .reserve }
        return .mapSearch
    }
}
