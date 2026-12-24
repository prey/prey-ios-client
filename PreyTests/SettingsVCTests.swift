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
    func testDelete_asksForThePassword_thenLeavesWithoutTheCard() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let left = expectation(description: "left")
        let settings = SettingsVC(model: makeModel(), leave: { left.fulfill() })
        let navigation = UINavigationController(rootViewController: UIViewController())
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        navigation.pushViewController(settings, animated: false)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))

        settings.model.isConfirmingDelete = true
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
        XCTAssertNotNil(navigation.presentedViewController)
        XCTAssertEqual(calls, [])

        settings.model.deleteDevice(password: "secret1")
        wait(for: [left], timeout: 5)
        XCTAssertNil(navigation.presentedViewController)
        XCTAssertEqual(calls, ["password secret1", "delete"])
    }

    func testContactSupport_paidAccount_explainsHowToDoItInThePanel() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let screen = UIViewController()
        window.rootViewController = screen
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        screen.contactSupport(isPaid: true, openPage: { _ in XCTFail("The help center has no way to contact Support") })

        let alert = try XCTUnwrap(screen.presentedViewController as? UIAlertController)
        XCTAssertTrue(try XCTUnwrap(alert.message).contains("panel.preyproject.com"))
    }

    func testContactSupport_freeAccount_opensTheHelpCenter() {
        let screen = UIViewController()
        var opened: [String] = []

        screen.contactSupport(isPaid: false, openPage: { opened.append($0.absoluteString) })

        XCTAssertEqual(opened, [URLHelpPrey])
        XCTAssertNil(screen.presentedViewController)
    }

    func testDelete_wrongPassword_deletesNothing() {
        let model = makeModel(isPasswordRight: false)
        model.isConfirmingDelete = true

        model.deleteDevice(password: "secret1")

        XCTAssertEqual(calls, ["password secret1"])
        XCTAssertTrue(model.isConfirmingDelete)
        XCTAssertNil(model.busyMessage)
    }

    func testDelete_shortPassword_explainsItWithoutARequest() {
        let model = makeModel()
        model.isConfirmingDelete = true

        model.deleteDevice(password: "short")
        XCTAssertEqual(model.passwordError, "Password must be at least 6 characters".localized)
        XCTAssertEqual(calls, [])

        model.isConfirmingDelete = false
        XCTAssertNil(model.passwordError)
    }

    func testDelete_failure_keepsTheDevice() {
        let model = makeModel(isDeleted: false)
        model.leave = { XCTFail("Left without deleting") }

        model.deleteDevice(password: "secret1")

        XCTAssertEqual(calls, ["password secret1", "delete"])
        XCTAssertNil(model.busyMessage)
    }

    func testDelete_whileWaiting_ignoresAnotherTap() {
        let model = makeModel()
        model.services.confirmPassword = { _, _ in self.calls.append("password") }

        model.deleteDevice(password: "secret1")
        model.deleteDevice(password: "secret1")

        XCTAssertEqual(calls, ["password"])
        XCTAssertNotNil(model.busyMessage)
    }

    private var calls: [String] = []

    private func makeModel(isPasswordRight: Bool = true, isDeleted: Bool = true) -> SettingsModel {
        SettingsModel(services: .init(
            confirmPassword: { self.calls.append("password \($0)"); $1(isPasswordRight) },
            requestDelete: { self.calls.append("delete"); $0(isDeleted) }
        ))
    }
}
