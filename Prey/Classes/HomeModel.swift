//
//  HomeModel.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import LocalAuthentication
import UIKit

/// Decides which screen `HomeVC` shows and runs its actions; the views only draw it.
final class HomeModel: ObservableObject {
    enum Screen {
        case start, whatsPrey, permissions, signIn, activation, home, rename
    }

    /// What the password or biometrics unlock.
    enum Destination: String, Identifiable {
        case settings, rename
        var id: Self { self }
    }

    enum LocationAccess {
        case always, whileUsing, off, notAsked
    }

    enum Field {
        case email, password, name
    }

    enum BiometricResult {
        case success, cancelled, unavailable
    }

    /// Everything that leaves the screen, so tests can replace it.
    struct Services {
        typealias Completion = (_ isSuccess: Bool) -> Void

        var logIn: (_ email: String, _ password: String, @escaping Completion) -> Void
        var addDevice: (@escaping Completion) -> Void
        var fetchDeviceInfo: (@escaping Completion) -> Void
        var confirmPassword: (_ password: String, @escaping Completion) -> Void
        var renameDevice: (_ name: String, @escaping Completion) -> Void
        var authenticate: (@escaping (BiometricResult) -> Void) -> Void
        var requestLocation: () -> Void
        var scanQRCode: () -> Void
        var locationAccess: () -> LocationAccess
        var isLocationPrecise: () -> Bool
        var isBackgroundRefreshOn: () -> Bool
        var openSystemSettings: () -> Void
        var checkAuthorization: (@escaping (_ granted: Bool) -> Void) -> Void
        /// Seconds since an arbitrary moment.
        var now: () -> TimeInterval
        var showAlert: (_ message: String, _ title: String) -> Void
    }

    @Published private(set) var screen: Screen
    @Published private(set) var isLocationDenied = false
    @Published private(set) var locationAccess = LocationAccess.notAsked
    @Published private(set) var isLocationPrecise = false
    @Published private(set) var isBackgroundRefreshOn = false
    @Published private(set) var isMsp = false
    @Published private(set) var deviceName = ""
    @Published private(set) var busyMessage: String?
    @Published var passwordFor: Destination? {
        didSet { errors = [:] }
    }
    /// What to fix in each field, shown under it until the person edits it.
    @Published var errors: [Field: String] = [:]

    var openSettings: () -> Void = {}

    /// "While using the app" can't locate a lost device.
    var isProtected: Bool { locationAccess == .always }

    private let services: Services
    private let activationDelay: TimeInterval
    /// Adding the device already asks for the location, so only a launch with the device added checks it.
    private var mustCheckAuthorization: Bool
    static let unlockDuration: TimeInterval = 5 * 60
    private var unlockedAt: TimeInterval?
    private var isUnlocked: Bool {
        guard let unlockedAt = unlockedAt else { return false }
        return services.now() - unlockedAt < Self.unlockDuration
    }

    init(services: Services = .live, activationDelay: TimeInterval = 3) {
        self.services = services
        self.activationDelay = activationDelay
        let isRegistered = PreyConfig.sharedInstance.isRegistered
        mustCheckAuthorization = isRegistered
        screen = isRegistered ? .home : .start
        refresh()
    }

    /// The name, plan or permission can change in Settings, in a sync or outside the app.
    func refresh() {
        let config = PreyConfig.sharedInstance
        let name = config.nameDevice ?? ""
        deviceName = name.isEmpty ? UIDevice.current.name : name
        isMsp = config.isMsp
        locationAccess = services.locationAccess()
        isLocationPrecise = [.always, .whileUsing].contains(locationAccess) && services.isLocationPrecise()
        isBackgroundRefreshOn = services.isBackgroundRefreshOn()
    }

    /// Call it once the screen can present the system prompts.
    func checkAuthorization() {
        guard mustCheckAuthorization, screen == .home else { return }
        mustCheckAuthorization = false
        services.checkAuthorization { [weak self] _ in
            Self.onMain { self?.refresh() }
        }
    }

    // MARK: Onboarding

    func showPermissions() {
        screen = .permissions
    }

    func showWhatsPrey() {
        screen = .whatsPrey
    }

    func showSignIn() {
        screen = .signIn
    }

    func requestLocation() {
        services.requestLocation()
    }

    /// Also called when the person comes back from Settings with the permission on.
    func locationAnswered(granted: Bool) {
        refresh()
        guard screen == .permissions else { return }
        isLocationDenied = !granted
        if granted { showSignIn() }
    }

    func scanQRCode() {
        services.scanQRCode()
    }

    func addDevice(email: String, password: String) {
        guard busyMessage == nil else { return }
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        errors = [:]
        errors[.email] = Self.emailError(email)
        errors[.password] = Self.passwordError(password)
        guard errors.isEmpty else { return }

        busyMessage = "Attaching device...".localized
        services.logIn(email, password) { [weak self] isSuccess in
            guard isSuccess else { return Self.onMain { self?.busyMessage = nil } }
            self?.services.addDevice { isSuccess in
                guard isSuccess else { return Self.onMain { self?.busyMessage = nil } }
                // The backend can assign a different name, so a failure here isn't a problem.
                self?.services.fetchDeviceInfo { _ in
                    Self.onMain {
                        self?.busyMessage = nil
                        self?.unlockedAt = self?.services.now()
                        self?.showActivation()
                    }
                }
            }
        }
    }

    func showActivation() {
        refresh()
        screen = .activation
        DispatchQueue.main.asyncAfter(deadline: .now() + activationDelay) { [weak self] in
            guard self?.screen == .activation else { return }
            self?.showHome()
        }
    }

    // MARK: Home

    func showHome() {
        refresh()
        screen = .home
    }

    func fixLocation() {
        // iOS shows its prompt only once; after that, only the Settings app can change it.
        if locationAccess == .notAsked { services.requestLocation() } else { services.openSystemSettings() }
    }

    func openSystemSettings() {
        services.openSystemSettings()
    }

    func open(_ destination: Destination) {
        if isUnlocked { return show(destination) }
        services.authenticate { [weak self] result in
            Self.onMain {
                switch result {
                case .success: self?.unlock(destination)
                case .unavailable, .cancelled: self?.passwordFor = destination
                }
            }
        }
    }

    func confirmPassword(_ password: String) {
        guard busyMessage == nil, let destination = passwordFor else { return }
        errors[.password] = Self.passwordError(password)
        guard errors.isEmpty else { return }
        busyMessage = "Please wait".localized
        services.confirmPassword(password) { [weak self] isSuccess in
            Self.onMain {
                self?.busyMessage = nil
                // The request already explained the failure; the sheet stays open to try again.
                guard isSuccess, self?.passwordFor == destination else { return }
                self?.passwordFor = nil
                self?.unlock(destination)
            }
        }
    }

    func rename(to newName: String) {
        guard busyMessage == nil else { return }
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        errors[.name] = name.isEmpty ? "Device name cannot be empty".localized : nil
        guard errors.isEmpty else { return }
        guard name != deviceName else { return showHome() }

        busyMessage = "Please wait".localized
        services.renameDevice(name) { [weak self] isSuccess in
            Self.onMain {
                self?.busyMessage = nil
                guard isSuccess else {
                    self?.alert("Couldn't rename your device. Please try again.".localized)
                    return
                }
                PreyConfig.sharedInstance.nameDevice = name
                PreyConfig.sharedInstance.saveValues()
                self?.showHome()
            }
        }
    }

    // MARK: Helpers

    private func unlock(_ destination: Destination) {
        unlockedAt = services.now()
        show(destination)
    }

    private func show(_ destination: Destination) {
        switch destination {
        case .settings: openSettings()
        case .rename:
            errors = [:]
            screen = .rename
        }
    }

    private static func emailError(_ email: String) -> String? {
        if email.isEmpty { return "Complete this field to continue".localized }
        return isInvalidEmail(email, withPattern: emailRegExp) ? "Enter a valid email address".localized : nil
    }

    static func passwordError(_ password: String) -> String? {
        if password.isEmpty { return "Complete this field to continue".localized }
        return password.count < 6 ? "Password must be at least 6 characters".localized : nil
    }

    private func alert(_ message: String) {
        services.showAlert(message, "We have a situation!".localized)
    }

    private static func onMain(_ action: @escaping () -> Void) {
        if Thread.isMainThread { action() } else { DispatchQueue.main.async(execute: action) }
    }
}

// MARK: - Live services

extension HomeModel.Services {
    static let live = HomeModel.Services(
        logIn: { PreyUser.logInToPrey($0, userPassword: $1, onCompletion: $2) },
        addDevice: { PreyDevice.addDeviceWith($0) },
        fetchDeviceInfo: { PreyDevice.infoDevice($0) },
        confirmPassword: { password, completion in
            guard let apiKey = PreyConfig.sharedInstance.userApiKey else {
                displayErrorAlert("Wrong password. Try again.".localized, titleMessage: "We have a situation!".localized)
                return completion(false)
            }
            PreyUser.getTokenFromPanel(apiKey, userPassword: password, onCompletion: completion)
        },
        renameDevice: { PreyDevice.renameDevice($0, onCompletion: $1) },
        authenticate: authenticateWithBiometrics,
        requestLocation: { DeviceAuth.sharedInstance.requestAuthLocation() },
        scanQRCode: {
            let scanner = QRCodeScannerVC()
            scanner.modalPresentationStyle = .fullScreen
            HomeVC.current?.present(scanner, animated: true)
        },
        locationAccess: { DeviceAuth.sharedInstance.locationAccess },
        isLocationPrecise: { DeviceAuth.sharedInstance.authLocation.accuracyAuthorization == .fullAccuracy },
        isBackgroundRefreshOn: { DeviceAuth.sharedInstance.checkBackgroundRefreshStatus() },
        openSystemSettings: {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        },
        checkAuthorization: { DeviceAuth.sharedInstance.checkAllDeviceAuthorization(completionHandler: $0) },
        // Unlike `Date`, changing the phone's clock doesn't move it, and it keeps counting while the phone sleeps.
        now: { TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000 },
        showAlert: { displayErrorAlert($0, titleMessage: $1) }
    )

    private static func authenticateWithBiometrics(_ completion: @escaping (HomeModel.BiometricResult) -> Void) {
        let context = LAContext()
        guard PreyConfig.isBiometricAuthEnabled, PreyConfig.sharedInstance.isTouchIDEnabled,
              context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        else {
            return completion(.unavailable)
        }
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                               localizedReason: "Authenticate to access Prey settings".localized) { isSuccess, _ in
            completion(isSuccess ? .success : .cancelled)
        }
    }
}
