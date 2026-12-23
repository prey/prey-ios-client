//
//  StoreManagerTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import StoreKit
import StoreKitTest
import XCTest
@testable import Prey

@MainActor
final class StoreManagerTests: XCTestCase {
    private var session: SKTestSession!
    private var savedApiKey: String?
    private var savedIsPro = false

    override func setUp() async throws {
        session = try SKTestSession(configurationFileNamed: "Prey")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true

        // No API key means the backend can't confirm, so nothing hits the network.
        savedApiKey = PreyConfig.sharedInstance.userApiKey
        PreyConfig.sharedInstance.userApiKey = nil
        savedIsPro = PreyConfig.sharedInstance.isPro
    }

    override func tearDown() async throws {
        PreyConfig.sharedInstance.userApiKey = savedApiKey
        PreyConfig.sharedInstance.isPro = savedIsPro
        PreyConfig.sharedInstance.saveValues()
        session.clearTransactions()
    }

    func testLoadStarter_returnsYearlySubscription() async throws {
        let product = try await StoreManager.shared.loadStarter()

        XCTAssertEqual(product?.id, StoreManager.starterYearlyID)
        XCTAssertEqual(product?.subscription?.subscriptionPeriod.unit, .year)
    }

    func testPurchase_withoutBackendConfirmation_keepsTransactionUnfinished() async throws {
        let loaded = try await StoreManager.shared.loadStarter()
        let product = try XCTUnwrap(loaded)

        let outcome = try await StoreManager.shared.purchase(product)

        XCTAssertEqual(outcome, .awaitingActivation)
        var unfinished = 0
        for await _ in Transaction.unfinished {
            unfinished += 1
        }
        XCTAssertEqual(unfinished, 1, "An unconfirmed purchase must stay unfinished so it's retried on the next launch")
    }

    func testPurchase_ownedByAnotherAccount_reportsItAndStaysUnfinished() async throws {
        let manager = makeManager(status: 409, body: #"{"status":"conflict"}"#)

        let outcome = try await buyStarter(with: manager)

        XCTAssertEqual(outcome, .linkedToAnotherAccount)
        XCTAssertEqual(manager.rejection, .linkedToAnotherAccount)
        let unfinished = await unfinishedCount()
        XCTAssertEqual(unfinished, 1)
    }

    func testPurchase_accountAlreadyPaid_reportsItAndStaysUnfinished() async throws {
        let manager = makeManager(status: 409, body: #"{"status":"already_paid"}"#)

        let outcome = try await buyStarter(with: manager)

        XCTAssertEqual(outcome, .accountAlreadyPaid)
        XCTAssertEqual(manager.rejection, .accountAlreadyPaid)
        let unfinished = await unfinishedCount()
        XCTAssertEqual(unfinished, 1)
    }

    func testPurchase_serverError_awaitsActivation() async throws {
        let manager = makeManager(status: 500, body: "")

        let outcome = try await buyStarter(with: manager)

        XCTAssertEqual(outcome, .awaitingActivation)
        XCTAssertNil(manager.rejection)
    }

    func testResend_acceptedAfterRejection_activatesAndClearsRejection() async throws {
        var status = 409
        let manager = StoreManager { _ in (status, Data(#"{"status":"conflict"}"#.utf8)) }
        _ = try await buyStarter(with: manager)
        XCTAssertEqual(manager.rejection, .linkedToAnotherAccount)

        status = 201
        let outcome = await manager.resendEntitlements()

        XCTAssertEqual(outcome, .activated)
        XCTAssertNil(manager.rejection)
        let unfinished = await unfinishedCount()
        XCTAssertEqual(unfinished, 0)
    }

    func testResend_withoutSubscription_returnsNil() async {
        let outcome = await makeManager(status: 201, body: "").resendEntitlements()

        XCTAssertNil(outcome)
    }

    // MARK: Helpers

    private func makeManager(status: Int, body: String) -> StoreManager {
        StoreManager { _ in (status, Data(body.utf8)) }
    }

    private func buyStarter(with manager: StoreManager) async throws -> StoreManager.PurchaseOutcome {
        let loaded = try await manager.loadStarter()
        return try await manager.purchase(XCTUnwrap(loaded))
    }

    private func unfinishedCount() async -> Int {
        var count = 0
        for await _ in Transaction.unfinished {
            count += 1
        }
        return count
    }
}
