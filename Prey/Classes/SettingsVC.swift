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
    private var detachModule: Detach?

    init() {
        super.init(rootView: SettingsView())
        title = "Settings".localized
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
        rootView.detach = { [weak self] in self?.confirmDetach() }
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

    private func confirmDetach() {
        let detach = Detach(withTarget: kAction.detach, withCommand: kCommand.start, withOptions: nil)
        detachModule = detach
        detach.showDetachDeviceAction(view)
    }
}

struct SettingsView: View {
    var isPaid = PreyConfig.sharedInstance.isPro
    var openSubscription: () -> Void = {}
    var openLegalPage: (LegalPage) -> Void = { _ in }
    var detach: () -> Void = {}

    @State private var usesBiometrics = PreyConfig.sharedInstance.isTouchIDEnabled
    private let hasBiometrics = PreyConfig.isBiometricAuthEnabled
        && LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)

    var body: some View {
        PreyForm {
            PreySection {
                FormRow(icon: "creditcard", title: "Subscription".localized,
                        value: isPaid ? "Paid plan".localized : "Free plan".localized, action: openSubscription)
                if hasBiometrics {
                    Toggle(isOn: $usesBiometrics) {
                        FormRow(icon: biometricAuth == "Face ID" ? "faceid" : "touchid",
                                title: biometricAuth == "Face ID" ? "Use Face ID".localized : "Use Touch ID".localized)
                    }
                    .tint(Color(PreyPalette.success))
                    .onChange(of: usesBiometrics) { isOn in
                        PreyConfig.sharedInstance.isTouchIDEnabled = isOn
                        PreyConfig.sharedInstance.saveValues()
                    }
                }
            }
            PreySection(title: "About".localized) {
                FormRow(icon: "questionmark.circle", title: "Help".localized) {
                    if let url = URL(string: URLHelpPrey) { UIApplication.shared.open(url) }
                }
                FormRow(icon: "doc.text", title: LegalPage.terms.title) { openLegalPage(.terms) }
                FormRow(icon: "hand.raised", title: LegalPage.privacy.title) { openLegalPage(.privacy) }
                FormRow(icon: "info.circle", title: "Version".localized, value: appVersion)
            }
            PreySection {
                FormRow(icon: "trash", title: "Detach device".localized, isDestructive: true, action: detach)
            }
        }
    }
}
