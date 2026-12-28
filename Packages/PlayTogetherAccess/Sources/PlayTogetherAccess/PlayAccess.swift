import Foundation
import Observation
import OSLog
import StoreKit

public enum TrialStatus: Equatable, Sendable { case checking, eligible, used, unverified }
public enum AccessMessage: Equatable, Sendable {
    case trialUnavailable, lifetimePriceUnavailable, catalogUnavailable, trialAlreadyUsed, trialHistoryUnverified
    case lifetimePriceRequired, purchaseNotAllowed, productUnavailable, storefrontUnavailable
    case purchaseIncomplete, pendingApproval, approvalStatusUnknown, unverified, updated, revoked
    case lifetimeRestored, trialRestored, nothingToRestore, restoreFailed
}

@MainActor
@Observable
public final class PlayAccess<Policy: AccessPolicy> {
    public typealias TrialEligibility = TrialStatus
    public typealias Message = AccessMessage
    public typealias Archive = PracticeArchive<Policy>

    public nonisolated static var trialID: String { Policy.productNamespace + ".trial14" }
    public nonisolated static var lifetimeID: String { Policy.productNamespace + ".lifetime" }
    public nonisolated static var archiveKey: String { Policy.archiveKey }
    public private(set) var license: LicenseState
    public private(set) var trialEligibility: TrialEligibility = .checking
    public private(set) var lifetimeVerificationFailed = false
    public private(set) var archive: Archive
    public private(set) var clock: Date
    public private(set) var products: [String: Product] = [:]
    private enum Operation { case purchase, restore }
    private var operation: Operation?
    public var busy: Bool { operation != nil }
    public var isRestoring: Bool { operation == .restore }
    public private(set) var loadingProducts = false
    public private(set) var catalogMessage: Message?
    public private(set) var offlineCacheAvailable = true
    public private(set) var pending = Set<String>()
    public private(set) var message: Message?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let vault: (any LicenseCache)?
    @ObservationIgnored private var lastVerifiedTrial: CachedTrialHistory?
    @ObservationIgnored private let currentDate: @MainActor () -> Date
    @ObservationIgnored private let currentCalendar: @MainActor () -> Calendar
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var entitlementRevision = 0
    @ObservationIgnored private var started = false
    @ObservationIgnored private let storeLog = Logger(subsystem: Policy.productNamespace, category: "StoreKit")

    public convenience init(defaults: UserDefaults = .standard,
                            keychainService: String? = Policy.keychainService,
                            now: @escaping @MainActor () -> Date = { Date() },
                            calendar: @escaping @MainActor () -> Calendar = {
                                var calendar = Calendar(identifier: .gregorian)
                                calendar.timeZone = .current
                                return calendar
                            }) {
        self.init(defaults: defaults, vault: keychainService.map(LicenseVault.init), now: now, calendar: calendar)
    }

    init(defaults: UserDefaults, vault: (any LicenseCache)?,
         now: @escaping @MainActor () -> Date, calendar: @escaping @MainActor () -> Calendar) {
        self.vault = vault
        self.defaults = defaults
        currentDate = now
        currentCalendar = calendar
        let cached = vault?.read()
        license = LicenseState(lifetime: cached?.lifetime ?? false, trialStart: cached?.trialStart)
        // Earlier cache entries contain the verified start but no original transaction ID.
        let history = cached?.trialHistory ?? (cached?.trialStart).map { CachedTrialHistory(originalID: nil, start: $0) }
        lastVerifiedTrial = history
        var stored = defaults.data(forKey: Self.archiveKey).flatMap { data in
            (try? JSONDecoder().decode(Archive.self, from: data)) ?? Policy.recoverArchive(data, in: defaults)
        } ?? Archive()
        if stored.firstTrialStart == nil, let history {
            if let originalID = history.originalID { stored.selectTrial((originalID, history.start)) }
            else { stored.recordTrialStart(history.start) }
        }
        Policy.migrateSaves(&stored.saves, from: defaults)
        let date = now()
        let checkpoint = defaults.object(forKey: Policy.clockKey) as? Date
        clock = stored.observe(max(checkpoint ?? date, date), calendar: calendar())
        archive = stored
        persist()
    }

    deinit { listener?.cancel() }
    public var tier: AccessTier { license.tier(at: clock) }
    // A guest never needs to own the host’s purchase, even on a later reconnect.
    public var canJoin: Bool { true }
    public var canReconnect: Bool { true }
    public var canHost: Bool { tier != .free }
    public var remainingPractice: Int { archive.remaining }
    public var canBeginPractice: Bool { tier != .free || remainingPractice > 0 }
    public var hasUsedTrial: Bool { archive.firstTrialStart != nil || license.trialStart != nil }
    public var trialProduct: Product? { products[Self.trialID] }
    public var lifetimeProduct: Product? { products[Self.lifetimeID] }
    public var trialEnd: Date? { license.trialEnd }

    public func refreshClock() {
        refreshClock(savingArchive: false)
    }

    private func refreshClock(savingArchive: Bool) {
        let previousDay = archive.usageDay
        let previousClock = clock
        clock = archive.observe(currentDate(), calendar: currentCalendar())
        if savingArchive || previousDay != archive.usageDay {
            persist()
        } else if clock > previousClock {
            // Keep rollback protection across launches without rewriting an unchanged save.
            defaults.set(clock, forKey: Policy.clockKey)
        }
    }
    public func authorizeHosting() -> Bool { refreshClock(); return canHost }

    public func beginPractice(key: String, save: Policy.Save) -> Bool {
        let allowed = archive.beginPractice(key: key, save: save, license: license,
                                            at: currentDate(), calendar: currentCalendar())
        clock = archive.lastSeen ?? currentDate()
        persist()
        return allowed
    }

    /// Continue an existing game even after expiry or revocation, without another charge.
    public func savePractice(key: String, save: Policy.Save) {
        guard archive.saves[key] != nil else { return }
        archive.saves[key] = save
        refreshClock(savingArchive: true)
    }

    /// Opt in to a checked write when replacing an existing position. Keep the
    /// charge and save in one value, and publish neither until defaults accepts
    /// it. Readback checks the local store, not a guarantee of disk durability.
    @discardableResult
    public func commitPractice(key: String, save: Policy.Save, starting: Bool) -> Bool {
        guard let current = defaults.data(forKey: Self.archiveKey),
              let stored = try? JSONDecoder().decode(Archive.self, from: current),
              stored.saves == archive.saves else { return false }

        refreshClock()
        var candidate = archive
        if starting {
            guard candidate.beginPractice(key: key, save: save, license: license,
                                          at: clock, calendar: currentCalendar()) else { return false }
        } else {
            guard candidate.saves[key] != nil else { return false }
            candidate.saves[key] = save
        }
        guard let encoded = try? JSONEncoder().encode(candidate) else { return false }
        defaults.set(encoded, forKey: Self.archiveKey)
        guard defaults.data(forKey: Self.archiveKey) == encoded else { return false }
        archive = candidate
        return true
    }

    /// Consolidate legacy slots without changing the allowance or reviving old saves on launch.
    @discardableResult
    public func replaceSaves(_ saves: [String: Policy.Save], removingLegacyKeys keys: [String] = []) -> Bool {
        var updated = archive
        updated.saves = saves
        guard let data = try? JSONEncoder().encode(updated) else { return false }
        for key in keys { defaults.removeObject(forKey: key) }
        defaults.set(data, forKey: Self.archiveKey)
        archive = updated
        return true
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(archive) { defaults.set(data, forKey: Self.archiveKey) }
    }

    public func start() async {
        guard !started else { return }
        started = true
        listener = Task { [weak self] in
            for await result in Transaction.updates {
                guard !Task.isCancelled, let self else { return }
                await accept(result)
            }
        }
        await refreshEntitlements()
        #if DEBUG
        // A declined Ask to Buy request leaves the app with a pending result and no update.
        if ProcessInfo.processInfo.arguments.contains("--ui-test-pending-lifetime") {
            await complete(.pending, productID: Self.lifetimeID)
        }
        #endif
    }

    private static func currentPurchases() async -> [String: VerificationResult<Transaction>] {
        var current: [String: VerificationResult<Transaction>] = [:]
        for await result in Transaction.currentEntitlements {
            switch result {
            case .verified(let transaction) where Self.owns(transaction.productID):
                current[transaction.productID] = result
            case .unverified(let candidate, _) where Self.owns(candidate.productID):
                // Missing and unverified are different. Never replace a verification
                // failure with a grant from purchase history.
                if current[candidate.productID] == nil { current[candidate.productID] = result }
            default: break
            }
        }

        return current
    }

    public func refreshEntitlements() async {
        await refreshEntitlements(readCurrent: Self.currentPurchases)
    }

    func refreshEntitlements(readCurrent: () async -> [String: VerificationResult<Transaction>]) async {
        let revision = entitlementRevision
        let current = await readCurrent()
        // StoreKit can return a verified purchase before listing it in currentEntitlements.
        // Check the current customer's latest transaction only for missing products.
        var trial = current[Self.trialID]
        var lifetime = current[Self.lifetimeID]
        if trial == nil { trial = await Transaction.latest(for: Self.trialID) }
        if lifetime == nil { lifetime = await Transaction.latest(for: Self.lifetimeID) }

        // A purchase/update that arrived during enumeration is newer than this snapshot.
        guard entitlementRevision == revision else { await refreshEntitlements(readCurrent: readCurrent); return }
        let trialGrant = Self.grant(trial, for: Self.trialID, isCurrent: current[Self.trialID] != nil)
        let fullGrant = Self.grant(lifetime, for: Self.lifetimeID, isCurrent: current[Self.lifetimeID] != nil)
        // A failed verification never grants access, but it isn't an empty purchase history.
        let unverified = if case .unverified = lifetime { true } else { false }
        // Keep trial history even after a refund. The original start still controls expiry.
        reconcile(LicenseState(lifetime: fullGrant != nil, trialStart: trialGrant?.originalPurchaseDate),
                  trialHistory: trial, lifetimeUnverified: unverified)
    }

    private static func grant(_ result: VerificationResult<Transaction>?, for productID: String,
                              isCurrent: Bool) -> Transaction? {
        guard case .verified(let transaction) = result,
              transaction.productID == productID, transaction.appBundleID == Bundle.main.bundleIdentifier,
              transaction.productType == .nonConsumable, transaction.revocationDate == nil,
              transaction.expirationDate == nil, !transaction.isUpgraded,
              // Only the current entitlement list can confirm continued family access.
              isCurrent || transaction.ownershipType == .purchased else { return nil }
        return transaction
    }

    private func reconcile(_ current: LicenseState, trialHistory: VerificationResult<Transaction>?,
                           lifetimeUnverified: Bool = false) {
        entitlementRevision += 1
        // A foreground refresh may resolve a restore warning without a second tap.
        if lifetimeVerificationFailed, !lifetimeUnverified, message == .unverified { message = nil }
        lifetimeVerificationFailed = lifetimeUnverified
        var refreshed = current
        let trialChanged: Bool
        switch trialHistory {
        case .verified(let transaction):
            trialChanged = recordVerifiedTrial(id: transaction.originalID, start: transaction.originalPurchaseDate)
            if refreshed.trialStart != nil { refreshed.trialStart = archive.firstTrialStart }
            trialEligibility = .used
        case .unverified:
            refreshed.trialStart = nil
            trialChanged = false
            trialEligibility = .unverified
        case nil:
            lastVerifiedTrial = nil
            trialChanged = archive.selectTrial(nil)
            trialEligibility = .eligible
        }
        if trialEligibility != .unverified, message == .trialHistoryUnverified { message = nil }
        license = refreshed
        for id in pending where hasVerifiedPurchase(id) {
            pending.remove(id)
            message = .updated
        }
        offlineCacheAvailable = vault?.write(license, trialHistory: lastVerifiedTrial) ?? true
        refreshClock(savingArchive: trialChanged)
        // A result from an earlier restore is only valid while the same access
        // is still verified. Don't report a fresh restore on a passive refresh.
        if let previous = message, [.lifetimeRestored, .trialRestored, .nothingToRestore].contains(previous),
           previous != restoreResult {
            message = lifetimeVerificationFailed ? .unverified : nil
        }
    }

    private func recordVerifiedTrial(id: UInt64, start: Date) -> Bool {
        let changed = archive.selectTrial((id, start))
        lastVerifiedTrial = CachedTrialHistory(originalID: id, start: archive.firstTrialStart ?? start)
        return changed
    }

    #if DEBUG
    // Support the host app’s StoreKitTest fixtures across the package boundary.
    @_spi(Testing)
    public func simulateEntitlements(_ current: LicenseState, trialHistory: VerificationResult<Transaction>?,
                                     simulateCacheFailure: Bool = false, lifetimeUnverified: Bool = false) {
        reconcile(current, trialHistory: trialHistory, lifetimeUnverified: lifetimeUnverified)
        if simulateCacheFailure { offlineCacheAvailable = false }
    }

    @_spi(Testing)
    public func simulateFailedRestore(after delay: Duration) async {
        await restore {
            try await Task.sleep(for: delay)
            throw URLError(.notConnectedToInternet)
        }
    }
    #endif

    public func loadProducts() async {
        guard !loadingProducts else { return }
        loadingProducts = true
        defer { loadingProducts = false }
        do {
            let loaded = try await Product.products(for: [Self.trialID, Self.lifetimeID])
            guard !Task.isCancelled else { return }
            products = Dictionary(uniqueKeysWithValues: loaded.filter { $0.type == .nonConsumable }.map { ($0.id, $0) })
            if let trialProduct, trialProduct.price != 0 {
                storeLog.error("The trial product returned a nonzero price")
                products.removeValue(forKey: Self.trialID)
            }
            switch (trialProduct != nil, lifetimeProduct != nil) {
            case (true, true): catalogMessage = nil
            case (false, true): catalogMessage = .trialUnavailable
            case (_, false): catalogMessage = .lifetimePriceUnavailable
            }
            if products.count < 2 {
                let returned = loaded.map(\.id).sorted().joined(separator: ", ")
                storeLog.warning("Incomplete product catalog. StoreKit returned [\(returned, privacy: .public)]")
            }
        } catch {
            guard !Task.isCancelled else { return }
            let error = error as NSError
            storeLog.error("Product request failed: \(error.domain, privacy: .public) \(error.code)")
            catalogMessage = .catalogUnavailable
        }
    }

    private static func owns(_ productID: String) -> Bool {
        productID == trialID || productID == lifetimeID
    }

    #if os(visionOS)
    /// Use the scene-bound StoreKit action from the presenting window.
    public func purchase(
        _ productID: String, presenting: @MainActor (Product) async throws -> Product.PurchaseResult
    ) async {
        await performPurchase(productID, presenting: presenting)
    }
    #else
    public func purchase(_ productID: String) async {
        await performPurchase(productID) { try await $0.purchase() }
    }
    #endif

    private func performPurchase(
        _ productID: String, presenting: @MainActor (Product) async throws -> Product.PurchaseResult
    ) async {
        guard !busy, !loadingProducts, Self.owns(productID) else { return }
        operation = .purchase
        message = nil
        defer { operation = nil }
        if productID == Self.trialID {
            if trialEligibility == .checking { await refreshEntitlements() }
            if trialEligibility == .eligible, trialProduct == nil { await loadProducts() }
            guard trialEligibility == .eligible else {
                message = trialEligibility == .used ? .trialAlreadyUsed : .trialHistoryUnverified
                return
            }
        } else if lifetimeProduct == nil {
            await loadProducts()
        }
        guard let product = products[productID] else { return }
        if productID == Self.trialID, lifetimeProduct == nil {
            message = .lifetimePriceRequired
            return
        }
        do { await complete(try await presenting(product), productID: productID) }
        catch where hasVerifiedPurchase(productID) { return }
        catch StoreKitError.userCancelled { await complete(.userCancelled, productID: productID) }
        catch Product.PurchaseError.purchaseNotAllowed {
            message = .purchaseNotAllowed
        } catch Product.PurchaseError.productUnavailable {
            catalogMessage = .productUnavailable
            products.removeValue(forKey: productID)
        } catch StoreKitError.notAvailableInStorefront {
            catalogMessage = .storefrontUnavailable
            products.removeValue(forKey: productID)
        } catch {
            let error = error as NSError
            storeLog.error("Purchase failed for \(productID, privacy: .public): \(error.domain, privacy: .public) \(error.code)")
            message = .purchaseIncomplete
        }
    }
    private func hasVerifiedPurchase(_ productID: String?) -> Bool {
        switch productID {
        case Self.lifetimeID: license.lifetime
        case Self.trialID: license.trialStart != nil
        default: false
        }
    }
    public func complete(_ result: Product.PurchaseResult, productID: String? = nil) async {
        if let productID, !Self.owns(productID) { return }
        switch result {
        case .success(let verification):
            if case .unverified = verification, hasVerifiedPurchase(productID) { return }
            await accept(verification, purchasedProductID: productID)
        // The listener can deliver a verified approval before an in-flight retry returns.
        case _ where hasVerifiedPurchase(productID): return
        case .userCancelled:
            if let productID, pending.contains(productID) {
                message = .approvalStatusUnknown
            } else {
                message = nil
            }
        case .pending:
            if let productID { pending.insert(productID) }
            message = .pendingApproval
        @unknown default: message = .purchaseIncomplete
        }
    }

    private func accept(_ result: VerificationResult<Transaction>, purchasedProductID: String? = nil) async {
        switch result {
        case .unverified(let candidate, _):
            applyUnverifiedPurchase(productID: candidate.productID, purchasedProductID: purchasedProductID)
        case .verified(let transaction):
            guard purchasedProductID == nil || purchasedProductID == transaction.productID,
                  transaction.productType == .nonConsumable,
                  applyVerifiedPurchase(productID: transaction.productID, originalID: transaction.originalID,
                                        start: transaction.originalPurchaseDate, revoked: transaction.revocationDate != nil)
            else { return }
            await transaction.finish()
        }
    }

    func applyUnverifiedPurchase(productID: String, purchasedProductID: String? = nil) {
        guard Self.owns(productID), purchasedProductID == nil || purchasedProductID == productID else { return }
        entitlementRevision += 1
        message = .unverified
        if productID == Self.lifetimeID {
            lifetimeVerificationFailed = true
        } else {
            if trialEligibility != .used {
                trialEligibility = .unverified
                message = .trialHistoryUnverified
            }
        }
    }

    /// Only verified non-consumables reach this point. Leave unrelated purchases unfinished.
    func applyVerifiedPurchase(productID: String, originalID: UInt64, start: Date, revoked: Bool) -> Bool {
        guard Self.owns(productID) else { return false }
        entitlementRevision += 1
        pending.remove(productID)
        var trialChanged = false
        if productID == Self.lifetimeID {
            lifetimeVerificationFailed = false
            license.lifetime = !revoked
        } else {
            trialChanged = recordVerifiedTrial(id: originalID, start: start)
            trialEligibility = .used
            license.trialStart = revoked ? nil : archive.firstTrialStart
        }
        offlineCacheAvailable = vault?.write(license, trialHistory: lastVerifiedTrial) ?? true
        refreshClock(savingArchive: trialChanged)
        message = revoked ? .revoked : .updated
        return true
    }

    public func restore() async {
        await restore {
            try await AppStore.sync()
            await refreshEntitlements()
        }
    }

    private var restoreResult: Message {
        switch tier {
        case .lifetime: .lifetimeRestored
        // A valid trial keeps working even if the permanent upgrade couldn't be verified.
        case _ where lifetimeVerificationFailed: .unverified
        case .trial: .trialRestored
        case .free: trialEligibility == .unverified ? .trialHistoryUnverified : .nothingToRestore
        }
    }

    func restore(syncAndRefresh: () async throws -> Void) async {
        guard !busy else { return }
        operation = .restore
        message = nil
        defer { operation = nil }
        do {
            try await syncAndRefresh()
            message = restoreResult
        } catch { message = .restoreFailed }
    }
}
