//
//  HomeModelTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import XCTest
@testable import Prey

final class HomeModelTests: XCTestCase {
    private var alerts: [String] = []
    private var calls: [String] = []
    private var original: (name: String?, isMsp: Bool, isRegistered: Bool)!

    override func setUp() {
        super.setUp()
        let config = PreyConfig.sharedInstance
        original = (config.nameDevice, config.isMsp, config.isRegistered)
        config.nameDevice = "Test phone"
        config.isMsp = false
        config.isRegistered = false
    }

    override func tearDown() {
        let config = PreyConfig.sharedInstance
        config.nameDevice = original.name
        config.isMsp = original.isMsp
        config.isRegistered = original.isRegistered
        config.saveValues()
        super.tearDown()
    }

    // MARK: Onboarding

    func testLaunch_startsWithTheIntroOrHome() {
        XCTAssertEqual(makeModel().screen, .start)
        PreyConfig.sharedInstance.isRegistered = true
        XCTAssertEqual(makeModel().screen, .home)
    }

    func testLocation_granted_continuesToSignIn() {
        let model = makeModel()
        model.showPermissions()

        model.locationAnswered(granted: true)

        XCTAssertEqual(model.screen, .signIn)
        XCTAssertFalse(model.isLocationDenied)
    }

    func testLocation_denied_explainsIt_andContinuesOnceTurnedOn() {
        let model = makeModel()
        model.showPermissions()

        model.locationAnswered(granted: false)
        XCTAssertEqual(model.screen, .permissions)
        XCTAssertTrue(model.isLocationDenied)

        model.locationAnswered(granted: true)
        XCTAssertEqual(model.screen, .signIn)
    }

    func testLocation_changedOnHome_updatesTheStatusOnly() {
        PreyConfig.sharedInstance.isRegistered = true
        var isAuthorized = true
        let model = makeModel { $0.locationAccess = { isAuthorized ? .always : .whileUsing } }
        XCTAssertTrue(model.isProtected)

        isAuthorized = false
        model.locationAnswered(granted: false)

        XCTAssertFalse(model.isProtected)
        XCTAssertEqual(model.screen, .home)
    }

    // MARK: Add device

    func testAddDevice_success_showsActivation_thenHome() {
        let model = makeModel(activationDelay: 0.05)

        model.addDevice(email: " person@example.com ", password: "secret1")

        XCTAssertEqual(calls, ["logIn person@example.com", "addDevice", "info"])
        XCTAssertEqual(model.screen, .activation)
        XCTAssertNil(model.busyMessage)
        let home = expectation(description: "home")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { home.fulfill() }
        wait(for: [home], timeout: 5)
        XCTAssertEqual(model.screen, .home)
    }

    func testAddDevice_invalidInput_explainsItWithoutARequest() {
        let model = makeModel()

        model.addDevice(email: " ", password: "")
        XCTAssertEqual(model.errors, [.email: "Complete this field to continue".localized, .password: "Complete this field to continue".localized])

        model.addDevice(email: "person", password: "short")
        XCTAssertEqual(model.errors, [.email: "Enter a valid email address".localized, .password: "Password must be at least 6 characters".localized])

        XCTAssertEqual(alerts, [])
        XCTAssertEqual(calls, [])

        model.addDevice(email: "person@example.com", password: "secret1")
        XCTAssertEqual(model.errors, [:])
    }

    func testAddDevice_failure_letsThePersonTryAgain() {
        for step in ["logIn", "addDevice"] {
            let model = makeModel {
                if step == "logIn" { $0.logIn = { $2(false) } } else { $0.addDevice = { $0(false) } }
            }
            model.showSignIn()

            model.addDevice(email: "person@example.com", password: "secret1")

            XCTAssertEqual(model.screen, .signIn, step)
            XCTAssertNil(model.busyMessage, step)
        }
    }

    func testAddDevice_whileWaiting_ignoresAnotherTap() {
        let model = makeModel { $0.logIn = { _, _, _ in self.calls.append("logIn") } }

        model.addDevice(email: "person@example.com", password: "secret1")
        model.addDevice(email: "person@example.com", password: "secret1")

        XCTAssertEqual(calls, ["logIn"])
        XCTAssertNotNil(model.busyMessage)
    }

    // MARK: Home

    func testCheckAuthorization_onlyOnce_andOnlyIfAlreadyAdded() {
        makeModel().checkAuthorization()
        XCTAssertEqual(calls, [])

        PreyConfig.sharedInstance.isRegistered = true
        let model = makeModel()
        model.checkAuthorization()
        model.checkAuthorization()
        XCTAssertEqual(calls, ["check"])
    }

    func testOpen_withBiometrics_skipsThePassword() {
        let model = makeModel { $0.authenticate = { $0(.success) } }
        var opened = 0
        model.openSettings = { opened += 1 }

        model.open(.settings)
        XCTAssertEqual(opened, 1)
        model.open(.rename)

        XCTAssertEqual(model.screen, .rename)
        XCTAssertNil(model.passwordFor)
    }

    func testOpen_withoutBiometrics_asksForThePassword() {
        for result in [HomeModel.BiometricResult.unavailable, .cancelled] {
            let model = makeModel { $0.authenticate = { $0(result) } }
            var opened = 0
            model.openSettings = { opened += 1 }

            model.open(.settings)
            XCTAssertEqual(model.passwordFor, .settings)
            XCTAssertEqual(opened, 0)

            model.confirmPassword("short")
            XCTAssertEqual(model.errors, [.password: "Password must be at least 6 characters".localized])
            XCTAssertEqual(opened, 0)

            model.confirmPassword("secret1")
            XCTAssertNil(model.passwordFor)
            XCTAssertEqual(opened, 1)
        }
    }

    func testPassword_errorIsGoneWhenTheCardOpensAgain() {
        let model = makeModel()
        model.open(.settings)
        model.confirmPassword("short")

        model.passwordFor = nil
        model.open(.rename)

        XCTAssertEqual(model.errors, [:])
    }

    func testOpen_withinFiveMinutesOfThePassword_doesNotAskAgain() {
        var time: TimeInterval = 1000
        let model = makeModel { $0.now = { time } }
        var opened = 0
        model.openSettings = { opened += 1 }
        model.open(.settings)
        model.confirmPassword("secret1")

        time += 299
        model.open(.rename)
        XCTAssertEqual(model.screen, .rename)
        model.open(.settings)
        XCTAssertEqual(opened, 2)
        XCTAssertNil(model.passwordFor)

        // Opening something doesn't start the five minutes again.
        time += 1
        model.open(.settings)
        XCTAssertEqual(model.passwordFor, .settings)
        XCTAssertEqual(opened, 2)
    }

    func testOpen_withinFiveMinutesOfBiometrics_doesNotAskAgain() {
        var prompts = 0
        let model = makeModel { $0.authenticate = { prompts += 1; $0(.success) } }

        model.open(.settings)
        model.open(.settings)

        XCTAssertEqual(prompts, 1)
    }

    func testOpen_afterAddingTheDeviceWithThePassword_doesNotAskAgain() {
        let model = makeModel()
        model.addDevice(email: "person@example.com", password: "secret1")

        model.open(.rename)

        XCTAssertEqual(model.screen, .rename)
    }

    func testOpen_afterAWrongPassword_stillAsks() {
        let model = makeModel { $0.confirmPassword = { $1(false) } }
        model.open(.settings)
        model.confirmPassword("secret1")
        model.passwordFor = nil

        model.open(.settings)

        XCTAssertEqual(model.passwordFor, .settings)
    }

    func testPassword_wrong_keepsAsking() {
        let model = makeModel { $0.confirmPassword = { $1(false) } }
        model.openSettings = { XCTFail("Opened without the password") }
        model.open(.settings)

        model.confirmPassword("secret1")

        XCTAssertEqual(model.passwordFor, .settings)
        XCTAssertNil(model.busyMessage)
    }

    func testPassword_answerAfterCancelling_opensNothing() {
        var answer: ((Bool) -> Void)?
        let model = makeModel { $0.confirmPassword = { answer = $1 } }
        model.openSettings = { XCTFail("Opened after cancelling") }
        model.open(.settings)
        model.confirmPassword("secret1")

        model.passwordFor = nil
        answer?(true)

        XCTAssertNil(model.busyMessage)
    }

    // MARK: Rename

    func testRename_success_showsTheNameAsTyped() {
        let model = makeModel()

        model.rename(to: "  Ana's \"iPhone\" <b> \n")

        XCTAssertEqual(calls, ["rename Ana's \"iPhone\" <b>"])
        XCTAssertEqual(model.deviceName, "Ana's \"iPhone\" <b>")
        XCTAssertEqual(PreyConfig.sharedInstance.nameDevice, "Ana's \"iPhone\" <b>")
        XCTAssertEqual(model.screen, .home)
    }

    func testRename_unchanged_goesHomeWithoutARequest() {
        let model = makeModel { $0.authenticate = { $0(.success) } }
        model.open(.rename)

        model.rename(to: " Test phone ")

        XCTAssertEqual(model.screen, .home)
        XCTAssertEqual(calls, [])
    }

    func testRename_emptyOrFailed_keepsTheOldName() {
        let model = makeModel { $0.renameDevice = { $1(false) } }

        model.rename(to: "   ")
        XCTAssertEqual(model.errors, [.name: "Device name cannot be empty".localized])

        model.rename(to: "New name")
        XCTAssertEqual(model.errors, [:])
        XCTAssertEqual(alerts, ["Couldn't rename your device. Please try again.".localized])
        XCTAssertEqual(model.deviceName, "Test phone")
        XCTAssertNil(model.busyMessage)
    }

    func testProtectionChecks_followThePhone_butOnlyAlwaysDecidesProtected() {
        var isOn = true
        let model = makeModel {
            $0.isLocationPrecise = { isOn }
            $0.isBackgroundRefreshOn = { isOn }
        }
        XCTAssertTrue(model.isLocationPrecise)
        XCTAssertTrue(model.isBackgroundRefreshOn)

        isOn = false
        model.refresh()

        XCTAssertFalse(model.isLocationPrecise)
        XCTAssertFalse(model.isBackgroundRefreshOn)
        XCTAssertTrue(model.isProtected)
    }

    func testPreciseLocation_withoutLocation_isOff() {
        let model = makeModel { $0.locationAccess = { .off } }
        XCTAssertFalse(model.isLocationPrecise)
    }

    func testHomeVC_backFromTheSettingsApp_updatesTheChecks() {
        var isOn = false
        let home = HomeVC(model: makeModel { $0.isBackgroundRefreshOn = { isOn } })
        home.loadViewIfNeeded()

        isOn = true
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)

        XCTAssertTrue(home.model.isBackgroundRefreshOn)
    }

    func testFixLocation_asksTheFirstTime_andOpensSettingsAfterThat() {
        makeModel { $0.locationAccess = { .notAsked } }.fixLocation()
        XCTAssertEqual(calls, ["request"])

        for access in [HomeModel.LocationAccess.off, .whileUsing, .always] {
            calls = []
            makeModel { $0.locationAccess = { access } }.fixLocation()
            XCTAssertEqual(calls, ["settings"])
        }
    }

    // MARK: Controller

    func testHomeVC_opensSettings_andShowsTheNewNameOnReturn() throws {
        PreyConfig.sharedInstance.isRegistered = true
        let home = HomeVC(model: makeModel { $0.authenticate = { $0(.success) } })
        let navigation = UINavigationController(rootViewController: home)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        home.model.open(.settings)
        waitUntil { navigation.topViewController is SettingsVC && !navigation.isNavigationBarHidden }
        PreyConfig.sharedInstance.nameDevice = "Renamed in the panel"
        navigation.popViewController(animated: false)
        waitUntil { navigation.isNavigationBarHidden && home.model.deviceName == "Renamed in the panel" }
    }

    private func waitUntil(line: UInt = #line, _ condition: @escaping () -> Bool) {
        let done = expectation(for: NSPredicate { _, _ in condition() }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [done], timeout: 10), .completed, line: line)
    }

    // MARK: Brand

    func testPreyIcon_everyIconHasAnImage() {
        for icon in PreyIcon.allCases {
            XCTAssertNotNil(icon.image, icon.rawValue)
        }
        XCTAssertNotNil(UIImage(named: "PreyMark"))
    }

    func testSonarRing_growsAndIsInvisibleWhenItRestarts() {
        let start = SonarRing(index: 0, time: 0)
        let middle = SonarRing(index: 0, time: SonarRing.duration / 2)
        let end = SonarRing(index: 0, time: SonarRing.duration - 0.001)

        XCTAssertEqual(start.opacity, 0, accuracy: 0.01)
        XCTAssertGreaterThan(middle.opacity, 0.3)
        XCTAssertEqual(end.opacity, 0, accuracy: 0.01)
        XCTAssertLessThan(start.scale, middle.scale)
        XCTAssertLessThan(middle.scale, end.scale)
        XCTAssertLessThanOrEqual(end.scale, 1)
    }

    // MARK: Colors

    func testPreyPalette_isReadableInLightAndDark() {
        let onScreen = [PreyPalette.text, PreyPalette.secondaryText, PreyPalette.link, PreyPalette.success, PreyPalette.danger]
        for color in [PreyPalette.text, PreyPalette.secondaryText, PreyPalette.link, PreyPalette.success] {
            XCTAssertGreaterThanOrEqual(contrast(color, PreyPalette.background, .dark), 4.5)
        }
        // Only for the large "Not protected".
        XCTAssertGreaterThanOrEqual(contrast(PreyPalette.danger, PreyPalette.background, .dark), 3)
        for style in [UIUserInterfaceStyle.light, .dark] {
            for color in onScreen {
                XCTAssertGreaterThanOrEqual(contrast(color, PreyPalette.card, style), 4.5)
            }
            XCTAssertGreaterThanOrEqual(contrast(PreyPalette.onPrimary, PreyPalette.primary, style), 4.5)
            XCTAssertGreaterThanOrEqual(contrast(PreyPalette.onPrimary, PreyPalette.danger, style), 4.5)
            XCTAssertGreaterThanOrEqual(contrast(PreyPalette.border, PreyPalette.field, style), 3)
            // Icons and borders need less than text.
            XCTAssertGreaterThanOrEqual(contrast(PreyPalette.warning, PreyPalette.card, style), 3)
            XCTAssertGreaterThanOrEqual(contrast(PreyPalette.success, PreyPalette.card, style), 3)
        }
    }

    private func contrast(_ first: UIColor, _ second: UIColor, _ style: UIUserInterfaceStyle) -> CGFloat {
        let levels = [first, second].map { color -> CGFloat in
            var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
            color.resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&red, green: &green, blue: &blue, alpha: nil)
            let linear = [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }.sorted()
        return (levels[1] + 0.05) / (levels[0] + 0.05)
    }

    // MARK: Helpers

    private func makeModel(activationDelay: TimeInterval = 60, change: (inout HomeModel.Services) -> Void = { _ in }) -> HomeModel {
        var services = HomeModel.Services(
            logIn: { self.calls.append("logIn \($0)"); XCTAssertEqual($1, "secret1"); $2(true) },
            addDevice: { self.calls.append("addDevice"); $0(true) },
            fetchDeviceInfo: { self.calls.append("info"); $0(false) },
            confirmPassword: { $1(true) },
            renameDevice: { self.calls.append("rename \($0)"); $1(true) },
            authenticate: { $0(.unavailable) },
            requestLocation: { self.calls.append("request") },
            scanQRCode: { self.calls.append("scan") },
            locationAccess: { .always },
            isLocationPrecise: { true },
            isBackgroundRefreshOn: { true },
            openSystemSettings: { self.calls.append("settings") },
            checkAuthorization: { self.calls.append("check"); $0(true) },
            now: { 0 },
            showAlert: { message, _ in self.alerts.append(message) }
        )
        change(&services)
        return HomeModel(services: services, activationDelay: activationDelay)
    }
}
