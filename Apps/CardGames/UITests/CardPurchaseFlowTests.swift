import StoreKit
import StoreKitTest
import XCTest

@MainActor
final class CardPurchaseFlowTests: XCTestCase {
    func testCancelTrialAndUpgradeToLifetime() async throws {
        continueAfterFailure = false
        let catalog = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "CardGames", withExtension: "storekit"))
        let store = try SKTestSession(contentsOf: catalog)
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true
        defer {
            store.clearTransactions()
            store.resetToDefaultState()
        }

        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "--isolated-practice", "--test-language", UUID().uuidString]
        app.launchEnvironment["CARDS_HOST_TEST"] = UUID().uuidString
        defer { app.terminate() }

        let access = app.buttons["card-access"]
        let trial = app.buttons["trial-start"]
        let lifetime = app.buttons["lifetime-buy"]
        let status = app.staticTexts["access-status"]
        let close = app.buttons["purchase-close"]
        let restore = app.buttons["purchase-restore"]
        let message = app.staticTexts["purchase-message"]

        func openOffers() {
            app.launch()
            if app.buttons["language-en"].waitForExistence(timeout: 3) {
                app.buttons["language-en"].tap()
            }
            XCTAssertTrue(access.waitForExistence(timeout: 8))
            access.tap()
            XCTAssertTrue(lifetime.waitForExistence(timeout: 12))
            XCTAssertTrue(trial.waitForExistence(timeout: 6))
        }

        // Verify the app sees this Xcode session before tapping either purchase button.
        openOffers()
        let purchase = try await store.buyProduct(identifier: "media.jenny.CardGames.lifetime")
        XCTAssertEqual(purchase.environment, .xcode)
        XCTAssertTrue(lifetime.waitForNonExistence(timeout: 8))
        XCTAssertTrue(status.label.contains("Lifetime access unlocked"))
        app.terminate()
        store.clearTransactions()

        openOffers()
        XCTAssertTrue(lifetime.label.contains("$4.99"))
        XCTAssertTrue(trial.label.contains("14-Day Free Trial"))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'no automatic charge'")).firstMatch.exists)
        XCTAssertTrue(lifetime.isEnabled && trial.isEnabled && restore.isEnabled)
        XCTAssertTrue(store.allTransactions().isEmpty)

        for button in [lifetime, trial] {
            // A failure leaves visible feedback. Cancellation must clear it, so a missed tap cannot pass.
            try await store.setSimulatedError(.purchase(.purchaseNotAllowed), forAPI: .purchase)
            button.tap()
            XCTAssertTrue(message.waitForExistence(timeout: 6))
            XCTAssertTrue(button.wait(for: \.isEnabled, toEqual: true, timeout: 6))
            try await store.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
            button.tap()
            // Starting the retry clears the old message before StoreKit returns.
            XCTAssertTrue(message.waitForNonExistence(timeout: 6))
            XCTAssertTrue(trial.wait(for: \.isEnabled, toEqual: true, timeout: 6))
            XCTAssertTrue(lifetime.wait(for: \.isEnabled, toEqual: true, timeout: 6))
            XCTAssertFalse(message.exists)
            XCTAssertTrue(store.allTransactions().isEmpty)
        }
        try await store.setSimulatedError(nil, forAPI: .purchase)
        trial.tap()
        XCTAssertTrue(trial.waitForNonExistence(timeout: 8))
        XCTAssertTrue(lifetime.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        XCTAssertTrue(status.label.contains("Free trial ends"))
        close.tap()
        XCTAssertTrue(access.waitForExistence(timeout: 5))
        XCTAssertEqual(access.label, "On trial")
        access.tap()
        XCTAssertTrue(lifetime.waitForExistence(timeout: 6))
        XCTAssertEqual(store.allTransactions().map(\.productIdentifier), ["media.jenny.CardGames.trial14"])

        lifetime.tap()
        XCTAssertTrue(lifetime.waitForNonExistence(timeout: 8))
        XCTAssertTrue(restore.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        XCTAssertFalse(trial.exists)
        XCTAssertTrue(status.label.contains("Lifetime access unlocked"))
        close.tap()
        XCTAssertTrue(app.buttons["card-settings"].waitForExistence(timeout: 6))
        XCTAssertFalse(access.exists)
        app.buttons["card-settings"].tap()
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        XCTAssertTrue(restore.isEnabled)
        XCTAssertEqual(store.allTransactions().count, 2)
    }
}
