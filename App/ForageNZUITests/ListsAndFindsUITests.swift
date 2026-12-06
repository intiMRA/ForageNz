import XCTest

final class ListsAndFindsUITests: XCTestCase {
    private static let existenceTimeout: TimeInterval = 5

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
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
