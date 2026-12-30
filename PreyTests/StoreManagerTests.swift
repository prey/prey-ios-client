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

    func testStatus_withoutSubscription_isNil() async {
        let status = await makeManager(status: 201, body: "").status()

        XCTAssertNil(status)
    }

    func testStatus_acceptedByBackend_isActivated() async throws {
        let manager = makeManager(status: 201, body: "")
        _ = try await buyStarter(with: manager)

        let status = await manager.status()

        XCTAssertEqual(status, .activated)
    }

    func testStatus_notConfirmedYet_awaitsActivationAfterRelaunch() async throws {
        _ = try await buyStarter(with: makeManager(status: 500, body: ""))

        let status = await makeManager(status: 500, body: "").status()

        XCTAssertEqual(status, .awaitingActivation)
    }

    func testStatus_deviceAddedToAnotherAccount_asksBackendAgain() async throws {
        var response = 201
        let manager = StoreManager { _ in (response, Data(#"{"status":"conflict"}"#.utf8)) }
        _ = try await buyStarter(with: manager)
        PreyConfig.sharedInstance.isPro = false

        response = 409
        let status = await manager.status()

        XCTAssertEqual(status, .linkedToAnotherAccount)
    }

    func testStatus_askToBuy_isPendingUntilApproved() async throws {
        session.askToBuyEnabled = true
        let manager = makeManager(status: 201, body: "")

        let outcome = try await buyStarter(with: manager)
        let status = await manager.status()

        XCTAssertEqual(outcome, .pending)
        XCTAssertEqual(status, .pending)
    }

    func testStatus_notConfirmedBefore_sendsThePurchaseAgain() async throws {
        _ = try await buyStarter(with: makeManager(status: 500, body: ""))

        let status = await makeManager(status: 201, body: "").status()

        XCTAssertEqual(status, .activated)
        let unfinished = await unfinishedCount()
        XCTAssertEqual(unfinished, 0)
    }

    func testStatus_refusedOnPreviousAccount_forgetsTheRefusal() async throws {
        PreyConfig.sharedInstance.userApiKey = "first"
        var response = 409
        let manager = StoreManager { _ in (response, Data(#"{"status":"already_paid"}"#.utf8)) }
        _ = try await buyStarter(with: manager)

        PreyConfig.sharedInstance.userApiKey = "second"
        response = 500
        let status = await manager.status()

        XCTAssertEqual(status, .awaitingActivation)
        XCTAssertNil(manager.rejection)
    }

    func testStatus_refusedAndServerDown_keepsTheRefusal() async throws {
        var response = 409
        let manager = StoreManager { _ in (response, Data(#"{"status":"conflict"}"#.utf8)) }
        _ = try await buyStarter(with: manager)

        response = 500
        let status = await manager.status()

        XCTAssertEqual(status, .linkedToAnotherAccount)
    }

    func testStatus_paidAccountWithoutThisPurchase_asksTheBackend() async throws {
        PreyConfig.sharedInstance.userApiKey = "first"
        var response = 201
        let manager = StoreManager { _ in (response, Data(#"{"status":"conflict"}"#.utf8)) }
        _ = try await buyStarter(with: manager)

        PreyConfig.sharedInstance.userApiKey = "second"
        PreyConfig.sharedInstance.isPro = true
        response = 409
        let status = await manager.status()

        XCTAssertEqual(status, .linkedToAnotherAccount)
    }

    func testStatus_paidAccountAndServerDown_isActivated() async throws {
        PreyConfig.sharedInstance.userApiKey = "first"
        var response = 201
        let manager = StoreManager { _ in (response, nil) }
        _ = try await buyStarter(with: manager)

        PreyConfig.sharedInstance.userApiKey = "second"
        PreyConfig.sharedInstance.isPro = true
        response = 500
        let status = await manager.status()

        XCTAssertEqual(status, .activated)
    }

    func testRetryUnfinished_serverRecovers_activates() async throws {
        PreyConfig.sharedInstance.isPro = false
        var response = 500
        let manager = StoreManager { _ in (response, nil) }
        _ = try await buyStarter(with: manager)

        response = 201
        let changed = expectation(forNotification: StoreManager.didChange, object: nil)
        await manager.retryUnfinished()

        await fulfillment(of: [changed], timeout: 1)
        XCTAssertTrue(PreyConfig.sharedInstance.isPro)
        let unfinished = await unfinishedCount()
        XCTAssertEqual(unfinished, 0)
    }

    func testRetryUnfinished_alreadyRefused_doesNotInsist() async throws {
        var uploads = 0
        let manager = StoreManager { _ in
            uploads += 1
            return (409, Data(#"{"status":"conflict"}"#.utf8))
        }
        _ = try await buyStarter(with: manager)

        await manager.retryUnfinished()

        XCTAssertEqual(uploads, 1)
    }

    func testUpload_accountChangesMeanwhile_leavesTheNewAccountAlone() async throws {
        PreyConfig.sharedInstance.userApiKey = "first"
        PreyConfig.sharedInstance.isPro = false
        let manager = StoreManager { _ in
            PreyConfig.sharedInstance.userApiKey = "second"
            return (201, nil)
        }

        _ = try await buyStarter(with: manager)

        XCTAssertFalse(PreyConfig.sharedInstance.isPro)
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
