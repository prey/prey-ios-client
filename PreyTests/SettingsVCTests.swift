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

    func testLegalPages_openInTheAppLanguage() {
        XCTAssertEqual(LegalPage.allCases.map { $0.address(language: "es") }, [
            "https://preyproject.com/es/terminos", "https://preyproject.com/es/privacidad", "https://preyproject.com/es/cookies"
        ])
        XCTAssertEqual(LegalPage.allCases.map { $0.address(language: "en") }, [
            URLTermsPrey, URLPrivacyPrey, "https://www.preyproject.com/privacy#cookies"
        ])
    }

    func testRows_stackWhenTwoTextsDoNotFit() {
        XCTAssertTrue(ScreenWidth.stacksText(.large, screen: 320))
        XCTAssertFalse(ScreenWidth.stacksText(.large, screen: 375))
        XCTAssertTrue(ScreenWidth.stacksText(.extraExtraExtraLarge, screen: 440))
        XCTAssertFalse(ScreenWidth.stacksText(.extraExtraExtraLarge, screen: 744))
        XCTAssertTrue(ScreenWidth.stacksText(.accessibilityMedium, screen: 1032))
    }

    func testTheme_changesTheWholeAppAtOnce() throws {
        let config = PreyConfig.sharedInstance
        let old = config.theme
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let settings = SettingsVC(model: makeModel(), leave: {})
        window.rootViewController = settings
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            config.theme = old
            config.saveValues()
        }

        settings.rootView.changeTheme(.dark)
        XCTAssertEqual(window.overrideUserInterfaceStyle, .dark)
        XCTAssertEqual(PreyTheme(savedIn: .standard), .dark)

        settings.rootView.changeTheme(.system)
        XCTAssertEqual(window.overrideUserInterfaceStyle, .unspecified)
        XCTAssertEqual(PreyTheme(savedIn: .standard), .system)
    }

    func testTheme_changesFromTheLoginScreen() throws {
        let config = PreyConfig.sharedInstance
        let old = config.theme
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let home = HomeVC()
        window.rootViewController = home
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            config.theme = old
            config.saveValues()
        }

        home.rootView.changeTheme(.light)
        XCTAssertEqual(window.overrideUserInterfaceStyle, .light)
        XCTAssertEqual(PreyTheme(savedIn: .standard), .light)
    }

    func testTheme_followsTheSystemUntilSomebodyChooses() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "SettingsVCTests"))
        defaults.removePersistentDomain(forName: "SettingsVCTests")
        defer { defaults.removePersistentDomain(forName: "SettingsVCTests") }
        XCTAssertEqual(PreyTheme(savedIn: defaults), .system)

        for theme in PreyTheme.allCases {
            theme.save(in: defaults)
            XCTAssertEqual(PreyTheme(savedIn: defaults), theme)
        }
    }

    /// The names are the ones versions up to 2.2.12 wrote.
    func testTheme_keepsTheChoiceFromOlderVersions() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "SettingsVCTests"))
        defer { defaults.removePersistentDomain(forName: "SettingsVCTests") }
        for (isSystem, isDark, theme) in [(true, false, PreyTheme.system), (false, true, .dark), (false, false, .light)] {
            defaults.set(isSystem, forKey: "IsSystemDarkMode")
            defaults.set(isDark, forKey: "IsDarkMode")
            XCTAssertEqual(PreyTheme(savedIn: defaults), theme)
        }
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
