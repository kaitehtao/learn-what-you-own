import XCTest

final class Smoke: XCTestCase {
  @MainActor func testBrowseAndPrivacy() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launch()
    let spotlight = app.descendants(matching: .any)["spotlight"].firstMatch
    XCTAssertTrue(spotlight.waitForExistence(timeout: 35))
    spotlight.tap()
    XCTAssertTrue(app.staticTexts["Owner Summary"].firstMatch.waitForExistence(timeout: 30))
    app.buttons["Filings"].firstMatch.tap()
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Period ended'")).firstMatch
        .waitForExistence(timeout: 5))
    app.navigationBars.buttons.element(boundBy: 0).tap()
    let search = app.textFields.firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 5))
    search.tap()
    search.typeText("MSFT")
    XCTAssertTrue(
      app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Microsoft'")).firstMatch
        .waitForExistence(timeout: 25))
    app.buttons["dismissSearch"].tap()
    app.tabBars.buttons["Community"].tap()
    XCTAssertTrue(app.textFields["Find a member by username"].waitForExistence(timeout: 6))
    for tab in ["Messages", "Portfolio"] {
      app.tabBars.buttons[tab].tap()
      let signIn = app.buttons["Sign in to continue"]
      XCTAssertTrue(signIn.waitForExistence(timeout: 5))
      signIn.tap()
      XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 5))
      app.buttons["Cancel"].tap()
    }
  }
}
