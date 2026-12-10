import XCTest

/// UI tests for the Shelf tab, launched against `#if DEBUG` `UITestScenario`s
/// so each state is reached deterministically without depending on real
/// HealthKit data or the on-disk cache.
final class ShelfUITests: XCTestCase {

  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  func testEmptyState_showsEmptyStateMessage() throws {
    // Arrange
    let app = XCUIApplication()
    app.launch(scenario: .emptyState)

    // Act: tab bar buttons expose their label text, not a custom identifier —
    // SwiftUI does not reliably propagate `.accessibilityIdentifier` through
    // `.tabItem` onto the underlying tab bar button in this OS version.
    app.tabBars.buttons["Shelf"].tap()

    // Assert
    XCTAssertTrue(app.staticTexts["shelf.emptyState"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testWithData_showsMultipleFrozenMonths() throws {
    // Arrange
    let app = XCUIApplication()
    app.launch(scenario: .withData)
    app.tabBars.buttons["Shelf"].tap()

    // Act
    let months = app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier BEGINSWITH %@", "shelf.month."))
    XCTAssertTrue(months.firstMatch.waitForExistence(timeout: 10))

    // Assert: both seeded prior months froze onto the grid, not just one.
    XCTAssertGreaterThanOrEqual(months.count, 2)
  }

  @MainActor
  func testWithData_opensAndClosesMonthDetailSheet() throws {
    // Arrange
    let app = XCUIApplication()
    app.launch(scenario: .withData)
    app.tabBars.buttons["Shelf"].tap()
    let monthTile = app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier BEGINSWITH %@", "shelf.month.")
    ).firstMatch
    XCTAssertTrue(monthTile.waitForExistence(timeout: 10))

    // Act
    monthTile.tap()

    // Assert: the detail sheet opens.
    let sheet = app.descendants(matching: .any)["shelf.monthDetail.sheet"]
    XCTAssertTrue(sheet.waitForExistence(timeout: 5))

    // Act: `MonthDetailSheet` has no close button, only the system drag
    // indicator, so dismiss it the way a user would — a swipe down.
    sheet.swipeDown()

    // Assert: the sheet is dismissed rather than stuck open.
    let dismissed = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "exists == false"), object: sheet)
    wait(for: [dismissed], timeout: 5)
  }

  @MainActor
  func testWithData_opensSystemShareSheetForFrozenMarimo() throws {
    // Arrange
    let app = XCUIApplication()
    app.launch(scenario: .withData)
    app.tabBars.buttons["Shelf"].tap()
    let monthTile = app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier BEGINSWITH %@", "shelf.month.")
    )
    .firstMatch
    XCTAssertTrue(monthTile.waitForExistence(timeout: 10))
    monthTile.tap()
    let shareButton = app.buttons["shelf.monthDetail.share"]
    XCTAssertTrue(shareButton.waitForExistence(timeout: 5))

    // Act
    shareButton.tap()

    // Assert
    XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10))
  }

  @MainActor
  func testWithData_showsMonthlyStatsAndOmitsComparisonForFirstMonth() throws {
    // Arrange
    let app = XCUIApplication()
    app.launch(scenario: .withData)
    app.tabBars.buttons["Shelf"].tap()
    let months = app.descendants(matching: .any).matching(
      NSPredicate(format: "identifier BEGINSWITH %@", "shelf.month."))
    XCTAssertTrue(months.element(boundBy: 1).waitForExistence(timeout: 10))
    let sheet = app.descendants(matching: .any)["shelf.monthDetail.sheet"]
    let comparison = app.staticTexts["shelf.monthDetail.comparison"]

    // Act
    months.firstMatch.tap()
    XCTAssertTrue(sheet.waitForExistence(timeout: 5))
    let weekday = app.buttons["shelf.monthDetail.weekday.2"]
    for _ in 0..<3 where !weekday.isHittable {
      sheet.swipeUp()
    }

    // Assert
    XCTAssertTrue(app.staticTexts["Most steps in a day"].exists)
    XCTAssertTrue(comparison.exists)
    XCTAssertTrue(weekday.isHittable)
    XCTAssertTrue(weekday.label.contains("average"))
    weekday.tap()
    XCTAssertTrue(weekday.isSelected)

    // Act
    for _ in 0..<4 where sheet.exists {
      sheet.swipeDown()
    }
    XCTAssertFalse(sheet.exists)
    months.element(boundBy: 1).tap()

    // Assert
    XCTAssertTrue(app.staticTexts["Most steps in a day"].waitForExistence(timeout: 5))
    XCTAssertFalse(comparison.exists)
  }
}
