import XCTest

final class TableSnapUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCaptureStoreScreens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestMode"]
        app.launch()

        // 1. Home Screen
        let scanButton = app.buttons["primaryScanButton"]
        XCTAssertTrue(scanButton.waitForExistence(timeout: 8))
        saveScreenshot(named: "01_Home")

        // 2. Interactive Spreadsheet Editor
        let quoteRow = app.buttons["docRow_Q4 Vendor Quote"]
        XCTAssertTrue(quoteRow.waitForExistence(timeout: 5))
        quoteRow.tap()

        let exportBtn = app.buttons["exportButton"]
        XCTAssertTrue(exportBtn.waitForExistence(timeout: 5))
        saveScreenshot(named: "02_TableEditor")

        // 3. Export Sheet (.xlsx / .csv / Copy for Excel)
        exportBtn.tap()
        let quickCopy = app.buttons["quickCopyButton"]
        XCTAssertTrue(quickCopy.waitForExistence(timeout: 5))
        saveScreenshot(named: "03_ExportSheet")

        // Dismiss Export Sheet and return Home
        app.buttons["exportDoneButton"].tap()
        sleep(1)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // 4. Text Mode Document
        let leaseRow = app.buttons["docRow_Signed Lease Addendum"]
        if leaseRow.waitForExistence(timeout: 5) {
            leaseRow.tap()
            sleep(1)
            saveScreenshot(named: "04_TextEditor")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        // 5. Paywall Screen
        let proBtn = app.buttons["proUpgradeButton"]
        if proBtn.waitForExistence(timeout: 5) {
            proBtn.tap()
            let continueBtn = app.buttons["paywallContinueButton"]
            XCTAssertTrue(continueBtn.waitForExistence(timeout: 5))
            saveScreenshot(named: "05_Paywall")
        }
    }

    private func saveScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
