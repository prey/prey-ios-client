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
        /// Paid, but the backend didn't confirm yet; retried on the next launch.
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

    /// Why the backend refused the current purchase; Apple still reports it as active.
    private(set) var rejection: PurchaseOutcome?

    private var isPurchasePending = false
    /// StoreKit can keep listing a transaction as unfinished for a moment after `finish()`.
    private var acceptedTransactionID: UInt64?

    private let upload: Upload

    init(upload: @escaping Upload = StoreManager.uploadToBackend) {
        self.upload = upload
    }

    /// Call at launch: renewals, refunds and Ask to Buy approvals are only delivered to a running listener.
    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task {
            for await result in Transaction.updates {
                await self.deliver(result)
            }
        }
        Task {
            for await result in Transaction.unfinished {
                await self.deliver(result)
            }
        }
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
        return await resendEntitlements()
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
        if let rejection = rejection { return rejection }
        for await result in Transaction.unfinished {
            if case let .verified(unfinished) = result, unfinished.id == transaction.id, unfinished.id != acceptedTransactionID {
                return .awaitingActivation
            }
        }
        if PreyConfig.sharedInstance.isPro { return .activated }
        // Accepted before, yet this account is free: the device may have been added to another account since.
        return await resendEntitlements()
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
    /// on the next launch instead of leaving a paid user on the free plan.
    /// Returns nil for transactions Apple didn't verify.
    @discardableResult
    private func deliver(_ result: VerificationResult<Transaction>) async -> PurchaseOutcome? {
        guard case let .verified(transaction) = result else {
            PreyLogger("StoreKit: ignoring unverified transaction")
            return nil
        }
        isPurchasePending = false
        let response = await upload(result.jwsRepresentation)
        let outcome = Self.outcome(status: response.status, body: response.body)
        guard outcome == .activated else {
            // An outage says nothing about an earlier refusal, so only a new refusal replaces it.
            if outcome != .awaitingActivation { rejection = outcome }
            PreyLogger("StoreKit: backend didn't accept transaction \(transaction.id); will retry")
            return outcome
        }
        rejection = nil
        acceptedTransactionID = transaction.id
        await transaction.finish()

        if transaction.revocationDate == nil, (transaction.expirationDate ?? .distantFuture) > Date() {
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
                endPoint: appleSubscriptionEndpoint
            ) { data, response, error in
                let status = error == nil ? (response as? HTTPURLResponse)?.statusCode ?? 0 : 0
                continuation.resume(returning: (status, data))
            }
        }
    }
}
