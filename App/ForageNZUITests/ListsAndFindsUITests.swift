import XCTest

@MainActor
final class ListsAndFindsUITests: XCTestCase {
    private static let existenceTimeout: TimeInterval = 5

    private var app: XCUIApplication!

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        // In memory, so a run neither reads nor leaves the user's real lists and finds.
        app.launchArguments.append("-UserDataInMemory")
        // The debug drawer's "show unverified entries" switch, through the launch-argument
        // defaults domain (it does not persist). Every entry that will get a non-food use is a
        // draft until the owner reviews it (26/11/2026) — half the guide, dandelion included —
        // so without it these tests would chase whichever entries happen to be shipped today.
        app.launchArguments += ["-debug.showsUnverifiedEntries", "YES"]
        app.launch()
    }

    func testAddingASpeciesToANewListShowsItInThatList() {
        app.tabBars.buttons["Field guide"].tap()
        let placeholder = app.buttons["fieldGuide.search.placeholder"]
        XCTAssertTrue(placeholder.waitForExistence(timeout: Self.existenceTimeout), "Field guide has no search field")
        placeholder.tap()
        let search = app.textFields["fieldGuide.search"]
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout))
        search.typeText("dandelion")

        let bookmark = app.buttons["addToList.dandelion"]
        XCTAssertTrue(bookmark.waitForExistence(timeout: Self.existenceTimeout), "Dandelion card has no add-to-list button")
        bookmark.tap()
        app.buttons["New list…"].tap()

        let name = app.textFields["listName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.existenceTimeout), "The new-list editor did not open")
        name.tap()
        name.typeText("Wanted")
        app.buttons["saveList"].tap()

        app.tabBars.buttons["Lists"].tap()
        let list = app.buttons["list.Wanted"]
        XCTAssertTrue(list.waitForExistence(timeout: Self.existenceTimeout), "The new list is not in the Lists tab")
        list.tap()

        XCTAssertTrue(
            app.staticTexts["speciesRow.dandelion"].waitForExistence(timeout: Self.existenceTimeout),
            "Dandelion is not on the list's page"
        )
    }

    func testAListKeepsTheIconPickedForIt() {
        app.tabBars.buttons["Lists"].tap()
        app.buttons["newList"].tap()

        let name = app.textFields["listName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.existenceTimeout), "The new-list editor did not open")
        name.tap()
        name.typeText("Walks")
        app.buttons["chooseListIcon"].tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout), "The icon picker has no search field")
        search.tap()
        search.typeText("leaf")
        let leaf = app.buttons["listSymbol.leaf"]
        XCTAssertTrue(leaf.waitForExistence(timeout: Self.existenceTimeout), "The leaf icon is not in the picker")
        leaf.tap()
        app.buttons["saveList"].tap()

        let list = app.buttons["list.Walks"]
        XCTAssertTrue(list.waitForExistence(timeout: Self.existenceTimeout), "The new list is not in the Lists tab")
        list.tap()
        app.buttons["editList"].tap()

        XCTAssertTrue(
            app.buttons["removeListIcon"].waitForExistence(timeout: Self.existenceTimeout),
            "The list's icon was not kept"
        )
    }

    func testAddingASpeciesFromTheListsOwnPage() {
        app.tabBars.buttons["Lists"].tap()
        app.buttons["newList"].tap()

        let name = app.textFields["listName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.existenceTimeout), "The new-list editor did not open")
        name.tap()
        name.typeText("Picnic")
        app.buttons["saveList"].tap()

        let list = app.buttons["list.Picnic"]
        XCTAssertTrue(list.waitForExistence(timeout: Self.existenceTimeout), "The new list is not in the Lists tab")
        list.tap()
        app.buttons["addSpeciesToList"].tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout), "The species picker has no search field")
        search.tap()
        search.typeText("dandelion")
        let dandelion = app.buttons["pickSpecies.dandelion"]
        XCTAssertTrue(dandelion.waitForExistence(timeout: Self.existenceTimeout), "Dandelion is not in the picker")
        dandelion.tap()

        XCTAssertTrue(
            app.staticTexts["speciesRow.dandelion"].waitForExistence(timeout: Self.existenceTimeout),
            "Dandelion is not on the list's page"
        )
    }

    func testSwipingASpeciesOnAListsPageRemovesIt() {
        app.tabBars.buttons["Lists"].tap()
        app.buttons["newList"].tap()
        let name = app.textFields["listName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.existenceTimeout), "The new-list editor did not open")
        name.tap()
        name.typeText("Trim")
        app.buttons["saveList"].tap()

        let list = app.buttons["list.Trim"]
        XCTAssertTrue(list.waitForExistence(timeout: Self.existenceTimeout), "The new list is not in the Lists tab")
        list.tap()
        app.buttons["addSpeciesToList"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout), "The species picker has no search field")
        search.tap()
        search.typeText("dandelion")
        let dandelion = app.buttons["pickSpecies.dandelion"]
        XCTAssertTrue(dandelion.waitForExistence(timeout: Self.existenceTimeout), "Dandelion is not in the picker")
        dandelion.tap()

        // The row's button, not its name label: a swipe from the short label does not open the actions.
        let row = app.buttons["speciesRow.dandelion"]
        XCTAssertTrue(row.waitForExistence(timeout: Self.existenceTimeout), "Dandelion is not on the list's page")
        row.swipeLeft()
        let remove = app.buttons["removeFromList"]
        XCTAssertTrue(remove.waitForExistence(timeout: Self.existenceTimeout), "Swiping a species does not offer Remove")
        remove.tap()

        XCTAssertTrue(row.waitForNonExistence(timeout: Self.existenceTimeout), "Dandelion was not removed from the list")
    }

    func testSwipingAListOffersDelete() {
        app.tabBars.buttons["Lists"].tap()
        app.buttons["newList"].tap()
        let name = app.textFields["listName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.existenceTimeout), "The new-list editor did not open")
        name.tap()
        name.typeText("Gone")
        app.buttons["saveList"].tap()

        let list = app.buttons["list.Gone"]
        XCTAssertTrue(list.waitForExistence(timeout: Self.existenceTimeout), "The new list is not in the Lists tab")
        list.swipeLeft()
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: Self.existenceTimeout), "Swiping a list does not offer Delete")
        delete.tap()
        let confirm = app.alerts.buttons["Delete list"]
        XCTAssertTrue(confirm.waitForExistence(timeout: Self.existenceTimeout), "Deleting a list does not ask first")
        confirm.tap()

        XCTAssertTrue(list.waitForNonExistence(timeout: Self.existenceTimeout), "The list was not deleted")
    }

    /// The remove button sits inside the icon link's label; tapping it must only clear the icon.
    func testRemovingTheIconDoesNotOpenThePicker() {
        app.tabBars.buttons["Lists"].tap()
        app.buttons["newList"].tap()
        let name = app.textFields["listName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.existenceTimeout), "The new-list editor did not open")
        app.buttons["chooseListIcon"].tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout), "The icon picker has no search field")
        search.tap()
        search.typeText("leaf")
        let leaf = app.buttons["listSymbol.leaf"]
        XCTAssertTrue(leaf.waitForExistence(timeout: Self.existenceTimeout), "The leaf icon is not in the picker")
        leaf.tap()

        let remove = app.buttons["removeListIcon"]
        XCTAssertTrue(remove.waitForExistence(timeout: Self.existenceTimeout), "No remove button after picking an icon")
        remove.tap()

        XCTAssertTrue(remove.waitForNonExistence(timeout: Self.existenceTimeout), "The icon was not removed")
        XCTAssertFalse(app.buttons["listSymbol.leaf"].exists, "Removing the icon opened the picker")
        XCTAssertTrue(name.exists, "Removing the icon left the editor")
    }

    func testATakenNameKeepsTheEditorOpenWithWhatWasTyped() {
        app.tabBars.buttons["Lists"].tap()
        for attempt in 0..<2 {
            app.buttons["newList"].tap()
            let name = app.textFields["listName"]
            XCTAssertTrue(name.waitForExistence(timeout: Self.existenceTimeout), "The new-list editor did not open")
            name.tap()
            name.typeText("Twice")
            app.buttons["saveList"].tap()
            if attempt == 0 {
                XCTAssertTrue(app.buttons["list.Twice"].waitForExistence(timeout: Self.existenceTimeout))
            }
        }
        XCTAssertTrue(
            app.staticTexts["listEditorError"].waitForExistence(timeout: Self.existenceTimeout),
            "A taken name closed the editor instead of saying why"
        )
        XCTAssertEqual(app.textFields["listName"].value as? String, "Twice", "The name typed was lost")
    }

    func testAListsPickerLeavesOutSpeciesAlreadyInIt() {
        app.tabBars.buttons["Lists"].tap()
        app.buttons["newList"].tap()
        let name = app.textFields["listName"]
        XCTAssertTrue(name.waitForExistence(timeout: Self.existenceTimeout))
        name.tap()
        name.typeText("Once")
        app.buttons["saveList"].tap()
        let list = app.buttons["list.Once"]
        XCTAssertTrue(list.waitForExistence(timeout: Self.existenceTimeout))
        list.tap()

        for expectInPicker in [true, false] {
            app.buttons["addSpeciesToList"].tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout))
            search.tap()
            search.typeText("dandelion")
            let dandelion = app.buttons["pickSpecies.dandelion"]
            if expectInPicker {
                XCTAssertTrue(dandelion.waitForExistence(timeout: Self.existenceTimeout))
                dandelion.tap()
                XCTAssertTrue(app.staticTexts["speciesRow.dandelion"].waitForExistence(timeout: Self.existenceTimeout))
            } else {
                XCTAssertFalse(dandelion.waitForExistence(timeout: 2), "A species already in the list is offered again")
            }
        }
    }

    func testAddingAFindFromASpeciesPagePutsItOnTheMap() {
        app.tabBars.buttons["Field guide"].tap()
        let placeholder = app.buttons["fieldGuide.search.placeholder"]
        XCTAssertTrue(placeholder.waitForExistence(timeout: Self.existenceTimeout), "Field guide has no search field")
        placeholder.tap()
        let search = app.textFields["fieldGuide.search"]
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout))
        search.typeText("dandelion")
        let row = app.staticTexts["speciesRow.dandelion"]
        XCTAssertTrue(row.waitForExistence(timeout: Self.existenceTimeout), "Dandelion is not in the field guide")
        row.tap()

        let addToMap = app.buttons["addToMap.dandelion"]
        XCTAssertTrue(addToMap.waitForExistence(timeout: Self.existenceTimeout), "The species page has no Add to map button")
        addToMap.tap()

        let saveHere = app.buttons["saveFindHere"]
        XCTAssertTrue(saveHere.waitForExistence(timeout: Self.existenceTimeout), "Add to map did not put the cross up for the species")
        saveHere.tap()

        app.buttons["toggleFindsList"].tap()
        let find = app.buttons["findRow"].firstMatch
        XCTAssertTrue(find.waitForExistence(timeout: Self.existenceTimeout), "The find is not in the list")
        XCTAssertTrue(find.staticTexts["Dandelion"].exists, "The saved find is not the species the page was for")
    }

    func testDeletingAFindFromTheListAsksFirst() {
        app.tabBars.buttons["Map"].tap()
        app.buttons["addFind"].tap()
        app.buttons["chooseFindSpecies"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout))
        search.tap()
        search.typeText("dandelion")
        let dandelion = app.buttons["pickSpecies.dandelion"]
        XCTAssertTrue(dandelion.waitForExistence(timeout: Self.existenceTimeout))
        dandelion.tap()

        app.buttons["toggleFindsList"].tap()
        let row = app.buttons["findRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: Self.existenceTimeout), "The find is not in the list")
        XCTAssertTrue(row.staticTexts["Dandelion"].exists, "The list card does not name the find")
        let delete = app.buttons["deleteFindSwipe"]
        XCTAssertFalse(delete.exists, "A Delete button shows before the swipe")
        row.swipeLeft()
        XCTAssertTrue(delete.waitForExistence(timeout: Self.existenceTimeout), "Swiping a find does not offer Delete")
        delete.tap()
        let confirm = app.alerts.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: Self.existenceTimeout), "Deleting a find from the list does not ask first")
        confirm.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: Self.existenceTimeout), "The find was not deleted")
    }

    /// The delete button overlays the card's top trailing corner; tapping it must not open the species.
    func testDeletingAFindFromItsCardAsksFirst() {
        app.tabBars.buttons["Map"].tap()
        app.buttons["addFind"].tap()
        app.buttons["chooseFindSpecies"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout))
        search.tap()
        search.typeText("dandelion")
        let dandelion = app.buttons["pickSpecies.dandelion"]
        XCTAssertTrue(dandelion.waitForExistence(timeout: Self.existenceTimeout))
        dandelion.tap()

        let card = app.staticTexts["speciesRow.dandelion"]
        XCTAssertTrue(card.waitForExistence(timeout: Self.existenceTimeout), "The saved find has no card")
        app.buttons["deleteFind"].tap()
        let confirm = app.alerts.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: Self.existenceTimeout), "Deleting a find from its card does not ask first")
        XCTAssertFalse(app.staticTexts["speciesDetail.scientificName"].exists, "The delete button opened the species page")
        confirm.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: Self.existenceTimeout), "The find was not deleted")
    }

    func testSavingAFindShowsItsCardWhichOpensTheSpecies() {
        app.tabBars.buttons["Map"].tap()
        app.buttons["addFind"].tap()
        app.buttons["chooseFindSpecies"].tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: Self.existenceTimeout), "The species picker has no search field")
        search.tap()
        search.typeText("dandelion")
        let dandelion = app.buttons["pickSpecies.dandelion"]
        XCTAssertTrue(dandelion.waitForExistence(timeout: Self.existenceTimeout), "Dandelion is not in the picker")
        dandelion.tap()

        let card = app.staticTexts["speciesRow.dandelion"]
        XCTAssertTrue(card.waitForExistence(timeout: Self.existenceTimeout), "The saved find has no card")
        card.tap()

        XCTAssertTrue(
            app.staticTexts["speciesDetail.scientificName"].waitForExistence(timeout: Self.existenceTimeout),
            "The find's card did not open the species page"
        )
    }
}
