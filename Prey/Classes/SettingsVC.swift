//
//  SettingsVC.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import LocalAuthentication
import SwiftUI
import UIKit

final class SettingsVC: UIHostingController<SettingsView> {
    typealias DeleteRequest = (@escaping (_ isSuccess: Bool) -> Void) -> Void

    private let requestDelete: DeleteRequest
    private let leave: () -> Void

    /// Tests replace the request, which deletes the device from the account, and what follows it.
    init(requestDelete: @escaping DeleteRequest = { SettingsVC.detach.sendDeleteDevice($0) },
         leave: @escaping () -> Void = { SettingsVC.detach.detachDevice() }) {
        self.requestDelete = requestDelete
        self.leave = leave
        super.init(rootView: SettingsView())
        title = "Settings".localized
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private static var detach: Detach {
        Detach(withTarget: kAction.detach, withCommand: kCommand.start, withOptions: nil)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PreyPalette.background
        rootView.openSubscription = { [weak self] in self?.push(SubscriptionVC()) }
        rootView.openLegalPage = { [weak self] page in
            guard let url = URL(string: page.address) else { return }
            self?.push(LegalWebVC(url: url, title: page.title))
        }
        rootView.detach = { [weak self] in self?.confirmDelete() }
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

    private func confirmDelete() {
        // An alert, not an action sheet: iPad popovers drop the cancel button.
        let alert = UIAlertController(
            title: "Remove this device?".localized,
            message: "Prey will stop protecting it, so you won't be able to locate it. You can link it again anytime.".localized,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel".localized, style: .cancel))
        alert.addAction(UIAlertAction(title: "Remove device".localized, style: .destructive) { [weak self] _ in self?.deleteDevice() })
        present(alert, animated: true)
    }

    func deleteDevice() {
        setBusy("Detaching device ...".localized)
        requestDelete { [weak self] isSuccess in
            DispatchQueue.main.async {
                self?.setBusy(nil)
                // The request already explained the failure.
                if isSuccess { self?.leave() }
            }
        }
    }

    /// Going back while deleting would leave the answer without a screen.
    private func setBusy(_ message: String?) {
        rootView.busyMessage = message
        navigationItem.hidesBackButton = message != nil
        navigationController?.interactivePopGestureRecognizer?.isEnabled = message == nil
    }
}

struct SettingsView: View {
    var isPaid = PreyConfig.sharedInstance.isPro
    var busyMessage: String?
    var openSubscription: () -> Void = {}
    var openLegalPage: (LegalPage) -> Void = { _ in }
    var detach: () -> Void = {}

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
            PreySection(title: "Support and legal".localized) {
                FormRow(icon: .help, title: "Help".localized, detail: "Guides and answers on our website".localized) {
                    if let url = URL(string: URLHelpPrey) { UIApplication.shared.open(url) }
                }
                FormRow(icon: .document, title: LegalPage.terms.title) { openLegalPage(.terms) }
                FormRow(icon: .lock, title: LegalPage.privacy.title) { openLegalPage(.privacy) }
            }
            PreySection {
                FormRow(icon: .delete, title: "Detach device".localized, detail: "Prey will stop locating it".localized,
                        isDestructive: true, action: detach)
            }
            Section {
                Text("Version".localized + " " + appVersion)
                    .foregroundColor(Color(PreyPalette.secondaryText)).frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }
        }
        .busy(busyMessage)
        .brandScreen()
    }

    private var device: some View {
        VStack(spacing: Spacing.xs) {
            IconBadge(icon: .phone)
            Text(PreyConfig.sharedInstance.nameDevice ?? UIDevice.current.name)
                .font(.prey(.xxl, bold: true)).accessibilityAddTraits(.isHeader)
            // Which account this device is in, for people with more than one.
            if let email = PreyConfig.sharedInstance.userEmail, !email.isEmpty {
                Text(email).foregroundColor(Color(PreyPalette.secondaryText))
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.md)
    }
}
