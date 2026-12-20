import XCTest

final class Smoke: XCTestCase {
  @MainActor private func captureStoreScreen(_ name: String) {
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = "Store" + name
    shot.lifetime = .keepAlways
    add(shot)
  }

  @MainActor func testBrowseAndPrivacy() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launch()
    let spotlight = app.descendants(matching: .any)["spotlight"].firstMatch
    XCTAssertTrue(spotlight.waitForExistence(timeout: 35))
    XCTAssertTrue(app.buttons["startStudy"].exists)
    captureStoreScreen("Research")
    spotlight.tap()
    XCTAssertTrue(app.staticTexts["Owner Summary"].firstMatch.waitForExistence(timeout: 30))
    captureStoreScreen("Dossier")
    app.buttons["interest"].firstMatch.tap()
    XCTAssertTrue(app.buttons["study"].firstMatch.waitForExistence(timeout: 10))
    app.buttons["study"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Who pays this company?"].waitForExistence(timeout: 10))
    captureStoreScreen("Business")
    app.buttons["Numbers"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["What changed in the filings?"].waitForExistence(timeout: 10))
    let figure = app.buttons["Higher"].firstMatch
    XCTAssertTrue(figure.waitForExistence(timeout: 8))
    captureStoreScreen("Numbers")
    figure.tap()
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'The later value was'"))
        .firstMatch.waitForExistence(timeout: 8))
    app.buttons["Debate"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["What could prove you wrong?"].waitForExistence(timeout: 8))
    captureStoreScreen("Debate")
    app.buttons["Thesis"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Sign in to write a thesis"].waitForExistence(timeout: 8))
    app.navigationBars.buttons.element(boundBy: 0).tap()
    let filings = app.buttons["Filings"].firstMatch
    XCTAssertTrue(filings.waitForExistence(timeout: 30))
    filings.tap()
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Period ended'")).firstMatch
        .waitForExistence(timeout: 5))
    captureStoreScreen("Filings")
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
    let topic = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'topic-'"))
      .firstMatch
    XCTAssertTrue(topic.waitForExistence(timeout: 8))
    let member = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'contributor-'"))
      .firstMatch
    XCTAssertTrue(member.waitForExistence(timeout: 25))
    let discovery = XCTAttachment(screenshot: app.screenshot())
    discovery.name = "Community feed"
    discovery.lifetime = .keepAlways
    add(discovery)
    member.tap()
    XCTAssertTrue(app.buttons["Sign in to follow or message"].waitForExistence(timeout: 25))
    XCTAssertFalse(app.buttons["Edit public profile"].exists)
    let capture = XCTAttachment(screenshot: app.screenshot())
    capture.name = "Investor profile"
    capture.lifetime = .keepAlways
    add(capture)
    app.navigationBars.buttons.element(boundBy: 0).tap()
    let feed = app.buttons["Feed, For you"]
    XCTAssertTrue(feed.waitForExistence(timeout: 8))
    feed.tap()
    app.buttons["Portfolio showcases"].firstMatch.tap()
    XCTAssertTrue(
      app.staticTexts["Self-reported snapshots shared for discussion. Holdings can change."]
        .waitForExistence(timeout: 8))
    XCTAssertFalse(topic.exists)
    for tab in ["Messages", "Portfolio"] {
      app.tabBars.buttons[tab].tap()
      let signIn = app.buttons["Sign in to continue"]
      XCTAssertTrue(signIn.waitForExistence(timeout: 5))
      signIn.tap()
      XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 5))
      let remember = app.switches["Stay signed in on this iPhone"].firstMatch
      XCTAssertTrue(remember.waitForExistence(timeout: 5))
      XCTAssertEqual(remember.value as? String, "0")
      app.buttons["Cancel"].tap()
    }
  }
}
