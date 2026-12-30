//
//  SubscriptionVCTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import XCTest
@testable import Prey

@MainActor
final class SubscriptionVCTests: XCTestCase {
    func testScreen_startsWithTheLoader() {
        let screen = SubscriptionVC()
        screen.loadViewIfNeeded()

        XCTAssertNil(screen.rootView.state.content)
    }

    func testOffer_showsPriceTermsAndRestore() throws {
        let content = try XCTUnwrap(SubscriptionState.offer(price: "$39.99 per year").content)

        XCTAssertEqual(content.price, "$39.99 per year")
        XCTAssertEqual(content.mainAction, .subscribe)
        XCTAssertTrue(content.links.contains(.restore))
        XCTAssertTrue(content.showsBenefits)
        XCTAssertTrue(try XCTUnwrap(content.disclosure).contains("Apple ID"), "Payment terms must be on the purchase screen")
    }

    func testWhoCannotBuy_neverSeesTheOffer() throws {
        let states: [SubscriptionState] = [.unavailable, .pending, .activating, .active, .paidElsewhere, .linkedToAnotherAccount, .chargedWithoutActivation]
        for state in states {
            let content = try XCTUnwrap(state.content)
            XCTAssertNotEqual(content.mainAction, .subscribe, "\(state)")
            XCTAssertNil(content.price, "\(state)")
            XCTAssertNil(content.disclosure, "\(state)")
            XCTAssertFalse(try XCTUnwrap(content.message).isEmpty, "\(state)")
        }
    }

    func testChargedWithoutActivation_offersRefundAndSupport() throws {
        let content = try XCTUnwrap(SubscriptionState.chargedWithoutActivation.content)

        XCTAssertEqual(content.mainAction, .refund)
        // The plan elsewhere may have ended since, so restoring stays.
        XCTAssertEqual(content.links, [.manage, .support, .restore])
    }

    func testActivating_offersSupport() throws {
        XCTAssertTrue(try XCTUnwrap(SubscriptionState.activating.content).links.contains(.support))
    }
}
