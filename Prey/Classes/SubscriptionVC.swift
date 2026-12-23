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

    private let card = UIStackView()
    private let footer = UIStackView()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private weak var legalLinksStack: UIStackView?

    private var product: Product?
    private var buttons: [UIButton] = []
    private var cardBorder: UIColor?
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
        view.backgroundColor = UIColor(named: "TableBackground")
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

        card.axis = .vertical
        card.spacing = 16
        card.isLayoutMarginsRelativeArrangement = true
        card.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24)
        card.layer.cornerRadius = 16
        footer.axis = .vertical
        footer.spacing = 8

        let column = UIStackView(arrangedSubviews: [card, footer])
        column.axis = .vertical
        column.spacing = 16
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
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let isLarge = view.traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        legalLinksStack?.axis = isLarge ? .vertical : .horizontal
        legalLinksStack?.spacing = isLarge ? 0 : 24
        // CGColor doesn't follow dark mode by itself.
        card.layer.borderColor = cardBorder?.resolvedColor(with: view.traitCollection).cgColor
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
        (card.arrangedSubviews + footer.arrangedSubviews).forEach { $0.removeFromSuperview() }
        buttons = []
        card.isHidden = false
        styleCard()

        switch state {
        case .loading:
            // Paid accounts shouldn't see a flash of the offer.
            card.isHidden = PreyConfig.sharedInstance.isPro
            add([heading("Prey Starter"), benefits()], to: card)
        case let .offer(price):
            let priceLabel = label(price, bold: true, size: 28)
            add([heading("Prey Starter"), benefits(), priceLabel, label("Renews every year. Cancel anytime.".localized),
                 filledButton("Subscribe", #selector(subscribe))], to: card)
            card.setCustomSpacing(4, after: priceLabel)
            add([restoreButton(), label(disclosure, color: Palette.secondary)], to: footer)
        case .unavailable:
            add([heading("Prey Starter"), benefits(),
                 label("We couldn't load the price. Check your connection and try again.".localized),
                 filledButton("Try again", #selector(retry))], to: card)
            add([restoreButton()], to: footer)
        case .pending:
            add([status("clock.fill", Palette.link, "Purchase pending",
                        "We'll activate Prey Starter as soon as the purchase is approved.")], to: card)
            add([restoreButton()], to: footer)
        case .activating:
            add([status("clock.fill", Palette.link, "Payment received",
                        "We're activating Prey Starter on your account. This can take a few minutes, and you don't need to buy it again.")], to: card)
            add([supportButton(), restoreButton()], to: footer)
        case .active:
            styleCard(border: Palette.success, background: Palette.successBackground)
            add([status("checkmark.circle.fill", Palette.success, "Prey Starter", "Your Prey Starter subscription is active."),
                 filledButton("Manage subscription", #selector(manageSubscription))], to: card)
            add([restoreButton()], to: footer)
        case .paidElsewhere:
            add([status("checkmark.circle.fill", Palette.success, "You already have a paid plan",
                        "You don't need to buy Prey Starter for this account.")], to: card)
        case .linkedToAnotherAccount:
            styleCard(border: Palette.warning, background: Palette.warningBackground)
            add([refusal(.linkedToAnotherAccount)], to: card)
            add([supportButton(), manageLink(), restoreButton()], to: footer)
        case .chargedWithoutActivation:
            styleCard(border: Palette.warning, background: Palette.warningBackground)
            add([refusal(.accountAlreadyPaid), filledButton("Request a refund", #selector(requestRefund))], to: card)
            add([manageLink(), supportButton(), restoreButton()], to: footer)
        }
        add([legalLinks()], to: footer)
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
        if busy {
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
    enum Palette {
        static let card = dynamic(0xFFFFFF, 0x34445C)
        static let secondary = dynamic(0x4A6373, 0xBFD0E6)
        static let link = dynamic(0x095098, 0x8CCBF5)
        static let button = color(0x3B79B9)
        static let success = dynamic(0x0F814D, 0x5FD39B)
        static let successBackground = dynamic(0xEDFAF4, 0x34445C)
        static let warning = dynamic(0x8A5200, 0xFFC107)
        static let warningBackground = dynamic(0xFFF8E1, 0x34445C)

        private static func dynamic(_ light: Int, _ dark: Int) -> UIColor {
            UIColor { color($0.userInterfaceStyle == .dark ? dark : light) }
        }

        private static func color(_ hex: Int) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }

    func add(_ views: [UIView], to stack: UIStackView) {
        views.forEach(stack.addArrangedSubview)
    }

    func styleCard(border: UIColor? = nil, background: UIColor = Palette.card) {
        cardBorder = border
        card.layer.borderWidth = border == nil ? 0 : 1
        card.backgroundColor = background
    }

    func scaledFont(_ name: String, _ size: CGFloat) -> UIFont {
        UIFontMetrics.default.scaledFont(for: UIFont(name: name, size: size) ?? .systemFont(ofSize: size), compatibleWith: traitCollection)
    }

    func label(_ text: String, bold: Bool = false, size: CGFloat = 16, color: UIColor? = nil) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.textColor = color ?? UIColor(named: "TxtLbl")
        label.font = scaledFont(bold ? fontTitilliumBold : fontTitilliumRegular, size)
        label.adjustsFontForContentSizeCategory = true
        return label
    }

    func heading(_ text: String) -> UILabel {
        let heading = label(text.localized, bold: true, size: 24)
        heading.accessibilityTraits.insert(.header)
        return heading
    }

    func benefits() -> UIView {
        // List only what works on iOS; other Starter actions aren't supported by this app.
        let rows = ["Protect up to 5 devices", "Locate your devices with enhanced accuracy"]
            .map { iconRow("checkmark", Palette.success, label($0.localized)) }
        let list = UIStackView(arrangedSubviews: rows)
        list.axis = .vertical
        list.spacing = 8
        return list
    }

    func status(_ symbol: String, _ color: UIColor, _ title: String, _ message: String) -> UIView {
        let texts = UIStackView(arrangedSubviews: [heading(title), label(message.localized)])
        texts.axis = .vertical
        texts.spacing = 8
        return iconRow(symbol, color, texts, size: 22)
    }

    func refusal(_ outcome: StoreManager.PurchaseOutcome) -> UIView {
        let text = rejectionText(outcome)
        return status("exclamationmark.triangle.fill", Palette.warning, text?.title ?? "", text?.message ?? "")
    }

    func iconRow(_ symbol: String, _ color: UIColor, _ content: UIView, size: CGFloat = 16) -> UIView {
        let configuration = UIImage.SymbolConfiguration(pointSize: size, weight: .bold)
        let icon = UIImageView(image: UIImage(systemName: symbol, withConfiguration: configuration))
        icon.tintColor = color
        icon.contentMode = .top
        icon.setContentHuggingPriority(.required, for: .horizontal)
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)
        let holder = UIStackView(arrangedSubviews: [icon])
        holder.isLayoutMarginsRelativeArrangement = true
        holder.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 4, leading: 0, bottom: 0, trailing: 0)
        let row = UIStackView(arrangedSubviews: [holder, content])
        row.spacing = 8
        row.alignment = .top
        return row
    }

    func filledButton(_ title: String, _ action: Selector) -> UIButton {
        var configuration = UIButton.Configuration.filled()
        configuration.title = title.localized
        configuration.titleAlignment = .center
        configuration.baseBackgroundColor = Palette.button
        configuration.baseForegroundColor = .white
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
        button.tintColor = Palette.link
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
