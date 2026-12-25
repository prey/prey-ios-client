//
//  SettingsVC.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import LocalAuthentication
import SwiftUI
import UIKit

/// Deletes the device; the rest of Settings needs no state.
final class SettingsModel: ObservableObject {
    /// Everything that leaves the screen, so tests can replace it.
    struct Services {
        typealias Completion = (_ isSuccess: Bool) -> Void

        var confirmPassword: (_ password: String, @escaping Completion) -> Void = HomeModel.Services.live.confirmPassword
        var requestDelete: (@escaping Completion) -> Void = {
            Detach(withTarget: kAction.detach, withCommand: kCommand.start, withOptions: nil).sendDeleteDevice($0)
        }
    }

    @Published var isConfirmingDelete = false {
        didSet { passwordError = nil }
    }
    @Published var passwordError: String?
    @Published private(set) var busyMessage: String?
    var services: Services
    var leave: () -> Void = {}

    init(services: Services = Services()) {
        self.services = services
    }

    /// Always asks for the password, even when Home was unlocked a moment ago.
    func deleteDevice(password: String) {
        guard busyMessage == nil else { return }
        passwordError = HomeModel.passwordError(password)
        guard passwordError == nil else { return }
        busyMessage = "Checking your password...".localized
        services.confirmPassword(password) { [weak self] isRight in
            Self.onMain {
                // The requests explain their own failures; the card stays open to try again.
                guard isRight else { self?.busyMessage = nil; return }
                self?.busyMessage = "Detaching device ...".localized
                self?.services.requestDelete { isDeleted in
                    Self.onMain {
                        self?.busyMessage = nil
                        if isDeleted { self?.leave() }
                    }
                }
            }
        }
    }

    private static func onMain(_ action: @escaping () -> Void) {
        if Thread.isMainThread { action() } else { DispatchQueue.main.async(execute: action) }
    }
}

final class SettingsVC: UIHostingController<SettingsView> {
    let model: SettingsModel

    init(model: SettingsModel = SettingsModel(), leave: @escaping () -> Void = {
        Detach(withTarget: kAction.detach, withCommand: kCommand.start, withOptions: nil).detachDevice()
    }) {
        self.model = model
        super.init(rootView: SettingsView(model: model))
        title = "Settings".localized
        model.leave = { [weak self] in
            // Leaving with the password card open would keep it over the next screen.
            guard let card = self?.presentedViewController else { return leave() }
            card.dismiss(animated: false, completion: leave)
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PreyPalette.background
        rootView.openSubscription = { [weak self] in self?.push(SubscriptionVC()) }
        rootView.openLegalPage = { [weak self] page in
            guard let url = URL(string: page.address) else { return }
            self?.push(LegalWebVC(url: url, title: page.title))
        }
        rootView.changeTheme = { [weak self] theme in
            PreyConfig.sharedInstance.theme = theme
            PreyConfig.sharedInstance.saveValues()
            self?.view.window?.overrideUserInterfaceStyle = theme.style
        }
        rootView.contactSupport = { [weak self] in self?.contactSupport() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
        // The plan can change after a purchase on the subscription screen.
        rootView.isPaid = PreyConfig.sharedInstance.isPro
    }

    private func push(_ controller: UIViewController) {
        navigationController?.pushViewController(controller, animated: true)
    }
}

extension UIViewController {
    /// Support only answers paid accounts, and only from the web panel. Everyone else gets the help center.
    func contactSupport(isPaid: Bool = PreyConfig.sharedInstance.isPro, openPage: (URL) -> Void = { UIApplication.shared.open($0) }) {
        guard isPaid else {
            if let url = URL(string: URLHelpPrey) { openPage(url) }
            return
        }
        let alert = UIAlertController(title: "Contact Support from the Prey Panel".localized,
                                      message: "On your computer, log in to panel.preyproject.com, open Help in the menu, and choose Contact Support.".localized,
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    var isPaid = PreyConfig.sharedInstance.isPro
    var openSubscription: () -> Void = {}
    var openLegalPage: (LegalPage) -> Void = { _ in }
    var contactSupport: () -> Void = {}
    var changeTheme: (PreyTheme) -> Void = { _ in }

    @State private var theme = PreyConfig.sharedInstance.theme
    @State private var usesBiometrics = PreyConfig.sharedInstance.isTouchIDEnabled
    private let hasBiometrics = PreyConfig.isBiometricAuthEnabled
        && LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)

    var body: some View {
        PreyForm {
            Section { device.listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden) }
            PreySection(title: "Account".localized) {
                FormRow(icon: .billing, title: "Subscription".localized,
                        detail: isPaid ? "See your plan".localized : "See what Prey Starter includes".localized,
                        value: isPaid ? "Paid plan".localized : "Free plan".localized, action: openSubscription)
                if hasBiometrics {
                    Toggle(isOn: $usesBiometrics) {
                        FormRow(icon: biometricAuth == "Face ID" ? .faceID : .touchID,
                                title: biometricAuth == "Face ID" ? "Use Face ID".localized : "Use Touch ID".localized)
                    }
                    .tint(Color(PreyPalette.success))
                    .onChange(of: usesBiometrics) { isOn in
                        PreyConfig.sharedInstance.isTouchIDEnabled = isOn
                        PreyConfig.sharedInstance.saveValues()
                    }
                }
            }
            PreySection(title: "Appearance".localized) {
                Menu {
                    Picker("Theme".localized, selection: $theme) {
                        ForEach(PreyTheme.allCases, id: \.self) { Text($0.title) }
                    }
                } label: {
                    HStack(spacing: Spacing.xs) {
                        FormRow(icon: .theme, title: "Theme".localized, value: theme.title)
                        IconView(.choose, size: 12).foregroundColor(Color(PreyPalette.border))
                    }
                }
                .onChange(of: theme) { changeTheme($0) }
            }
            PreySection(title: "Support and legal".localized) {
                FormRow(icon: .help, title: "Help".localized, detail: "Guides and answers on our website".localized) {
                    if let url = URL(string: URLHelpPrey) { UIApplication.shared.open(url) }
                }
                if isPaid {
                    FormRow(icon: .help, title: "Contact Support".localized, detail: "Available in the Prey Panel".localized, action: contactSupport)
                }
                FormRow(icon: .document, title: LegalPage.terms.title) { openLegalPage(.terms) }
                FormRow(icon: .lock, title: LegalPage.privacy.title) { openLegalPage(.privacy) }
            }
            PreySection {
                FormRow(icon: .delete, title: "Detach device".localized, detail: "Prey will stop locating it".localized,
                        isDestructive: true) { model.isConfirmingDelete = true }
            }
            Section {
                Text("Version".localized + " " + appVersion)
                    .foregroundColor(Color(PreyPalette.text)).frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
        }
        .brandScreen()
        .sheet(isPresented: $model.isConfirmingDelete) {
            PasswordCard(icon: .delete, title: "Remove this device?".localized,
                         message: "Prey will stop protecting it, so you won't be able to locate it. You can link it again anytime.".localized,
                         action: "Remove device".localized, isDestructive: true, busyMessage: model.busyMessage, error: $model.passwordError,
                         cancel: { model.isConfirmingDelete = false }, submit: model.deleteDevice)
        }
    }

    private var device: some View {
        VStack(spacing: Spacing.xs) {
            IconBadge(icon: .phone)
            Text(PreyConfig.sharedInstance.nameDevice ?? UIDevice.current.name)
                .font(.prey(.xxl, bold: true)).accessibilityAddTraits(.isHeader)
            // Which account this device is in, for people with more than one.
            if let email = PreyConfig.sharedInstance.userEmail, !email.isEmpty {
                Text(email).foregroundColor(Color(PreyPalette.text))
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.md)
    }
}
