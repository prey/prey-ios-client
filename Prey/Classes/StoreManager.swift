//
//  StoreManager.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import StoreKit

/// Sells Prey Starter through In-App Purchase and hands every transaction to the Prey backend,
/// which verifies it with Apple and upgrades the account.
@MainActor
final class StoreManager {
    static let shared = StoreManager()

    static let starterYearlyID = "1year_starter_plan"

    enum PurchaseOutcome {
        /// Paid and confirmed by the backend.
        case activated
        /// Paid, but the backend didn't confirm yet; retried on every sync.
        case awaitingActivation
        /// Waiting on Ask to Buy or a payment issue; arrives later through `Transaction.updates`.
        case pending
        case cancelled
        /// Paid, but the Apple subscription is tied to a different Prey account.
        case linkedToAnotherAccount
        /// Paid, but the Prey account already has a plan bought outside the App Store.
        case accountAlreadyPaid
    }

    enum StoreError: LocalizedError {
        case unverified

        var errorDescription: String? {
            "We couldn't verify this purchase with the App Store.".localized
        }
    }

    private var updatesTask: Task<Void, Never>?

    typealias Upload = (_ signedTransaction: String) async -> (status: Int, body: Data?)

    /// Posted when a purchase is activated or refused in the background.
    static let didChange = Notification.Name("StoreManagerDidChange")

    /// Why the backend refused the current purchase; Apple still reports it as active.
    /// Only counts for the account that was refused: the device may have been added to another one since.
    var rejection: PurchaseOutcome? {
        guard let refused = refused, refused.account == account else { return nil }
        return refused.outcome
    }

    private var refused: (outcome: PurchaseOutcome, account: String?)?
    private var accepted: (transactionID: UInt64, account: String?)?
    private var isPurchasePending = false
    private var isRetrying = false
    private var account: String? { PreyConfig.sharedInstance.userApiKey }

    private let upload: Upload

    init(upload: @escaping Upload = StoreManager.uploadToBackend) {
        self.upload = upload
    }

    /// Call at launch: renewals, refunds and Ask to Buy approvals are only delivered to a running listener.
    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task {
            for await result in Transaction.updates {
                await self.notify(self.deliver(result))
            }
        }
        Task { await retryUnfinished() }
    }

    /// Apple charged for these, but the backend didn't confirm them yet.
    /// Refused ones wait until the person opens the Subscription screen or restores.
    func retryUnfinished() async {
        guard !isRetrying, rejection == nil else { return }
        isRetrying = true
        defer { isRetrying = false }
        for await result in Transaction.unfinished {
            await notify(deliver(result))
        }
    }

    private func notify(_ outcome: PurchaseOutcome?) {
        guard let outcome = outcome, outcome != .awaitingActivation else { return }
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    func loadStarter() async throws -> Product? {
        try await Product.products(for: [Self.starterYearlyID]).first
    }

    func purchase(_ product: Product) async throws -> PurchaseOutcome {
        switch try await product.purchase() {
        case let .success(result):
            guard case .verified = result else { throw StoreError.unverified }
            return await deliver(result) ?? .awaitingActivation
        case .pending:
            isPurchasePending = true
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    /// Re-sends the current Apple subscription to the backend, e.g. after linking a new account.
    /// Returns nil when this Apple ID has no subscription.
    func restore() async throws -> PurchaseOutcome? {
        try await AppStore.sync()
        guard let transaction = await starterTransaction() else { return nil }
        return await confirm(transaction)
    }

    func resendEntitlements() async -> PurchaseOutcome? {
        var outcome: PurchaseOutcome?
        for await result in Transaction.currentEntitlements {
            guard let delivered = await deliver(result) else { continue }
            if outcome != .activated { outcome = delivered }
        }
        return outcome
    }

    /// What this device can tell about Starter; nil when this Apple ID has no subscription.
    func status() async -> PurchaseOutcome? {
        guard let transaction = await starterTransaction() else { return isPurchasePending ? .pending : nil }
        if PreyConfig.sharedInstance.isPro, let accepted = accepted, accepted.account == account { return .activated }
        return await confirm(transaction)
    }

    /// Only the backend knows whether this account owns the purchase; without an answer, fall back to what we knew.
    private func confirm(_ transaction: Transaction) async -> PurchaseOutcome? {
        let isPaid = await !isUnfinished(transaction) && PreyConfig.sharedInstance.isPro
        let outcome = await resendEntitlements()
        guard outcome == .awaitingActivation else { return outcome }
        return rejection ?? (isPaid ? .activated : .awaitingActivation)
    }

    /// StoreKit can keep listing a transaction as unfinished for a moment after `finish()`.
    private func isUnfinished(_ transaction: Transaction) async -> Bool {
        guard transaction.id != accepted?.transactionID else { return false }
        for await result in Transaction.unfinished {
            if case let .verified(unfinished) = result, unfinished.id == transaction.id { return true }
        }
        return false
    }

    func starterTransaction() async -> Transaction? {
        for await result in Transaction.currentEntitlements {
            if case let .verified(transaction) = result, transaction.productID == Self.starterYearlyID {
                return transaction
            }
        }
        return nil
    }

    // MARK: Backend

    /// Finishes the transaction only after the backend accepts it, so a failed upload is retried
    /// instead of leaving a paid user on the free plan.
    /// Returns nil for transactions Apple didn't verify, and for products sold by old versions of the app.
    @discardableResult
    private func deliver(_ result: VerificationResult<Transaction>) async -> PurchaseOutcome? {
        guard case let .verified(transaction) = result else {
            PreyLogger("StoreKit: ignoring unverified transaction")
            return nil
        }
        guard transaction.productID == Self.starterYearlyID else { return nil }
        isPurchasePending = false
        let account = self.account
        let response = await upload(result.jwsRepresentation)
        let outcome = Self.outcome(status: response.status, body: response.body)
        guard outcome == .activated else {
            // An outage says nothing about an earlier refusal, so only a new refusal replaces it.
            if outcome != .awaitingActivation { refused = (outcome, account) }
            PreyLogger("StoreKit: backend didn't accept transaction \(transaction.id); will retry")
            return outcome
        }
        refused = nil
        accepted = (transaction.id, account)
        await transaction.finish()

        // The device may have changed accounts during the upload.
        if account == self.account, transaction.revocationDate == nil, (transaction.expirationDate ?? .distantFuture) > Date() {
            PreyConfig.sharedInstance.isPro = true
            PreyConfig.sharedInstance.saveValues()
        }
        return .activated
    }

    private static func outcome(status: Int, body: Data?) -> PurchaseOutcome {
        if (200 ... 299).contains(status) { return .activated }
        guard status == 409, let body = body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else { return .awaitingActivation }
        switch json["status"] as? String {
        case "conflict": return .linkedToAnotherAccount
        case "already_paid": return .accountAlreadyPaid
        default: return .awaitingActivation
        }
    }

    /// Status 0 means the request never got an answer.
    private static func uploadToBackend(_ signedTransaction: String) async -> (status: Int, body: Data?) {
        guard let apiKey = PreyConfig.sharedInstance.userApiKey else { return (0, nil) }
        return await withCheckedContinuation { continuation in
            PreyHTTPClient.sharedInstance.sendDataToPrey(
                apiKey,
                password: "x",
                params: ["signed_transaction": signedTransaction],
                messageId: nil,
                httpMethod: Method.POST.rawValue,
                endPoint: appleSubscriptionEndpoint,
                maxRetries: 0
            ) { data, response, error in
                let status = error == nil ? (response as? HTTPURLResponse)?.statusCode ?? 0 : 0
                continuation.resume(returning: (status, data))
            }
        }
    }
}
