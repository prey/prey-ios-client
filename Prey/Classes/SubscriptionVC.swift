//
//  SubscriptionVC.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import StoreKit
import UIKit

/// Sells Prey Starter. App Review 3.1.2 requires the price, period, renewal terms,
/// Terms and Privacy links and a restore option on this screen.
class SubscriptionVC: UIViewController {
    private let preyBlue = UIColor(red: 0, green: 0.5058, blue: 0.7607, alpha: 1.0)

    private let stack = UIStackView()
    private let statusLabel = UILabel()
    private let priceLabel = UILabel()
    private let subscribeButton = UIButton(type: .system)
    private let manageButton = UIButton(type: .system)
    private let restoreButton = UIButton(type: .system)
    private let disclosureLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)

    private var product: Product?

    // MARK: Init

    init() {
        super.init(nibName: nil, bundle: nil)
        if !PreyConfig.sharedInstance.isSystemDarkMode {
            overrideUserInterfaceStyle = PreyConfig.sharedInstance.isDarkMode ? .dark : .light
        }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Subscription".localized
        view.backgroundColor = UIColor(named: "TableBackground")
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
        buildLayout()
        Task { await refresh() }
    }

    // MARK: Layout

    private func buildLayout() {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 32),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -32),
            stack.leadingAnchor.constraint(equalTo: view.readableContentGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: view.readableContentGuide.trailingAnchor)
        ])

        let titleLabel = makeLabel("Prey Starter", font: fontTitilliumBold, size: IS_IPAD ? 32 : 26, color: "TxtLbl")
        // List only what works on iOS; other Starter actions aren't supported by this app.
        let benefits = [
            "Protect up to 5 devices, instead of 3 on the free plan".localized,
            "Locate your devices with enhanced accuracy".localized
        ]
        let summaryLabel = makeLabel(benefits.map { "•  " + $0 }.joined(separator: "\n"),
                                     font: fontTitilliumRegular, size: IS_IPAD ? 18 : 16, color: "TxtLbl")
        style(priceLabel, font: fontTitilliumBold, size: IS_IPAD ? 22 : 18, color: "TxtLbl")
        style(statusLabel, font: fontTitilliumRegular, size: IS_IPAD ? 18 : 16, color: "TxtLbl")
        style(disclosureLabel, font: fontTitilliumRegular, size: IS_IPAD ? 14 : 12, color: "DetailLbl")
        disclosureLabel.text = "Payment is charged to your Apple ID when you confirm. The subscription renews automatically every year at the same price unless you turn it off at least 24 hours before the current period ends. You can manage or cancel it anytime in your App Store account settings.".localized

        var filled = UIButton.Configuration.filled()
        filled.baseBackgroundColor = preyBlue
        filled.baseForegroundColor = .white
        filled.cornerStyle = .large
        filled.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        subscribeButton.configuration = filled
        subscribeButton.setTitle("Subscribe".localized, for: .normal)
        subscribeButton.addTarget(self, action: #selector(subscribe), for: .touchUpInside)

        configureLink(manageButton, title: "Manage subscription".localized, action: #selector(manageSubscription))
        configureLink(restoreButton, title: "Restore Purchases".localized, action: #selector(restorePurchases))
        let termsButton = UIButton(type: .system)
        configureLink(termsButton, title: "Terms of Service".localized, action: #selector(showTerms))
        let privacyButton = UIButton(type: .system)
        configureLink(privacyButton, title: "Privacy Policy".localized, action: #selector(showPrivacy))

        let links = UIStackView(arrangedSubviews: [termsButton, privacyButton])
        links.axis = .horizontal
        links.spacing = 24
        links.alignment = .center

        [titleLabel, summaryLabel, priceLabel, statusLabel, subscribeButton, manageButton,
         restoreButton, disclosureLabel, links].forEach(stack.addArrangedSubview)
        stack.setCustomSpacing(8, after: titleLabel)
        stack.setCustomSpacing(24, after: summaryLabel)
        stack.setCustomSpacing(24, after: restoreButton)

        [priceLabel, statusLabel, subscribeButton, manageButton].forEach { $0.isHidden = true }
    }

    private func makeLabel(_ text: String, font: String, size: CGFloat, color: String) -> UILabel {
        let label = UILabel()
        label.text = text
        style(label, font: font, size: size, color: color)
        return label
    }

    private func style(_ label: UILabel, font: String, size: CGFloat, color: String) {
        label.font = UIFont(name: font, size: size) ?? .systemFont(ofSize: size)
        label.textColor = UIColor(named: color)
        label.numberOfLines = 0
    }

    private func configureLink(_ button: UIButton, title: String, action: Selector) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont(name: fontTitilliumRegular, size: IS_IPAD ? 16 : 14)
        button.tintColor = preyBlue
        button.contentHorizontalAlignment = .leading
        button.addTarget(self, action: action, for: .touchUpInside)
    }

    // MARK: State

    private func refresh() async {
        setBusy(true)
        defer { setBusy(false) }

        let hasAppleSubscription = await StoreManager.shared.hasActiveAppleSubscription()
        if hasAppleSubscription {
            // Apple reports the subscription as active even when the backend refused it.
            let status = rejectionText(StoreManager.shared.rejection)?.message
                ?? "Your Prey Starter subscription is active.".localized
            show(status: status, canBuy: false, canManage: true)
            return
        }
        if PreyConfig.sharedInstance.isPro {
            show(status: "Your account already has a paid plan.".localized, canBuy: false, canManage: false)
            return
        }

        product = try? await StoreManager.shared.loadStarter()
        guard let product = product else {
            show(status: "The subscription isn't available right now. Please try again later.".localized, canBuy: false, canManage: false)
            return
        }
        priceLabel.text = String(format: "%@ per year".localized, product.displayPrice)
        show(status: nil, canBuy: true, canManage: false)
    }

    private func show(status: String?, canBuy: Bool, canManage: Bool) {
        statusLabel.text = status
        statusLabel.isHidden = status == nil
        priceLabel.isHidden = !canBuy
        subscribeButton.isHidden = !canBuy
        manageButton.isHidden = !canManage
    }

    private func rejectionText(_ outcome: StoreManager.PurchaseOutcome?) -> (title: String, message: String)? {
        switch outcome {
        case .linkedToAnotherAccount:
            return ("Subscription linked to another account".localized,
                    "This Apple ID's Prey Starter subscription belongs to another Prey account. To use it, link this device to that account.".localized)
        case .accountAlreadyPaid:
            return ("You already have a paid plan".localized,
                    "Apple charged you for Prey Starter, but your account already has a paid plan, so we didn't activate it. You can cancel the renewal from Manage subscription and request a refund from Apple.".localized)
        default:
            return nil
        }
    }

    private func setBusy(_ busy: Bool) {
        busy ? spinner.startAnimating() : spinner.stopAnimating()
        [subscribeButton, restoreButton, manageButton].forEach { $0.isEnabled = !busy }
    }

    // MARK: Actions

    @objc private func subscribe() {
        guard let product = product else { return }
        Task {
            setBusy(true)
            defer { setBusy(false) }
            do {
                let outcome = try await StoreManager.shared.purchase(product)
                switch outcome {
                case .activated:
                    showAlert("You're all set".localized, "Prey Starter is now active on your account.".localized)
                case .awaitingActivation:
                    showAlert("Payment received".localized, "We're activating Prey Starter on your account. This can take a few minutes, and you don't need to buy it again.".localized)
                case .pending:
                    showAlert("Purchase pending".localized, "We'll activate Prey Starter as soon as the purchase is approved.".localized)
                case .linkedToAnotherAccount, .accountAlreadyPaid:
                    if let text = rejectionText(outcome) { showAlert(text.title, text.message) }
                case .cancelled:
                    return
                }
                await refresh()
            } catch {
                showAlert("We have a situation!".localized, error.localizedDescription)
            }
        }
    }

    @objc private func restorePurchases() {
        Task {
            setBusy(true)
            defer { setBusy(false) }
            do {
                let outcome = try await StoreManager.shared.restore()
                if let text = rejectionText(outcome) {
                    showAlert(text.title, text.message)
                } else if outcome == .activated {
                    showAlert("Purchases restored".localized, "Prey Starter is active on your account.".localized)
                } else if outcome == nil {
                    showAlert("No purchases found".localized, "We couldn't find a Prey Starter subscription for this Apple ID.".localized)
                } else {
                    showAlert("Payment received".localized, "We're activating Prey Starter on your account. This can take a few minutes, and you don't need to buy it again.".localized)
                }
                if outcome != nil { await refresh() }
            } catch {
                showAlert("We have a situation!".localized, error.localizedDescription)
            }
        }
    }

    @objc private func manageSubscription() {
        guard let scene = view.window?.windowScene else { return }
        Task {
            try? await AppStore.showManageSubscriptions(in: scene)
            await refresh()
        }
    }

    @objc private func showTerms() {
        showLegalPage(URLTermsPrey, title: "Terms of Service".localized)
    }

    @objc private func showPrivacy() {
        showLegalPage(URLPrivacyPrey, title: "Privacy Policy".localized)
    }

    private func showLegalPage(_ urlString: String, title: String) {
        guard let url = URL(string: urlString) else { return }
        navigationController?.pushViewController(LegalWebVC(url: url, title: title), animated: true)
    }

    private func showAlert(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}
