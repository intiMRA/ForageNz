// swift-tools-version: 6.0
import PackageDescription

// The catalogue model lives in `Model/`, compiled straight into the CatalogueEditor app as
// target members, which lets the editor use the String Catalog and asset catalog alongside it.
//
// This manifest exists for the command line only. It points a target at that same folder so
// `catalogue-tool` builds with `swift build` and the model tests run in about two seconds with
// `swift test`, neither of which needs a window.
//
// The catch of compiling one folder two ways: SwiftPM globs the directory, Xcode needs each
// file listed in the target's membership. Add a file to Model/ and `swift test` will see it
// while the editor will not. `Tools/check_target_membership.py` fails on that drift.
//
// Anything here that draws must stay OUT of Model/, because this target compiles without an
// asset catalog or a String Catalog. The editor's artwork lives in `Shared/`.
let package = Package(
    name: "CatalogueTooling",
    platforms: [.iOS(.v18), .macOS(.v14)],
    targets: [
        .target(name: "ForageCatalogue", path: "Model"),
        // Measurement tooling for the photo matcher — the evidence that removed it from the
        // app. Kept apart so the iOS app does not link Vision for code it never calls.
        .target(
            name: "ForageCatalogueTooling",
            dependencies: ["ForageCatalogue"],
            path: "Tools/Catalogue/Tooling"
        ),
        .executableTarget(
            name: "catalogue-tool",
            dependencies: ["ForageCatalogue", "ForageCatalogueTooling"],
            path: "Tools/Catalogue/CLI"
        ),
        .testTarget(
            name: "ForageCatalogueTests",
            dependencies: ["ForageCatalogue"],
            path: "Tools/Catalogue/Tests/ModelTests"
        ),
        .testTarget(
            name: "ForageCatalogueToolingTests",
            dependencies: ["ForageCatalogue", "ForageCatalogueTooling"],
            path: "Tools/Catalogue/Tests/ToolingTests"
        )
    ]
)
