import XCTest

/// The photo suggestion screens with the models stubbed (`-PhotoIdentifierStub`): wild carrot and
/// cow parsley as matches, hemlock as a low-scoring danger.
@MainActor
final class PhotoSuggestionUITests: XCTestCase {
    private static let existenceTimeout: TimeInterval = 5

    private var app: XCUIApplication!

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-UserDataInMemory", "-PhotoIdentifierStub"]
        app.launch()
    }

    func testWarningOpensEveryRunAndResultsCarryTheWarnings() {
        app.tabBars.buttons["Field guide"].tap()
        openSuggestions()
        XCTAssertTrue(element("photoSuggestion.warningTitle").waitForExistence(timeout: Self.existenceTimeout))

        app.buttons["photoSuggestion.close"].tap()
        openSuggestions()
        XCTAssertTrue(
            element("photoSuggestion.warningTitle").waitForExistence(timeout: Self.existenceTimeout),
            "The warning must open every run, not just the first"
        )

        app.buttons["photoSuggestion.acknowledge"].tap()
        let suggest = app.buttons["photoSuggestion.suggest"]
        XCTAssertTrue(suggest.waitForExistence(timeout: Self.existenceTimeout))
        suggest.tap()

        XCTAssertTrue(element("photoSuggestion.resultsBanner").waitForExistence(timeout: Self.existenceTimeout))
        XCTAssertTrue(element("photoSuggestion.poisonBanner").exists, "A low-scoring hemlock must still raise the red banner")
        XCTAssertTrue(element("photoSuggestion.lookalikePairs").exists)
        XCTAssertTrue(app.staticTexts["photoSuggestion.hemlock"].exists)

        let carrot = app.staticTexts["photoSuggestion.wild-carrot"]
        XCTAssertTrue(carrot.exists)
        carrot.tap()
        XCTAssertTrue(
            element("speciesDetail.photoGuessBanner").waitForExistence(timeout: Self.existenceTimeout),
            "A page opened from a suggestion must lead with the photo-guess warning"
        )
    }

    func testInSeasonOffersSuggestions() {
        app.tabBars.buttons["In season"].tap()
        openSuggestions()
        XCTAssertTrue(element("photoSuggestion.warningTitle").waitForExistence(timeout: Self.existenceTimeout))
    }

    private func openSuggestions() {
        let button = app.buttons["photoSuggestion.open"]
        XCTAssertTrue(button.waitForExistence(timeout: Self.existenceTimeout))
        button.tap()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }
}
