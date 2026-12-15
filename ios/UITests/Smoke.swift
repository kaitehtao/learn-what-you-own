import XCTest

final class Smoke: XCTestCase {
  @MainActor func testBrowseAndPrivacy() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launch()
    let spotlight = app.descendants(matching: .any)["spotlight"].firstMatch
    XCTAssertTrue(spotlight.waitForExistence(timeout: 35))
    XCTAssertTrue(app.buttons["startStudy"].exists)
    spotlight.tap()
    XCTAssertTrue(app.staticTexts["Owner Summary"].firstMatch.waitForExistence(timeout: 30))
    app.buttons["study"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Who pays this company?"].waitForExistence(timeout: 10))
    app.buttons["Numbers"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["What changed in the filings?"].waitForExistence(timeout: 10))
    let figure = app.buttons["Higher"].firstMatch
    XCTAssertTrue(figure.waitForExistence(timeout: 8))
    figure.tap()
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'The later value was'"))
        .firstMatch.waitForExistence(timeout: 8))
    app.buttons["Debate"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["What could prove you wrong?"].waitForExistence(timeout: 8))
    app.buttons["Thesis"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Sign in to write a thesis"].waitForExistence(timeout: 8))
    app.navigationBars.buttons.element(boundBy: 0).tap()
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
