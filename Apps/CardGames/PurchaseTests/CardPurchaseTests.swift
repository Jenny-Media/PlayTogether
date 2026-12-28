import BigTwoCore
@testable import PlayTogetherAccess
import PlayTogetherKit
import Security
import StoreKit
import StoreKitTest
import XCTest
@testable import CardGames

@MainActor
final class CardPurchaseTests: XCTestCase {
    private let suite = "CardPurchaseTests." + UUID().uuidString
    private var session: SKTestSession!
    private var defaults: UserDefaults!
    private var now = Date()

    override func setUp() async throws {
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "CardGames", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDown() async throws {
        session?.clearTransactions()
        session?.resetToDefaultState()
        defaults?.removePersistentDomain(forName: suite)
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: suite,
                       kSecAttrAccount as String: "verified-license"] as CFDictionary)
        session = nil
    }

    private func open() -> CardAccess {
        CardAccess(defaults: defaults, keychainService: suite, now: { self.now })
    }

    func testCatalogFailureAndRetryUseOnlyCardGamesProducts() async throws {
        let access = open()
        try await session.setSimulatedError(.generic(.unknown), forAPI: .loadProducts)
        await access.loadProducts()
        XCTAssertNotNil(access.catalogMessage)
        XCTAssertNil(access.lifetimeProduct)
        XCTAssertFalse(access.authorizeHosting())
        XCTAssertTrue(access.canJoin)

        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        await access.loadProducts()
        XCTAssertNil(access.catalogMessage)
        let trial = try XCTUnwrap(access.trialProduct)
        let lifetime = try XCTUnwrap(access.lifetimeProduct)
        XCTAssertEqual(trial.id, "media.jenny.CardGames.trial14")
        XCTAssertEqual(lifetime.id, "media.jenny.CardGames.lifetime")
        XCTAssertEqual(trial.type, .nonConsumable)
        XCTAssertEqual(lifetime.type, .nonConsumable)
        XCTAssertEqual(trial.price, 0)
        XCTAssertGreaterThan(lifetime.price, 0)
        XCTAssertFalse(lifetime.displayPrice.isEmpty)
        await access.purchase("media.jenny.BoardGames.lifetime")
        await access.purchase("media.jenny.FuzhouMahjong.trial14")
        XCTAssertEqual(access.tier, .free)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    func testFreeGuestWithNoPracticeLeftCanJoinAndReconnectToPaidHost() async throws {
        let guestSuite = suite + ".guest"
        let guestDefaults = try XCTUnwrap(UserDefaults(suiteName: guestSuite))
        defer { guestDefaults.removePersistentDomain(forName: guestSuite) }
        let guest = CardAccess(defaults: guestDefaults, keychainService: nil, now: { self.now })
        XCTAssertEqual(guest.remainingPractice, 2)
        XCTAssertTrue(guest.beginPractice(key: "big-two", save: Data([1])))
        XCTAssertTrue(guest.beginPractice(key: "big-two", save: Data([2])))
        XCTAssertFalse(guest.beginPractice(key: "big-two", save: Data([3])))
        XCTAssertFalse(guest.authorizeHosting())
        XCTAssertTrue(guest.canJoin)

        let host = open()
        XCTAssertFalse(host.authorizeHosting())
        let lifetime = try await session.buyProduct(identifier: CardAccess.lifetimeID)
        await host.restore()
        XCTAssertEqual(host.message, .lifetimeRestored)
        XCTAssertTrue(host.authorizeHosting())
        await lifetime.finish()

        // Exercise seat recovery in process with a separate guest allowance.
        var room = try CardMatch.room(host: "A", humanCount: 2, computerName: "CPU")
        let token = UUID()
        let connection = UUID()
        let seat = try room.join(name: "B", token: token, connection: connection)
        try room.start()
        let position = try XCTUnwrap(room.snapshot(for: connection).game)
        XCTAssertEqual(position.visible?.viewer, seat)
        XCTAssertEqual(position.visible?.hand.count, 13)
        XCTAssertEqual(position.humanCount, 2)
        room.disconnect(connection)
        XCTAssertEqual(room.phase, .paused)

        let reopened = CardAccess(defaults: guestDefaults, keychainService: nil, now: { self.now })
        XCTAssertTrue(reopened.canReconnect)
        let reconnected = UUID()
        XCTAssertEqual(try room.join(name: "B", token: token, connection: reconnected), seat)
        XCTAssertEqual(room.phase, .playing)
        XCTAssertEqual(try room.snapshot(for: reconnected).game, position)
        XCTAssertEqual(reopened.tier, .free)
        XCTAssertFalse(reopened.authorizeHosting())
        XCTAssertEqual(reopened.remainingPractice, 0)
        XCTAssertEqual(reopened.archive.saves["big-two"], Data([2]))
    }

    func testMissingTrialEntitlementAndFailedVerification() async throws {
        try await checkMissingEntitlement(CardAccess.trialID)
    }

    func testMissingLifetimeEntitlementAndFailedVerification() async throws {
        try await checkMissingEntitlement(CardAccess.lifetimeID)
    }

    private func checkMissingEntitlement(_ productID: String) async throws {
        let purchase = try await session.buyProduct(identifier: productID)
        // The out-of-process test purchase can return before latest(for:) becomes available.
        try await AppStore.sync()
        now = purchase.originalPurchaseDate.addingTimeInterval(1)
        let access = open()
        let expected: AccessTier = productID == CardAccess.lifetimeID
            ? .lifetime : .trial(ends: purchase.originalPurchaseDate.addingTimeInterval(14 * 86_400))

        // Force an empty current list even when the simulator publishes purchases immediately.
        await access.refreshEntitlements(readCurrent: { [:] })
        XCTAssertEqual(access.tier, expected)
        XCTAssertEqual(open().tier, expected)

        // A verification failure must block the fallback, even with a valid latest purchase.
        let unverified: [String: VerificationResult<Transaction>] = [
            productID: .unverified(purchase, .invalidSignature)
        ]
        await access.restore {
            await access.refreshEntitlements(readCurrent: { unverified })
        }
        XCTAssertEqual(access.message, productID == CardAccess.lifetimeID ? .unverified : .trialHistoryUnverified)
        if productID == CardAccess.trialID { XCTAssertEqual(access.trialEligibility, .unverified) }
        XCTAssertFalse(access.authorizeHosting())
        XCTAssertFalse(open().authorizeHosting())

        // A fresh restore can verify the same purchase without retaining the prior error.
        await access.restore()
        XCTAssertEqual(access.tier, expected)
        XCTAssertEqual(access.message, productID == CardAccess.lifetimeID ? .lifetimeRestored : .trialRestored)

        // A failed foreground check must invalidate an earlier success message.
        await access.refreshEntitlements(readCurrent: { unverified })
        if productID == CardAccess.lifetimeID {
            XCTAssertTrue(access.showsLifetimeWarning)
            XCTAssertEqual(access.message, .unverified)
        } else {
            XCTAssertNotEqual(access.message, .trialRestored)
        }
        // A different account with no transactions must inherit neither the purchase nor the error.
        session.clearTransactions()
        await access.restore()
        XCTAssertEqual(access.message, .nothingToRestore)
        XCTAssertEqual(access.trialEligibility, .eligible)
        XCTAssertFalse(access.authorizeHosting())
        XCTAssertFalse(open().authorizeHosting())
    }

    func testTrialSurvivesImmediateRefreshRestoreAndRelaunchUntilRefund() async throws {
        let access = open()
        await access.start()
        await access.purchase(CardAccess.trialID)
        let start = try XCTUnwrap(access.license.trialStart)
        let end = start.addingTimeInterval(14 * 86_400)
        now = start.addingTimeInterval(1)
        XCTAssertTrue(access.authorizeHosting())
        await access.refreshEntitlements()
        XCTAssertEqual(access.tier, .trial(ends: end))
        XCTAssertTrue(open().authorizeHosting())
        await access.restore()
        XCTAssertEqual(access.message, .trialRestored)
        XCTAssertEqual(open().trialEnd, end)

        let trial = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == CardAccess.trialID })
        try session.refundTransaction(identifier: trial.identifier)
        let deadline = ContinuousClock.now + .seconds(5)
        while access.tier != .free && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(access.message, .revoked)
        await access.restore()
        XCTAssertFalse(access.authorizeHosting())
        XCTAssertFalse(open().authorizeHosting())
        XCTAssertEqual(access.trialEligibility, .used)
    }

    func testRestoredTrialExpiresAtOriginalDeadlineEvenWhenOffline() async throws {
        let trial = try await session.buyProduct(identifier: CardAccess.trialID)
        let end = trial.originalPurchaseDate.addingTimeInterval(14 * 86_400)
        now = end.addingTimeInterval(-1)
        let restored = open()
        await restored.restore()
        XCTAssertEqual(restored.message, .trialRestored)
        XCTAssertEqual(restored.tier, .trial(ends: end))
        XCTAssertEqual(restored.purchaseFeedback, .trialRestored)
        XCTAssertTrue(restored.offlineCacheAvailable)
        await trial.finish()

        // Reopen from the verified local cache without starting StoreKit on this instance.
        let offline = open()
        XCTAssertTrue(offline.authorizeHosting())
        for _ in 0..<3 { XCTAssertTrue(offline.beginPractice(key: "big-two", save: Data([1]))) }
        XCTAssertEqual(offline.remainingPractice, 2)
        now = end
        restored.refreshClock()
        XCTAssertEqual(restored.tier, .free)
        XCTAssertNil(restored.purchaseFeedback)
        XCTAssertFalse(offline.authorizeHosting())
        offline.savePractice(key: "big-two", save: Data([2]))
        let expired = open()
        XCTAssertEqual(expired.archive.saves["big-two"], Data([2]))
        await expired.restore()
        XCTAssertEqual(expired.tier, .free)
        XCTAssertEqual(expired.trialEligibility, .used)
        XCTAssertEqual(expired.trialEnd, end)
        XCTAssertTrue(expired.canJoin)
        XCTAssertEqual(session.allTransactions().count, 1)
    }

    func testLifetimeCacheFailureClearsAfterSuccessfulRestore() async throws {
        final class Cache: LicenseCache {
            var writable = false
            func read() -> LicenseVault.Entry? { nil }
            func write(_ license: LicenseState, trialHistory: CachedTrialHistory?) -> Bool { writable }
        }

        let cache = Cache()
        let access = CardAccess(defaults: defaults, vault: cache, now: { self.now }, calendar: { .current })
        await access.start()
        XCTAssertEqual(access.tier, .free)
        // Exercise the verified purchase callback before trying to repair the offline cache.
        await access.purchase(CardAccess.lifetimeID)
        XCTAssertEqual(access.tier, .lifetime)
        XCTAssertFalse(access.offlineCacheAvailable)

        cache.writable = true
        await access.restore()
        XCTAssertEqual(access.message, .lifetimeRestored)
        XCTAssertTrue(access.offlineCacheAvailable)
    }

    func testLifetimeRefundRemovesOfflineHostingButPreservesTheCurrentGame() async throws {
        let access = open()
        XCTAssertTrue(access.beginPractice(key: "big-two", save: Data([1])))
        XCTAssertTrue(access.beginPractice(key: "big-two", save: Data([2])))
        await access.start()
        XCTAssertEqual(access.tier, .free)
        // Exercise the same verified purchase completion as the screen. An out-of-process
        // test purchase can finish before StoreKit publishes the entitlement to this app.
        await access.purchase(CardAccess.lifetimeID)
        XCTAssertEqual(access.tier, .lifetime)
        await access.refreshEntitlements()
        XCTAssertTrue(access.authorizeHosting())
        XCTAssertTrue(open().authorizeHosting())
        XCTAssertTrue(access.beginPractice(key: "big-two", save: Data([3])))
        XCTAssertTrue(open().authorizeHosting())

        let purchase = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == CardAccess.lifetimeID })
        XCTAssertEqual(session.allTransactions().count, 1)
        let reopened = open()
        await reopened.restore()
        XCTAssertEqual(reopened.message, .lifetimeRestored)
        guard case .verified(let grant)? = await Transaction.latest(for: CardAccess.lifetimeID) else {
            return XCTFail("The purchased lifetime product is missing from StoreKit.")
        }
        XCTAssertEqual(grant.id, UInt64(purchase.identifier))
        XCTAssertNil(grant.revocationDate)
        try session.refundTransaction(identifier: purchase.identifier)
        let deadline = ContinuousClock.now + .seconds(5)
        while access.tier == .lifetime && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        if access.tier == .lifetime {
            if case .verified(let record)? = await Transaction.latest(for: CardAccess.lifetimeID) {
                XCTFail("StoreKit returned a verified record. Revoked = \(record.revocationDate != nil), access message = \(String(describing: access.message))")
            } else {
                XCTFail("StoreKit had no verified lifetime record after the refund.")
            }
        }
        XCTAssertEqual(access.tier, .free)
        XCTAssertEqual(access.message, .revoked)
        XCTAssertFalse(access.authorizeHosting())
        access.savePractice(key: "big-two", save: Data([4]))
        let offline = open()
        XCTAssertFalse(offline.authorizeHosting())
        XCTAssertFalse(offline.beginPractice(key: "big-two", save: Data([5])))
        XCTAssertEqual(offline.archive.saves["big-two"], Data([4]))
        XCTAssertTrue(offline.canReconnect)
        // An inactive instance that missed the listener update also reconciles on foreground.
        await reopened.refreshEntitlements()
        XCTAssertFalse(reopened.authorizeHosting())
    }

    func testCancelledAndDeniedPurchasesDoNotGrantAccess() async throws {
        let access = open()
        await access.start()
        XCTAssertEqual(access.tier, .free)
        XCTAssertEqual(access.trialEligibility, .eligible)
        await access.loadProducts()
        XCTAssertEqual(access.trialProduct?.price, 0)
        XCTAssertEqual(access.lifetimeProduct?.price, Decimal(string: "4.99"))
        for id in [CardAccess.trialID, CardAccess.lifetimeID] {
            try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
            await access.purchase(id)
            XCTAssertNil(access.message)
            XCTAssertFalse(access.authorizeHosting())
            XCTAssertEqual(access.tier, .free)
            XCTAssertTrue(access.canJoin)
            XCTAssertEqual(access.trialEligibility, .eligible)
            XCTAssertTrue(session.allTransactions().isEmpty)
            try await session.setSimulatedError(.purchase(.purchaseNotAllowed), forAPI: .purchase)
            await access.purchase(id)
            XCTAssertEqual(access.message, .purchaseNotAllowed)
            XCTAssertFalse(access.authorizeHosting())
            XCTAssertTrue(session.allTransactions().isEmpty)
        }
    }

    func testTrialUpgradeLifetimeRestoreAndRelaunch() async throws {
        let access = open()
        await access.start()
        await access.purchase(CardAccess.trialID)
        let start = try XCTUnwrap(access.license.trialStart)
        now = start.addingTimeInterval(120)
        access.refreshClock()
        XCTAssertEqual(access.tier, .trial(ends: start.addingTimeInterval(14 * 86_400)))
        await access.purchase(CardAccess.lifetimeID)
        XCTAssertEqual(access.tier, .lifetime)
        XCTAssertTrue(access.authorizeHosting())
        XCTAssertEqual(session.allTransactions().count, 2)
        // The trial is still valid. A failed upgrade verification must be visible
        // until a foreground entitlement check verifies the lifetime purchase.
        try await AppStore.sync()
        let retry = open()
        guard case .verified(let trial) = await Transaction.latest(for: CardAccess.trialID),
              case .verified(let lifetime) = await Transaction.latest(for: CardAccess.lifetimeID) else {
            return XCTFail("Expected both local purchases")
        }
        let mixed: [String: VerificationResult<Transaction>] = [
            CardAccess.trialID: .verified(trial),
            CardAccess.lifetimeID: .unverified(lifetime, .invalidSignature)
        ]
        await retry.restore { await retry.refreshEntitlements(readCurrent: { mixed }) }
        XCTAssertEqual(retry.message, .unverified)
        XCTAssertTrue(retry.lifetimeVerificationFailed)
        XCTAssertEqual(retry.tier, .trial(ends: start.addingTimeInterval(14 * 86_400)))
        XCTAssertEqual(open().tier, retry.tier)
        await retry.refreshEntitlements()
        XCTAssertEqual(retry.tier, .lifetime)
        XCTAssertNil(retry.message)
        XCTAssertFalse(retry.showsLifetimeWarning)

        // A late trial update can change the message without verifying the upgrade.
        await retry.restore { await retry.refreshEntitlements(readCurrent: { mixed }) }
        XCTAssertTrue(retry.applyVerifiedPurchase(productID: trial.productID, originalID: trial.originalID,
                                                   start: trial.originalPurchaseDate, revoked: false))
        XCTAssertEqual(retry.message, .updated)
        XCTAssertTrue(retry.showsLifetimeWarning)
        await retry.refreshEntitlements(readCurrent: { mixed })
        XCTAssertTrue(retry.showsLifetimeWarning)
        await retry.refreshEntitlements()
        XCTAssertEqual(retry.tier, .lifetime)
        XCTAssertFalse(retry.lifetimeVerificationFailed)
        XCTAssertFalse(retry.showsLifetimeWarning)
        XCTAssertNotEqual(retry.message, .unverified)
        now = start.addingTimeInterval(15 * 86_400)
        let reopened = open()
        XCTAssertEqual(reopened.tier, .lifetime)
        await reopened.restore()
        XCTAssertEqual(reopened.message, .lifetimeRestored)
        XCTAssertEqual(reopened.tier, .lifetime)
        XCTAssertTrue(open().authorizeHosting())
    }

    func testTrialVerificationWarningOutlivesIndependentLifetimeFailure() async throws {
        let trial = try await session.buyProduct(identifier: CardAccess.trialID)
        let lifetime = try await session.buyProduct(identifier: CardAccess.lifetimeID)
        let access = open()
        let failedTrial = VerificationResult<Transaction>.unverified(trial, .invalidSignature)
        await access.restore {
            await access.refreshEntitlements(readCurrent: {
                [CardAccess.trialID: failedTrial, CardAccess.lifetimeID: .unverified(lifetime, .invalidSignature)]
            })
        }
        XCTAssertTrue(access.showsLifetimeWarning)
        XCTAssertTrue(access.showsTrialWarning)
        XCTAssertNil(access.purchaseFeedback)

        // Only the trial remains unverified after a foreground refresh.
        session.clearTransactions()
        try await AppStore.sync()
        await access.refreshEntitlements(readCurrent: { [CardAccess.trialID: failedTrial] })
        XCTAssertFalse(access.showsLifetimeWarning)
        XCTAssertTrue(access.showsTrialWarning)
        XCTAssertNil(access.purchaseFeedback)
        XCTAssertFalse(access.authorizeHosting())

        await access.restore()
        XCTAssertFalse(access.showsTrialWarning)
        XCTAssertEqual(access.purchaseFeedback, .nothingToRestore)
    }

    func testFailedPurchaseCancellationAndPendingRetryDoNotGrantUnverifiedAccess() async throws {
        let access = open()
        let id = CardAccess.lifetimeID
        await access.start()
        try await session.setSimulatedError(.generic(.unknown), forAPI: .purchase)
        await access.purchase(id)
        XCTAssertEqual(access.message, .purchaseIncomplete)
        XCTAssertFalse(access.authorizeHosting())
        XCTAssertTrue(access.canJoin)
        try await session.setSimulatedError(nil, forAPI: .purchase)
        await access.complete(.userCancelled, productID: id)
        XCTAssertNil(access.message)
        await access.complete(.pending, productID: id)
        XCTAssertEqual(access.message, .pendingApproval)
        await access.complete(.userCancelled, productID: id)
        XCTAssertEqual(access.message, .approvalStatusUnknown)
        XCTAssertTrue(access.pending.contains(id))
        XCTAssertFalse(open().authorizeHosting())
        XCTAssertTrue(session.allTransactions().isEmpty)
        await access.purchase(id)
        XCTAssertEqual(access.tier, .lifetime)
        XCTAssertTrue(access.pending.isEmpty)
        XCTAssertTrue(open().authorizeHosting())
    }

    func testRestoreFailurePreservesVerifiedOfflineAccessAndCanBeRetried() async throws {
        let access = open()
        await access.start()
        await access.purchase(CardAccess.lifetimeID)
        let offline = open()
        XCTAssertTrue(offline.authorizeHosting())
        try await session.setSimulatedError(.generic(.unknown), forAPI: .appStoreSync)
        await offline.restore()
        XCTAssertEqual(offline.message, .restoreFailed)
        XCTAssertTrue(offline.authorizeHosting())
        XCTAssertTrue(open().authorizeHosting())
        try await session.setSimulatedError(nil, forAPI: .appStoreSync)
        await offline.restore()
        XCTAssertEqual(offline.message, .lifetimeRestored)
    }

    func testImmediateTrialGrantWithDeviceClockAndColdRead() async throws {
        let access = CardAccess(defaults: defaults, keychainService: suite)
        await access.start()
        await access.loadProducts()
        try await session.setSimulatedError(.generic(.unknown), forAPI: .purchase)
        await access.purchase(CardAccess.trialID)
        XCTAssertFalse(access.canHost)
        XCTAssertEqual(access.trialEligibility, .eligible)
        XCTAssertTrue(session.allTransactions().isEmpty)
        try await session.setSimulatedError(nil, forAPI: .purchase)
        await access.purchase(CardAccess.trialID)
        let date = try XCTUnwrap(access.license.trialStart)
        let expected = AccessTier.trial(ends: date.addingTimeInterval(14 * 86_400))
        XCTAssertEqual(access.tier, expected)
        XCTAssertTrue(access.canHost)
        let cold = CardAccess(defaults: defaults, keychainService: suite)
        XCTAssertEqual(cold.tier, expected)
        XCTAssertTrue(cold.authorizeHosting())
        XCTAssertEqual(session.allTransactions().count, 1)
    }
}
