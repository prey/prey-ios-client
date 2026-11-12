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

    override func setUp() async throws {
        session = try SKTestSession(configurationFileNamed: "Prey")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true

        // No API key means the backend can't confirm, so nothing hits the network.
        savedApiKey = PreyConfig.sharedInstance.userApiKey
        PreyConfig.sharedInstance.userApiKey = nil
    }

    override func tearDown() async throws {
        PreyConfig.sharedInstance.userApiKey = savedApiKey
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
}
