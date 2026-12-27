#if DEBUG && targetEnvironment(simulator)
import PlayTogetherAccess
import Security
import StoreKit
import StoreKitTest
import XCTest
@testable import BoardGames

/// Use Xcode transactions in a private suite. The injected action only
/// returns StoreKit's own verification result. No purchase sheet is opened.
@MainActor
final class YashiStoreTests: XCTestCase {
    func testWindowPurchaseActionAndRestore() async throws {
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "BoardGames", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        let name = "YashiStoreTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer {
            session.clearTransactions()
            session.resetToDefaultState()
            defaults.removePersistentDomain(forName: name)
            SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                           kSecAttrService as String: name,
                           kSecAttrAccount as String: "verified-license"] as CFDictionary)
        }

        let access = BoardAccess(defaults: defaults, keychainService: name)
        await access.start()
        XCTAssertEqual(access.tier, .free)
        let id = BoardAccess.lifetimeID
        var presented: [String] = []
        await access.purchase(id) { product in
            presented.append(product.id)
            return .userCancelled
        }
        XCTAssertEqual(presented, [id])
        XCTAssertEqual(access.tier, .free)
        await access.purchase(id) { _ in .pending }
        XCTAssertEqual(access.message, .pendingApproval)
        XCTAssertFalse(access.authorizeHosting())
        XCTAssertTrue(session.allTransactions().isEmpty)

        for identifier in [BoardAccess.trialID, id] {
            await access.purchase(identifier) { product in
                XCTAssertEqual(product.id, identifier)
                let sale = try await session.buyProduct(identifier: product.id)
                // SKTestSession can complete before the app's StoreKit view
                // publishes the transaction. Only accept the exact new sale.
                let limit = ContinuousClock.now + .seconds(8)
                repeat {
                    if let result = await Transaction.latest(for: product.id),
                       case .verified(let verified) = result, verified.id == sale.id {
                        return .success(result)
                    }
                    try await Task.sleep(for: .milliseconds(50))
                } while ContinuousClock.now < limit
                XCTFail("Missing verified local transaction for \(identifier)")
                return .userCancelled
            }
            if identifier == BoardAccess.trialID {
                guard case .trial = access.tier else { return XCTFail("Expected a trial") }
            } else {
                XCTAssertEqual(access.tier, .lifetime)
            }
        }
        XCTAssertEqual(session.allTransactions().count, 2)
        let reopened = BoardAccess(defaults: defaults, keychainService: name)
        XCTAssertTrue(reopened.authorizeHosting())
        await reopened.restore()
        XCTAssertEqual(reopened.tier, .lifetime)
        XCTAssertEqual(reopened.message, .lifetimeRestored)
    }
}
#endif
