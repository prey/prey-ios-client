//
//  SubscriptionVCTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import UIKit
import XCTest
@testable import Prey

@MainActor
final class SubscriptionVCTests: XCTestCase {
    func testLegalLinks_onWideScreen_stayTogether() throws {
        let screen = SubscriptionVC()
        screen.view.frame = CGRect(x: 0, y: 0, width: 1180, height: 820)
        screen.render(.unavailable)
        screen.view.layoutIfNeeded()

        let terms = try XCTUnwrap(button("Terms of Service".localized, in: screen.view))
        let privacy = try XCTUnwrap(button("Privacy Policy".localized, in: screen.view))
        let termsTitle = try XCTUnwrap(terms.titleLabel)
        let gap = privacy.convert(privacy.bounds, to: screen.view).minX
            - termsTitle.convert(termsTitle.bounds, to: screen.view).maxX
        XCTAssertEqual(gap, 24, accuracy: 2)
    }

    func testLegalLinks_withAccessibilityText_stack() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17") }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 375, height: 667))
        let screen = SubscriptionVC()
        window.rootViewController = screen
        window.isHidden = false
        window.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
        window.updateTraitsIfNeeded()
        screen.render(.unavailable)
        screen.view.setNeedsLayout()
        window.layoutIfNeeded()

        let terms = try XCTUnwrap(button("Terms of Service".localized, in: screen.view))
        let privacy = try XCTUnwrap(button("Privacy Policy".localized, in: screen.view))
        XCTAssertGreaterThan(privacy.convert(privacy.bounds, to: window).midY, terms.convert(terms.bounds, to: window).maxY)
    }

    func testRender_offer_showsPriceTermsAndRestore() {
        let texts = self.texts(in: .offer(price: "$39.99 per year"))

        XCTAssertTrue(texts.contains("$39.99 per year"))
        XCTAssertTrue(texts.contains("Subscribe".localized))
        XCTAssertTrue(texts.contains("Restore Purchases".localized))
        XCTAssertTrue(texts.contains { $0.contains("Apple ID") }, "Payment terms must be on the purchase screen")
    }

    func testRender_loading_showsOnlyTheLoader() {
        XCTAssertEqual(texts(in: .loading), ["Loading subscription...".localized])
    }

    func testRender_whoCannotBuy_neverSeesTheOffer() {
        let states: [SubscriptionVC.State] = [.pending, .activating, .active, .paidElsewhere, .linkedToAnotherAccount, .chargedWithoutActivation]
        for state in states {
            let texts = self.texts(in: state)
            XCTAssertFalse(texts.contains("Subscribe".localized), "\(state)")
            XCTAssertFalse(texts.contains("Locate your devices with enhanced accuracy".localized), "\(state)")
            XCTAssertTrue(texts.contains("Privacy Policy".localized), "\(state)")
        }
    }

    func testRender_chargedWithoutActivation_offersRefundAndSupport() {
        let texts = self.texts(in: .chargedWithoutActivation)

        XCTAssertTrue(texts.contains("Request a refund".localized))
        XCTAssertTrue(texts.contains("Manage subscription".localized))
        XCTAssertTrue(texts.contains("Contact Support".localized))
        XCTAssertTrue(texts.contains("Restore Purchases".localized), "The plan elsewhere may have ended since")
    }

    func testRender_activating_offersSupport() {
        XCTAssertTrue(texts(in: .activating).contains("Contact Support".localized))
    }

    func testRender_offer_doesNotCompareWithTheFreePlan() {
        XCTAssertTrue(texts(in: .offer(price: "$39.99 per year")).contains("Protect up to 5 devices".localized))
    }

    // MARK: Helpers

    private func texts(in state: SubscriptionVC.State) -> [String] {
        let screen = SubscriptionVC()
        screen.loadViewIfNeeded()
        screen.render(state)
        var texts: [String] = []
        var pending: [UIView] = [screen.view]
        while let view = pending.popLast() {
            if let button = view as? UIButton {
                texts.append(button.configuration?.title ?? button.title(for: .normal) ?? "")
            } else {
                if let label = view as? UILabel { texts.append(label.text ?? "") }
                pending += view.subviews
            }
        }
        return texts
    }

    private func button(_ title: String, in view: UIView) -> UIButton? {
        if let button = view as? UIButton, button.title(for: .normal) == title { return button }
        return view.subviews.lazy.compactMap { self.button(title, in: $0) }.first
    }
}
