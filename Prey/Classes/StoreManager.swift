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
    }

    enum StoreError: LocalizedError {
        case unverified

        var errorDescription: String? {
            "We couldn't verify this purchase with the App Store.".localized
        }
    }

    private var updatesTask: Task<Void, Never>?

    private init() {}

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
            return await deliver(result) ? .activated : .awaitingActivation
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    /// Re-sends the current Apple subscription to the backend, e.g. after linking a new account.
    func restore() async throws -> Bool {
        try await AppStore.sync()
        var activated = false
        for await result in Transaction.currentEntitlements {
            if await deliver(result) { activated = true }
        }
        return activated
    }

    func hasActiveAppleSubscription() async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case let .verified(transaction) = result, transaction.productID == Self.starterYearlyID {
                return true
            }
        }
        return false
    }

    // MARK: Backend

    /// Finishes the transaction only after the backend accepts it, so a failed upload is retried
    /// on the next launch instead of leaving a paid user on the free plan.
    @discardableResult
    private func deliver(_ result: VerificationResult<Transaction>) async -> Bool {
        guard case let .verified(transaction) = result else {
            PreyLogger("StoreKit: ignoring unverified transaction")
            return false
        }
        guard await send(result.jwsRepresentation) else {
            PreyLogger("StoreKit: backend didn't accept transaction \(transaction.id); will retry")
            return false
        }
        await transaction.finish()

        if transaction.revocationDate == nil, (transaction.expirationDate ?? .distantFuture) > Date() {
            PreyConfig.sharedInstance.isPro = true
            PreyConfig.sharedInstance.saveValues()
        }
        return true
    }

    private func send(_ signedTransaction: String) async -> Bool {
        guard let apiKey = PreyConfig.sharedInstance.userApiKey else { return false }
        return await withCheckedContinuation { continuation in
            PreyHTTPClient.sharedInstance.sendDataToPrey(
                apiKey,
                password: "x",
                params: ["signed_transaction": signedTransaction],
                messageId: nil,
                httpMethod: Method.POST.rawValue,
                endPoint: appleSubscriptionEndpoint
            ) { _, response, error in
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                continuation.resume(returning: error == nil && (200 ... 299).contains(status))
            }
        }
    }
}
