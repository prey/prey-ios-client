//
//  SettingsVCTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import XCTest
@testable import Prey

@MainActor
final class SettingsVCTests: XCTestCase {
    func testDetach_asksBeforeDeleting() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let settings = SettingsVC()
        let navigation = UINavigationController(rootViewController: UIViewController())
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        navigation.pushViewController(settings, animated: false)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))

        settings.rootView.detach()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))

        XCTAssertTrue(navigation.presentedViewController is UIAlertController)
    }

    func testDelete_success_waitsForTheAnswer_thenLeaves() {
        var answer: ((Bool) -> Void)?
        let left = expectation(description: "left")
        let settings = SettingsVC(requestDelete: { answer = $0 }, leave: { left.fulfill() })
        settings.loadViewIfNeeded()

        settings.deleteDevice()
        XCTAssertNotNil(settings.rootView.busyMessage)
        XCTAssertTrue(settings.navigationItem.hidesBackButton)

        answer?(true)
        wait(for: [left], timeout: 5)
    }

    func testDelete_failure_staysInSettings() {
        let settings = SettingsVC(requestDelete: { $0(false) }, leave: { XCTFail("Left without deleting") })
        settings.loadViewIfNeeded()

        settings.deleteDevice()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))

        XCTAssertNil(settings.rootView.busyMessage)
        XCTAssertFalse(settings.navigationItem.hidesBackButton)
    }
}
