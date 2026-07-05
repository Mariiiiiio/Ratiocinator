import XCTest

/// Crash repro harness: rapidly switch analytics time-range chips.
/// Launches with -countinSkipAuth (DEBUG bypass) so no Firebase account is needed.
final class AnalyticsRangeSwitchUITests: XCTestCase {

    func testRapidRangeSwitchingDoesNotCrash() {
        let app = XCUIApplication()
        app.launchArguments = ["-countinSkipAuth", "-countin.onboardingCompleted", "YES"]
        app.launch()

        let analyticsTab = app.tabBars.buttons["分析"]
        XCTAssertTrue(analyticsTab.waitForExistence(timeout: 10), "分析 tab not found")
        analyticsTab.tap()

        let names = ["本週", "本月", "上月", "今年", "全部"]
        let first = app.buttons["本週"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5), "range chips not found")

        for round in 0..<10 {
            for name in names {
                let chip = app.buttons[name].firstMatch
                if chip.exists { chip.tap() }
            }
            XCTAssertEqual(app.state, .runningForeground, "app died on round \(round)")
        }
        XCTAssertEqual(app.state, .runningForeground)
    }
}
