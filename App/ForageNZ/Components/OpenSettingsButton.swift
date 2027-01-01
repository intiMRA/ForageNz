import SwiftUI
import UIKit

/// Opens ForageNZ's page in the Settings app, for a permission only the user can turn back on.
struct OpenSettingsButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button("Open Settings") {
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            openURL(url)
        }
        .accessibilityIdentifier("openSettings")
    }
}
