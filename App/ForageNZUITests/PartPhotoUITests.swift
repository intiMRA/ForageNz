import XCTest

/// The part photos on dandelion's page with its marks stubbed (`-PartPhotoStub`): leaves and
/// flowers for food, and a flower for the dye.
@MainActor
final class PartPhotoUITests: XCTestCase {
    private static let existenceTimeout: TimeInterval = 5
    private static let maxSwipes = 20

    private var app: XCUIApplication!

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-UserDataInMemory", "-PartPhotoStub"]
        app.launch()
        openDandelion()
    }

    func testEdiblePartsShowsItsPhotosAndOpensThemMarked() {
        XCTAssertEqual(app.buttons["speciesPhoto.dandelion-2.heic"].label, "Flowers and leaves", "The main strip points at a part")
        let flowers = app.buttons["ediblePart.dandelion-2.heic"]
        let leaves = app.buttons["ediblePart.dandelion-4.heic"]
        scroll(to: flowers)
        capture("Edible parts")

        XCTAssertEqual(flowers.label, "Flowers and leaves. Part shown: Flowers")
        XCTAssertEqual(leaves.label, "Leaf. Part shown: Leaves")
        XCTAssertTrue(app.staticTexts["Check How to find it and Lookalikes first."].exists, "Dandelion has lookalikes, so its part photos must say so")
        XCTAssertFalse(app.buttons["ediblePart.dandelion-5.heic"].exists, "A dye part is shown as food")

        flowers.tap()
        let part = app.staticTexts["photoViewer.part"]
        XCTAssertTrue(part.waitForExistence(timeout: Self.existenceTimeout), "The viewer does not name the part")
        XCTAssertEqual(part.label, "Flowers")
        capture("Full screen")

        app.buttons["photoViewer.close"].tap()
        XCTAssertTrue(flowers.waitForExistence(timeout: Self.existenceTimeout), "Closing the viewer did not return to the page")
    }

    func testAUseShowsItsOwnPartPhotos() {
        let dye = app.buttons["usePart.dye.dandelion-5.heic"]
        scroll(to: dye)
        capture("Dye")
        XCTAssertEqual(dye.label, "Flower. Part shown: Dye: flowers — picked fresh")
    }

    private func openDandelion() {
        app.tabBars.buttons["Field guide"].tap()
        let placeholder = app.buttons["fieldGuide.search.placeholder"]
        XCTAssertTrue(placeholder.waitForExistence(timeout: Self.existenceTimeout))
        placeholder.tap()
        let search = app.textFields["fieldGuide.search"]
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout))
        search.typeText("dandelion")
        let row = app.buttons.containing(.staticText, identifier: "speciesRow.dandelion").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: Self.existenceTimeout))
        row.tap()
        XCTAssertTrue(app.staticTexts["speciesDetail.scientificName"].waitForExistence(timeout: Self.existenceTimeout))
        capture("Main strip")
    }

    private func scroll(to element: XCUIElement) {
        var swipes = 0
        while !(element.exists && element.isHittable), swipes < Self.maxSwipes {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) could not be scrolled into view")
    }

    /// Kept with the results, so the design can be looked at without a device.
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
