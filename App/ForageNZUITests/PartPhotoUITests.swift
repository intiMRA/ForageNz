import XCTest

/// The part photos on dandelion's page with its marks stubbed (`-PartPhotoStub`): leaves as a
/// whole photo, flowers circled, and a flower for the dye.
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
        let circled = app.buttons["ediblePart.dandelion-2.heic"]
        let whole = app.buttons["ediblePart.dandelion-4.heic"]
        scroll(to: circled)
        capture("Edible parts")

        XCTAssertEqual(circled.label, "Flowers and leaves. Part shown: Flowers")
        XCTAssertEqual(whole.label, "Leaf. Part shown: Leaves")
        XCTAssertTrue(app.staticTexts["Check How to find it and Lookalikes first."].exists, "Dandelion has lookalikes, so its part photos must say so")
        XCTAssertFalse(app.buttons["ediblePart.dandelion-5.heic"].exists, "A dye part is shown as food")

        circled.tap()
        let part = app.staticTexts["photoViewer.part"]
        XCTAssertTrue(part.waitForExistence(timeout: Self.existenceTimeout), "The viewer does not name the part")
        XCTAssertEqual(part.label, "Flowers")
        capture("Full screen")

        let show = app.buttons["photoViewer.showCircle"]
        let hide = app.buttons["photoViewer.hideCircle"]
        let credit = app.staticTexts["photoViewer.credit"]
        XCTAssertTrue(show.exists, "The circle must start hidden")
        let originalCredit = credit.label
        show.tap()
        XCTAssertTrue(hide.waitForExistence(timeout: Self.existenceTimeout), "The circle did not turn on")
        XCTAssertNotEqual(credit.label, originalCredit, "The credit must say the photo is marked while circled")
        capture("Full screen, circled")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.42)).doubleTap()
        capture("Full screen, zoomed")
        hide.tap()
        XCTAssertTrue(show.waitForExistence(timeout: Self.existenceTimeout), "The circle did not turn off")
        XCTAssertEqual(credit.label, originalCredit)
        app.buttons["photoViewer.close"].tap()
        XCTAssertTrue(circled.waitForExistence(timeout: Self.existenceTimeout), "Closing the viewer did not return to the page")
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
