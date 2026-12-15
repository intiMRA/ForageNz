import XCTest
import FoundationModels

@MainActor
final class FieldGuideUITests: XCTestCase {
    private static let existenceTimeout: TimeInterval = 5
    /// A link that launches the app waits out the loading screen before it can open anything.
    private static let coldStartTimeout: TimeInterval = 15

    /// Swipe ceilings are a backstop against an infinite loop, not a measurement of how far
    /// anything sits down the screen. Both scrolling helpers stop as soon as the view stops
    /// moving, so these only have to be larger than any real screen — a count tuned to the
    /// catalogue's current size is a test that goes red the next time an entry ships.
    private static let maxSwipes = 40
    /// The same backstop for a list scrolled inside its own frame, where each swipe covers
    /// only a few rows.
    private static let maxListSwipes = 200

    private var app: XCUIApplication!

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments.append("-UserDataInMemory")
        // The debug drawer's "show unverified entries" switch, through the launch-argument
        // defaults domain (it does not persist). Every entry that will get a non-food use is a
        // draft until the owner reviews it (26/11/2026) — half the guide, dandelion included —
        // so without it these tests would chase whichever entries happen to be shipped today.
        app.launchArguments += ["-debug.showsUnverifiedEntries", "YES"]
        app.launch()
    }

    /// A tab's label and its screen title differ where the longer title reads better,
    /// so they are paired explicitly rather than assumed equal.
    func testEachTabRendersItsScreen() {
        let tabs = [
            (label: "In season", title: "In season"),
            (label: "Field guide", title: "Field guide"),
            (label: "Lists", title: "Lists"),
            (label: "Map", title: "Map"),
            (label: "Safety", title: "Safety")
        ]

        for tab in tabs {
            let button = app.tabBars.buttons[tab.label]
            XCTAssertTrue(button.waitForExistence(timeout: Self.existenceTimeout), "Missing tab: \(tab.label)")
            button.tap()

            XCTAssertTrue(
                app.navigationBars[tab.title].waitForExistence(timeout: Self.existenceTimeout),
                "Tapping \(tab.label) did not show “\(tab.title)”"
            )
        }
    }

    func testFilteringByNativeOriginShowsItsHarvestGuidance() {
        selectOrigin("Native")

        let guidance = app.staticTexts["originHarvestGuidance"]
        XCTAssertTrue(
            guidance.waitForExistence(timeout: Self.existenceTimeout),
            "Origin filter did not surface harvest guidance"
        )
        XCTAssertTrue(
            guidance.label.contains("sparingly"),
            "Expected native guidance to advise sparing harvest, got: \(guidance.label)"
        )
    }

    func testFilteringByWeedShowsDifferentGuidance() {
        selectOrigin("Weed / pest")

        let guidance = app.staticTexts["originHarvestGuidance"]
        XCTAssertTrue(
            guidance.waitForExistence(timeout: Self.existenceTimeout),
            "Origin filter did not surface harvest guidance"
        )
        XCTAssertTrue(
            guidance.label.contains("as much as you like"),
            "Expected pest guidance to encourage harvesting, got: \(guidance.label)"
        )
    }

    /// The plain-words button is offered only where the on-device model can run, and there a
    /// tap must come back with a reading or a note. Silence is the failure.
    func testPlainWordsButtonShowsOnlyWhereTheModelRuns() {
        app.tabBars.buttons["Field guide"].tap()
        let placeholder = app.buttons["fieldGuide.search.placeholder"]
        XCTAssertTrue(placeholder.waitForExistence(timeout: Self.existenceTimeout))
        placeholder.tap()
        let search = app.textFields["fieldGuide.search"]
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout))
        search.typeText("mushrooms under pine trees")

        let button = app.buttons["plainWordsButton"]
        guard SystemLanguageModel.default.isAvailable else {
            XCTAssertFalse(button.waitForExistence(timeout: 2), "Plain-words search was offered where the model cannot run")
            return
        }
        XCTAssertTrue(button.waitForExistence(timeout: Self.existenceTimeout), "A sentence did not offer plain-words search")
        button.tap()

        let reading = app.descendants(matching: .any)["searchUnderstood"].firstMatch
        let note = app.descendants(matching: .any)["plainWordsNote"].firstMatch
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline, !reading.exists, !note.exists {
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        XCTAssertTrue(reading.exists || note.exists, "Plain-words search showed neither a reading nor a note")
    }

    func testOpeningASpeciesShowsItsDetail() {
        let dandelion = fieldGuideRow("dandelion", searchingFor: "dandelion")
        XCTAssertTrue(
            dandelion.waitForExistence(timeout: Self.existenceTimeout),
            "Dandelion row not found in the field guide"
        )
        dandelion.tap()

        let scientificName = app.staticTexts["speciesDetail.scientificName"]
        XCTAssertTrue(
            scientificName.waitForExistence(timeout: Self.existenceTimeout),
            "Species detail did not show the scientific name"
        )
        XCTAssertEqual(scientificName.label, "Taraxacum officinale")
    }

    func testTappingAPhotoOpensItFullScreenAndZooms() {
        let dandelion = fieldGuideRow("dandelion", searchingFor: "dandelion")
        XCTAssertTrue(
            dandelion.waitForExistence(timeout: Self.existenceTimeout),
            "Dandelion row not found in the field guide"
        )
        dandelion.tap()

        let photo = app.buttons["speciesPhoto.dandelion-2.heic"]
        XCTAssertTrue(photo.waitForExistence(timeout: Self.existenceTimeout), "Photo strip not shown")
        photo.tap()

        let close = app.buttons["photoViewer.close"]
        XCTAssertTrue(close.waitForExistence(timeout: Self.existenceTimeout), "Photo did not open full screen")
        XCTAssertTrue(
            app.links["photoViewer.source"].waitForExistence(timeout: Self.existenceTimeout),
            "The photo does not link to its original"
        )
        // Aimed at the middle of the screen, where the photo is: the first image in the tree is
        // no longer the photo now the caption carries a link.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).doubleTap()
        app.pinch(withScale: 2, velocity: 1)

        close.tap()
        XCTAssertTrue(
            app.staticTexts["speciesDetail.scientificName"].waitForExistence(timeout: Self.existenceTimeout),
            "Closing the viewer did not return to the species page"
        )
    }

    func testSwipingAPhotoOffTheScreenClosesIt() {
        let dandelion = fieldGuideRow("dandelion", searchingFor: "dandelion")
        XCTAssertTrue(
            dandelion.waitForExistence(timeout: Self.existenceTimeout),
            "Dandelion row not found in the field guide"
        )
        dandelion.tap()

        let photo = app.buttons["speciesPhoto.dandelion-2.heic"]
        XCTAssertTrue(photo.waitForExistence(timeout: Self.existenceTimeout), "Photo strip not shown")
        photo.tap()

        let close = app.buttons["photoViewer.close"]
        XCTAssertTrue(close.waitForExistence(timeout: Self.existenceTimeout), "Photo did not open full screen")
        // Sideways still pages to the next photo rather than closing.
        app.swipeLeft()
        XCTAssertTrue(close.exists, "A sideways swipe closed the viewer")

        app.swipeDown(velocity: .fast)
        XCTAssertTrue(
            app.staticTexts["speciesDetail.scientificName"].waitForExistence(timeout: Self.existenceTimeout),
            "Swiping the photo away did not return to the species page"
        )
        XCTAssertFalse(close.exists, "The viewer is still open after swiping the photo away")
    }

    func testSafetyTabListsSpeciesThatMustNotBeEaten() {
        app.tabBars.buttons["Safety"].tap()

        XCTAssertTrue(
            app.staticTexts["safety.poisoningHeader"].waitForExistence(timeout: Self.existenceTimeout),
            "Safety screen did not load"
        )

        // The do-not-eat list starts collapsed below the poisoning panel, the location section
        // and seven ground rules, so its toggle has to be scrolled to and tapped before any
        // row exists. Tutu then sorts late in the list.
        let doNotEatToggle = app.buttons["safety.doNotEat.toggle"]
        XCTAssertTrue(
            scrollDownUntil({ doNotEatToggle.exists && doNotEatToggle.isHittable }),
            "Safety screen did not show the do-not-eat toggle"
        )
        doNotEatToggle.tap()

        // The rows sit in their own fixed-height scroll view inside the page, so the drags go
        // on that list, not on the screen: a swipe on the screen moves the page and the list
        // never loads the rows further down.
        let rows = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH 'speciesRow.'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: Self.existenceTimeout), "The do-not-eat list has no rows")
        // The list opens below the toggle, which may be at the foot of the screen: bring it up
        // first, so it is on screen to drag.
        app.swipeUp()
        let tutu = app.staticTexts["speciesRow.tutu"]
        let list = app.scrollViews["safety.doNotEat.list"]
        XCTAssertTrue(list.waitForExistence(timeout: Self.existenceTimeout), "The do-not-eat rows are not in a scroll view")
        var drags = 0
        while !tutu.exists && drags < Self.maxListSwipes {
            // The list is lazy: a drag that loads nothing new has reached its end.
            let before = rows.allElementsBoundByIndex.last?.identifier
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
            start.press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)))
            drags += 1
            if rows.allElementsBoundByIndex.last?.identifier == before { break }
        }
        XCTAssertTrue(tutu.exists, "Safety screen did not list Tutu among the do-not-eat species")
    }

    /// The photo models' licences require their credits to be reachable in the app.
    func testSafetyTabOpensTheAboutPageWithTheModelCredits() {
        app.tabBars.buttons["Safety"].tap()

        let about = app.buttons["safety.about"]
        XCTAssertTrue(
            scrollDownUntil({ about.exists && about.isHittable }),
            "Safety screen did not show the About link"
        )
        about.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["about.credit.bioclip2"].waitForExistence(timeout: Self.existenceTimeout),
            "About page did not credit BioCLIP 2"
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["about.credit.waikato"].exists,
            "About page did not credit the Aotearoa Species Classifier"
        )
    }

    /// A lookalike the catalogue has its own page for opens that page — "can be confused with
    /// hemlock" is only useful in the field if you can then look at hemlock.
    func testLookalikeCardOpensItsOwnEntry() {
        let fennel = fieldGuideRow("wild-fennel", searchingFor: "fennel")
        XCTAssertTrue(fennel.waitForExistence(timeout: Self.existenceTimeout), "Wild fennel row not found")
        fennel.tap()

        // Matched by identifier regardless of the element type SwiftUI exposes the link as,
        // then scrolled into view — `exists` is true for anything in the hierarchy, on screen or not.
        let hemlockCard = app.descendants(matching: .any)["lookalike.hemlock"].firstMatch
        XCTAssertTrue(hemlockCard.waitForExistence(timeout: Self.existenceTimeout), "Hemlock lookalike card is not on the wild fennel page")
        XCTAssertTrue(
            scrollDownUntil({ hemlockCard.isHittable }),
            "Could not scroll the hemlock card into view"
        )
        hemlockCard.tap()

        let scientificName = app.staticTexts["speciesDetail.scientificName"]
        XCTAssertTrue(scientificName.waitForExistence(timeout: Self.existenceTimeout))
        XCTAssertEqual(scientificName.label, "Conium maculatum", "Tapping the card did not open hemlock's own page")
    }

    /// The checklist says it is finished only once every check is ticked, and unticking one undoes it.
    func testBeforeYouEatChecklistFinishesOnlyWhenEveryCheckIsTicked() {
        let fennel = fieldGuideRow("wild-fennel", searchingFor: "fennel")
        XCTAssertTrue(fennel.waitForExistence(timeout: Self.existenceTimeout), "Wild fennel row not found")
        fennel.tap()

        let open = app.buttons["speciesDetail.checklist"]
        XCTAssertTrue(open.waitForExistence(timeout: Self.existenceTimeout), "Wild fennel has no Before you eat button")
        open.tap()

        // Ids are the checks' positions, and the progress line says how many there are: the
        // list is lazy, so rows below the fold are not in the hierarchy until scrolled to.
        let progress = app.staticTexts["checklist.progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: Self.existenceTimeout), "The checklist shows no progress")
        let count = Int(progress.label.split(separator: " ").last { Int($0) != nil } ?? "") ?? 0
        XCTAssertGreaterThan(count, 1, "Wild fennel's checklist has too few checks to test")
        let complete = app.descendants(matching: .any)["checklist.complete"]

        for index in 0..<count {
            XCTAssertFalse(complete.exists, "The checklist finished before every check was ticked")
            let item = app.buttons["checklist.item.\(index)"]
            XCTAssertTrue(scrollDownUntil({ item.exists && item.isHittable }), "Could not scroll check \(index) into view")
            item.tap()
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: item)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: Self.existenceTimeout), .completed, "Tapping check \(index) did not tick it")
        }
        XCTAssertTrue(scrollDownUntil({ complete.exists }), "Ticking every check did not finish the list")

        let last = app.buttons["checklist.item.\(count - 1)"]
        XCTAssertTrue(scrollDownUntil({ last.exists && last.isHittable }))
        last.tap()
        XCTAssertFalse(complete.waitForExistence(timeout: 1), "Unticking a check left the list finished")
    }

    /// The photo-suggestion widget and control open the camera flow, warning first, even when
    /// the link is what launches the app.
    func testPhotoLinkOpensSuggestionsFromAColdStart() throws {
        app.terminate()
        app.open(try XCTUnwrap(URL(string: "forage://photo")))

        let warning = app.descendants(matching: .any)["photoSuggestion.warningTitle"]
        XCTAssertTrue(warning.waitForExistence(timeout: Self.coldStartTimeout), "The photo link did not open the suggestions")
    }

    /// A species named in a warning is a link to its page.
    func testWarningLinkOpensTheNamedSpecies() {
        let fennel = fieldGuideRow("wild-fennel", searchingFor: "fennel")
        XCTAssertTrue(fennel.waitForExistence(timeout: Self.existenceTimeout), "Wild fennel row not found")
        fennel.tap()

        let hemlockLink = app.links["hemlock"].firstMatch
        XCTAssertTrue(hemlockLink.waitForExistence(timeout: Self.existenceTimeout), "Wild fennel's warnings have no hemlock link")
        XCTAssertTrue(scrollDownUntil({ hemlockLink.isHittable }), "Could not scroll the hemlock link into view")
        hemlockLink.tap()

        let scientificName = app.staticTexts["speciesDetail.scientificName"]
        XCTAssertTrue(scientificName.waitForExistence(timeout: Self.existenceTimeout))
        XCTAssertEqual(scientificName.label, "Conium maculatum", "Tapping the link did not open hemlock's page")
    }

    /// A partner card opens the partner's own page: from a fungus to the tree it grows under.
    func testGrowsWithCardOpensThePartnersEntry() {
        let slipperyJack = fieldGuideRow("slippery-jack", searchingFor: "slippery jack")
        XCTAssertTrue(slipperyJack.waitForExistence(timeout: Self.existenceTimeout), "Slippery jack row not found")
        slipperyJack.tap()

        let pineCard = app.descendants(matching: .any)["association.monterey-pine"].firstMatch
        XCTAssertTrue(pineCard.waitForExistence(timeout: Self.existenceTimeout), "Radiata pine card is not on the slippery jack page")
        XCTAssertTrue(
            scrollDownUntil({ pineCard.isHittable }),
            "Could not scroll the radiata pine card into view"
        )
        pineCard.tap()

        let scientificName = app.staticTexts["speciesDetail.scientificName"]
        XCTAssertTrue(scientificName.waitForExistence(timeout: Self.existenceTimeout))
        XCTAssertEqual(scientificName.label, "Pinus radiata", "Tapping the card did not open radiata pine's own page")
    }

    /// Scotch broom is the pilot non-food use: a dye with its own recipe, beside its food recipes.
    func testOtherUsesShowsTheUseAndOpensItsOwnRecipes() {
        let broom = fieldGuideRow("scotch-broom", searchingFor: "scotch broom")
        XCTAssertTrue(broom.waitForExistence(timeout: Self.existenceTimeout), "Scotch broom row not found")
        broom.tap()

        // Matched by prefix, not index: the dye is the only Scotch broom use with recipes, and
        // the order of its uses changes as the catalogue grows.
        let recipes = app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "speciesDetail.useRecipes."))
            .firstMatch
        XCTAssertTrue(recipes.waitForExistence(timeout: Self.existenceTimeout), "No recipes button for the dye use")
        XCTAssertTrue(
            scrollDownUntil({ recipes.isHittable }),
            "The dye use's recipes button is not on the Scotch broom page"
        )
        recipes.tap()

        XCTAssertTrue(
            app.staticTexts["Acid-yellow wool dye"].waitForExistence(timeout: Self.existenceTimeout),
            "The use's recipe sheet did not show its recipe"
        )
    }

    // MARK: - Search bar

    /// Cancel was on screen and did nothing: editing only ended when the field reported losing
    /// focus, and inside a `safeAreaBar` that report never came (owner 09/12/2026).
    func testCancelEndsEditingAndKeepsTheQuery() {
        startSearching("pine")

        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: Self.existenceTimeout), "Editing shows no Cancel button")
        cancel.tap()

        assertSearchIsNotBeingEdited(showing: "pine")
    }

    func testReturnKeyEndsEditing() {
        startSearching("pine\n")

        assertSearchIsNotBeingEdited(showing: "pine")
    }

    func testScrollingTheResultsEndsEditing() {
        startSearching("pine")
        app.swipeUp()

        assertSearchIsNotBeingEdited(showing: "pine")
    }

    /// The keyboard must not come back over the tab bar when a pushed page is closed.
    func testComingBackFromASpeciesLeavesTheSearchUnedited() {
        let dandelion = fieldGuideRow("dandelion", searchingFor: "dandelion")
        XCTAssertTrue(dandelion.waitForExistence(timeout: Self.existenceTimeout))
        dandelion.tap()
        XCTAssertTrue(app.staticTexts["speciesDetail.scientificName"].waitForExistence(timeout: Self.existenceTimeout))
        app.navigationBars.buttons.firstMatch.tap()

        assertSearchIsNotBeingEdited(showing: "dandelion")
    }

    func testClearingTheQueryKeepsEditingUntilCancel() {
        startSearching("pine")
        app.buttons["Clear search"].tap()

        let field = app.textFields["fieldGuide.search"]
        XCTAssertTrue(field.exists, "Clearing the query ended editing")
        XCTAssertEqual(field.value as? String, "Search names, months or habitats", "Clearing did not empty the field")
        app.buttons["Cancel"].tap()

        assertSearchIsNotBeingEdited(showing: "")
    }

    func testEditingAgainAfterCancelAddsToTheQuery() {
        startSearching("pine")
        app.buttons["Cancel"].tap()
        let placeholder = app.buttons["fieldGuide.search.placeholder"]
        XCTAssertTrue(placeholder.waitForExistence(timeout: Self.existenceTimeout))
        placeholder.tap()

        let search = app.textFields["fieldGuide.search"]
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout), "Tapping the bar again did not start editing")
        search.typeText(" nut")
        XCTAssertEqual(search.value as? String, "pine nut", "Editing again did not keep the query")
        app.buttons["Cancel"].tap()

        assertSearchIsNotBeingEdited(showing: "pine nut")
    }

    /// The reason the bar swaps its field for a placeholder: UIKit hands the first responder
    /// back when a sheet closes, which brought the keyboard up over the tab bar.
    func testClosingTheNewListSheetDoesNotBringTheKeyboardBack() {
        startSearching("dandelion")
        app.buttons["addToList.dandelion"].tap()
        app.buttons["New list…"].tap()
        let name = app.textFields["listName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.existenceTimeout), "The new-list editor did not open")
        name.tap()
        name.typeText("Wanted")
        app.buttons["saveList"].tap()

        assertSearchIsNotBeingEdited(showing: "dandelion")
    }

    private func startSearching(_ text: String) {
        app.tabBars.buttons["Field guide"].tap()
        let placeholder = app.buttons["fieldGuide.search.placeholder"]
        XCTAssertTrue(placeholder.waitForExistence(timeout: Self.existenceTimeout), "Field guide has no search field")
        placeholder.tap()
        let search = app.textFields["fieldGuide.search"]
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout))
        search.typeText(text)
    }

    /// Not editing means the placeholder stands in for the field, with the query on it, and
    /// neither Cancel nor the keyboard is left on screen.
    private func assertSearchIsNotBeingEdited(showing query: String, file: StaticString = #filePath, line: UInt = #line) {
        let placeholder = app.buttons["fieldGuide.search.placeholder"]
        XCTAssertTrue(placeholder.waitForExistence(timeout: Self.existenceTimeout), "The search is still being edited", file: file, line: line)
        XCTAssertEqual(placeholder.value as? String, query, "The query was not kept", file: file, line: line)
        XCTAssertTrue(app.buttons["Cancel"].waitForNonExistence(timeout: Self.existenceTimeout), "Cancel is still on screen", file: file, line: line)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: Self.existenceTimeout), "The keyboard is still up", file: file, line: line)
    }

    /// Opens the Field guide and searches for a row rather than assuming it is rendered.
    ///
    /// The list is lazy and alphabetical, so whether any given row is on screen at launch is a
    /// function of how many entries sort above it — which changes every time an entry ships.
    /// Searching is the only locator that does not rot as the catalogue grows.
    private func fieldGuideRow(_ speciesID: String, searchingFor term: String) -> XCUIElement {
        app.tabBars.buttons["Field guide"].tap()

        let placeholder = app.buttons["fieldGuide.search.placeholder"]
        XCTAssertTrue(placeholder.waitForExistence(timeout: Self.existenceTimeout), "Field guide has no search field")
        placeholder.tap()
        let search = app.textFields["fieldGuide.search"]
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout))
        search.typeText(term)

        return app.buttons.containing(.staticText, identifier: "speciesRow.\(speciesID)").firstMatch
    }

    /// Swipes up until `condition` holds or the view stops moving, and reports whether it held.
    ///
    /// The stopping rule is the screen's own end rather than a swipe count, so a caller never
    /// has to know how far down something sits. That matters most on screens whose length
    /// tracks the catalogue: a fixed count is correct only until the next entry ships.
    private func scrollDownUntil(_ condition: () -> Bool) -> Bool {
        var swipes = 0
        while !condition() && swipes < Self.maxSwipes {
            let before = scrollSignature()
            app.swipeUp()
            swipes += 1
            if scrollSignature() == before { break }
        }
        return condition()
    }

    /// Where the visible content currently sits. Compared before and after a swipe to tell
    /// "there is more below" from "this is the bottom". The first and last rendered labels are
    /// enough — both move on any successful scroll — and reading two frames keeps the check
    /// cheap enough to run on every iteration. Static text is used because it is the one
    /// element type both a `List` and a detail `ScrollView` are certain to contain.
    private func scrollSignature() -> [CGRect] {
        let labels = app.staticTexts.allElementsBoundByIndex
        guard let first = labels.first, let last = labels.last else { return [] }
        return [first.frame, last.frame]
    }

    private func selectOrigin(_ name: String) {
        app.tabBars.buttons["Field guide"].tap()
        app.navigationBars.buttons["Filter"].firstMatch.tap()
        app.buttons[name].firstMatch.tap()
    }
}
