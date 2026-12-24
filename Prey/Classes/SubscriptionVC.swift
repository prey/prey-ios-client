//
//  SubscriptionVC.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import StoreKit
import SwiftUI
import UIKit

/// Sells Prey Starter. App Review 3.1.2 requires the price, period, renewal terms,
/// Terms and Privacy links and a restore option on this screen.
class SubscriptionVC: UIViewController {
    /// Only `.offer` sells, so nobody who can't buy sees a price or payment terms.
    enum State {
        case loading
        case offer(price: String)
        case unavailable
        case pending
        case activating
        case active
        case paidElsewhere
        case linkedToAnotherAccount
        case chargedWithoutActivation
    }

    private let hero = UIStackView()
    private let card = UIStackView()
    private let actions = UIStackView()
    private let footer = UIStackView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let loader = UIStackView()
    private weak var legalLinksStack: UIStackView?

    private var product: Product?
    private var buttons: [UIButton] = []
    private var isBusy = false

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
        view.backgroundColor = PreyPalette.background
        let grid = UIHostingController(rootView: PreyBackground())
        addChild(grid)
        grid.view.frame = view.bounds
        grid.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(grid.view)
        grid.didMove(toParent: self)
        spinner.color = PreyPalette.text.resolved(.dark)
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
        buildLayout()
        render(.loading)
        Task { await refresh() }
        NotificationCenter.default.addObserver(self, selector: #selector(purchaseDidChange), name: StoreManager.didChange, object: nil)
    }

    // MARK: Layout

    private func buildLayout() {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        for (stack, spacing) in [(hero, 8), (card, 16), (actions, 8), (footer, 8)] as [(UIStackView, CGFloat)] {
            stack.axis = .vertical
            stack.spacing = spacing
        }
        hero.alignment = .center
        card.isLayoutMarginsRelativeArrangement = true
        card.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24)
        card.layer.cornerRadius = 16
        card.backgroundColor = PreyPalette.card

        let column = UIStackView(arrangedSubviews: [hero, card, actions, footer])
        // It sits on the navy background, except for the card.
        column.overrideUserInterfaceStyle = .dark
        column.axis = .vertical
        column.spacing = 24
        column.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(column)

        let fullWidth = column.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -32)
        // Above the labels' compression resistance; otherwise long texts push the card off the screen.
        fullWidth.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            column.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 24),
            column.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            column.centerXAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerXAnchor),
            column.widthAnchor.constraint(lessThanOrEqualToConstant: 480),
            fullWidth
        ])
        buildLoader()
    }

    private func buildLoader() {
        let indicator = UIActivityIndicatorView(style: .large)
        indicator.color = PreyPalette.text
        indicator.startAnimating()
        let text = label("Loading subscription...".localized)
        text.textAlignment = .center
        loader.addArrangedSubview(indicator)
        loader.addArrangedSubview(text)
        loader.axis = .vertical
        loader.spacing = 16
        loader.overrideUserInterfaceStyle = .dark
        loader.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(loader)
        NSLayoutConstraint.activate([
            loader.centerYAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerYAnchor),
            loader.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            loader.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let isLarge = view.traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        legalLinksStack?.axis = isLarge ? .vertical : .horizontal
        legalLinksStack?.spacing = isLarge ? 0 : 24
        card.overrideUserInterfaceStyle = view.traitCollection.userInterfaceStyle
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        view.setNeedsLayout()
    }

    // MARK: State

    @objc private func purchaseDidChange() {
        guard !isBusy else { return }
        Task { await refresh() }
    }

    /// Pass the outcome when it's already known, so the backend isn't asked twice.
    private func refresh(after known: StoreManager.PurchaseOutcome? = nil) async {
        setBusy(true)
        defer { setBusy(false) }
        await render(currentState(after: known))
    }

    private func currentState(after known: StoreManager.PurchaseOutcome?) async -> State {
        var outcome = known
        if outcome == nil { outcome = await StoreManager.shared.status() }
        switch outcome {
        case .activated: return .active
        case .awaitingActivation: return .activating
        case .pending: return .pending
        case .linkedToAnotherAccount: return .linkedToAnotherAccount
        case .accountAlreadyPaid: return .chargedWithoutActivation
        case .cancelled, nil: break
        }
        if PreyConfig.sharedInstance.isPro { return .paidElsewhere }
        product = try? await StoreManager.shared.loadStarter()
        guard let product = product else { return .unavailable }
        return .offer(price: String(format: "%@ per year".localized, product.displayPrice))
    }

    func render(_ state: State) {
        let stacks = [hero, card, actions, footer]
        stacks.flatMap(\.arrangedSubviews).forEach { $0.removeFromSuperview() }
        buttons = []
        loader.isHidden = true

        switch state {
        case .loading:
            loader.isHidden = false
        case let .offer(price):
            showHero(.protection, "Prey Starter", "Renews every year. Cancel anytime.", price: price)
            add(benefits(), to: card)
            add([filledButton("Subscribe", #selector(subscribe)), restoreButton()], to: actions)
            add([label(disclosure, color: PreyPalette.secondaryText)], to: footer)
        case .unavailable:
            showHero(.protection, "Prey Starter", "We couldn't load the price. Check your connection and try again.")
            add(benefits(), to: card)
            add([filledButton("Try again", #selector(retry)), restoreButton()], to: actions)
        case .pending:
            showHero(.clock, "Purchase pending", "We'll activate Prey Starter as soon as the purchase is approved.")
            add([restoreButton()], to: actions)
        case .activating:
            showHero(.clock, "Payment received",
                     "We're activating Prey Starter on your account. This can take a few minutes, and you don't need to buy it again.")
            add([supportButton(), restoreButton()], to: actions)
        case .active:
            showHero(.success, color: PreyPalette.success, "Prey Starter", "Your Prey Starter subscription is active.")
            add([filledButton("Manage subscription", #selector(manageSubscription)), restoreButton()], to: actions)
        case .paidElsewhere:
            showHero(.success, color: PreyPalette.success, "You already have a paid plan",
                     "You don't need to buy Prey Starter for this account.")
        case .linkedToAnotherAccount:
            showRefusal(.linkedToAnotherAccount)
            add([supportButton(), manageLink(), restoreButton()], to: actions)
        case .chargedWithoutActivation:
            showRefusal(.accountAlreadyPaid)
            add([filledButton("Request a refund", #selector(requestRefund)), manageLink(), supportButton(), restoreButton()], to: actions)
        }
        if loader.isHidden { add([legalLinks()], to: footer) }
        stacks.forEach { $0.isHidden = $0.arrangedSubviews.isEmpty }
        buttons.forEach { $0.isEnabled = !isBusy }
        view.setNeedsLayout()
    }

    private var disclosure: String {
        // swiftlint:disable:next line_length
        "Payment is charged to your Apple ID when you confirm. The subscription renews automatically every year at the same price unless you turn it off at least 24 hours before the current period ends. You can manage or cancel it anytime in your App Store account settings.".localized
    }

    private func rejectionText(_ outcome: StoreManager.PurchaseOutcome?) -> (title: String, message: String)? {
        switch outcome {
        case .linkedToAnotherAccount:
            return ("This subscription is on another account",
                    "This Apple ID's subscription belongs to another Prey account. To use it here, delete this device in Settings and add it again with that account.")
        case .accountAlreadyPaid:
            return ("We didn't activate Prey Starter",
                    "Apple charged you, but your account already has a paid plan. Request a refund and cancel the renewal so you aren't charged again.")
        default:
            return nil
        }
    }

    private func setBusy(_ busy: Bool) {
        isBusy = busy
        if busy, loader.isHidden {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }
        buttons.forEach { $0.isEnabled = !busy }
    }

    // MARK: Actions

    @objc private func subscribe() {
        guard let product = product else { return }
        run {
            let outcome = try await StoreManager.shared.purchase(product)
            guard outcome != .cancelled else { return }
            await self.refresh(after: outcome)
            // The card itself explains every other outcome.
            if outcome == .activated {
                self.showAlert("You're all set".localized, "Prey Starter is now active on your account.".localized)
            }
        }
    }

    @objc private func restorePurchases() {
        run {
            let outcome = try await StoreManager.shared.restore()
            await self.refresh(after: outcome)
            if let text = self.rejectionText(outcome) {
                self.showAlert(text.title.localized, text.message.localized)
            } else if outcome == .activated {
                self.showAlert("Purchases restored".localized, "Prey Starter is active on your account.".localized)
            } else if outcome == nil {
                self.showAlert("No purchases found".localized, "We couldn't find a Prey Starter subscription for this Apple ID.".localized)
            } else {
                self.showAlert("Payment received".localized, "We're activating Prey Starter on your account. This can take a few minutes, and you don't need to buy it again.".localized)
            }
        }
    }

    @objc private func requestRefund() {
        guard let scene = view.window?.windowScene else { return }
        run {
            guard let transaction = await StoreManager.shared.starterTransaction() else { return await self.refresh() }
            if try await transaction.beginRefundRequest(in: scene) == .success {
                self.showAlert("Refund requested".localized, "Apple will review your request. Cancel the renewal too, so you aren't charged again.".localized)
            }
        }
    }

    @objc private func manageSubscription() {
        guard let scene = view.window?.windowScene else { return }
        run {
            try await AppStore.showManageSubscriptions(in: scene)
            await self.refresh()
        }
    }

    @objc private func retry() {
        render(.loading)
        Task { await refresh() }
    }

    @objc private func contactSupport() {
        guard let url = URL(string: URLHelpPrey) else { return }
        UIApplication.shared.open(url)
    }

    @objc private func showTerms() {
        showLegalPage(URLTermsPrey, title: "Terms of Service".localized)
    }

    @objc private func showPrivacy() {
        showLegalPage(URLPrivacyPrey, title: "Privacy Policy".localized)
    }

    private func run(_ action: @escaping () async throws -> Void) {
        Task {
            setBusy(true)
            defer { setBusy(false) }
            do {
                try await action()
            } catch {
                showAlert("We have a situation!".localized, error.localizedDescription)
            }
        }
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

// MARK: - Views

private extension SubscriptionVC {
    func add(_ views: [UIView], to stack: UIStackView) {
        views.forEach(stack.addArrangedSubview)
    }

    func scaledFont(_ name: String, _ size: CGFloat) -> UIFont {
        UIFontMetrics.default.scaledFont(for: UIFont(name: name, size: size) ?? .systemFont(ofSize: size), compatibleWith: traitCollection)
    }

    func label(_ text: String, bold: Bool = false, size: CGFloat = 16, color: UIColor? = nil) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.textColor = color ?? PreyPalette.text
        label.font = scaledFont(bold ? fontTitilliumBold : fontTitilliumRegular, size)
        label.adjustsFontForContentSizeCategory = true
        return label
    }

    func heading(_ text: String) -> UILabel {
        let heading = label(text.localized, bold: true, size: 24)
        heading.accessibilityTraits.insert(.header)
        return heading
    }

    func benefits() -> [UIView] {
        // List only what works on iOS; other Starter actions aren't supported by this app.
        let rows = ["Protect up to 5 devices", "Locate your devices with enhanced accuracy"]
            .map { iconRow(.success, PreyPalette.success, label($0.localized)) }
        let title = label("What's included".localized, bold: true)
        title.accessibilityTraits.insert(.header)
        return [title] + rows
    }

    func showHero(_ icon: PreyIcon, color: UIColor = PreyPalette.text, _ title: String, _ message: String, price: String? = nil) {
        let badge = UIHostingController(rootView: IconBadge(icon: icon).foregroundColor(Color(color)).environment(\.colorScheme, .dark)).view!
        badge.backgroundColor = .clear
        add([badge, heading(title)], to: hero)
        if let price = price { add([label(price, bold: true, size: 28)], to: hero) }
        add([label(message.localized)], to: hero)
        hero.arrangedSubviews.compactMap { $0 as? UILabel }.forEach { $0.textAlignment = .center }
    }

    func showRefusal(_ outcome: StoreManager.PurchaseOutcome) {
        let text = rejectionText(outcome)
        showHero(.warning, color: PreyPalette.warning, text?.title ?? "", text?.message ?? "")
    }

    func iconRow(_ symbol: PreyIcon, _ color: UIColor, _ content: UIView, size: CGFloat = 18) -> UIView {
        let icon = UIImageView(image: symbol.image)
        let side = UIFontMetrics.default.scaledValue(for: size, compatibleWith: traitCollection)
        NSLayoutConstraint.activate([icon.widthAnchor.constraint(equalToConstant: side), icon.heightAnchor.constraint(equalToConstant: side)])
        icon.tintColor = color
        icon.contentMode = .scaleAspectFit
        let holder = UIStackView(arrangedSubviews: [icon])
        holder.isLayoutMarginsRelativeArrangement = true
        holder.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 4, leading: 0, bottom: 0, trailing: 0)
        let row = UIStackView(arrangedSubviews: [holder, content])
        row.spacing = 12
        row.alignment = .top
        return row
    }

    func filledButton(_ title: String, _ action: Selector) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title.localized
        configuration.titleAlignment = .center
        configuration.baseBackgroundColor = PreyPalette.primary
        configuration.baseForegroundColor = PreyPalette.onPrimary
        configuration.background.cornerRadius = 8
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak self] attributes in
            var attributes = attributes
            attributes.font = self?.scaledFont(fontTitilliumBold, 17)
            return attributes
        }
        let button = UIButton(configuration: configuration)
        button.addTarget(self, action: action, for: .touchUpInside)
        buttons.append(button)
        return button
    }

    func linkButton(_ title: String, _ action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title.localized, for: .normal)
        button.titleLabel?.font = scaledFont(fontTitilliumRegular, 16)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.tintColor = PreyPalette.link
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    func actionLink(_ title: String, _ action: Selector) -> UIButton {
        let button = linkButton(title, action)
        buttons.append(button)
        return button
    }

    func restoreButton() -> UIButton { actionLink("Restore Purchases", #selector(restorePurchases)) }
    func manageLink() -> UIButton { actionLink("Manage subscription", #selector(manageSubscription)) }
    func supportButton() -> UIButton { linkButton("Contact Support", #selector(contactSupport)) }

    func legalLinks() -> UIView {
        let links = UIStackView(arrangedSubviews: [
            linkButton("Terms of Service", #selector(showTerms)),
            linkButton("Privacy Policy", #selector(showPrivacy))
        ])
        links.spacing = 24
        legalLinksStack = links
        let centered = UIStackView(arrangedSubviews: [links])
        centered.axis = .vertical
        centered.alignment = .center
        return centered
    }
}
