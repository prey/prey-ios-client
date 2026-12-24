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
final class SubscriptionVC: UIHostingController<SubscriptionView> {
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var product: Product?
    private var isBusy = false

    // MARK: Init

    init() {
        super.init(rootView: SubscriptionView())
        if !PreyConfig.sharedInstance.isSystemDarkMode {
            overrideUserInterfaceStyle = PreyConfig.sharedInstance.isDarkMode ? .dark : .light
        }
        rootView.perform = { [weak self] in self?.perform($0) }
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Subscription".localized
        view.backgroundColor = PreyPalette.background
        spinner.color = PreyPalette.text.resolved(.dark)
        navigationItem.rightBarButtonItem = UIBarButtonItem(customView: spinner)
        Task { await refresh() }
        NotificationCenter.default.addObserver(self, selector: #selector(purchaseDidChange), name: StoreManager.didChange, object: nil)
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

    private func currentState(after known: StoreManager.PurchaseOutcome?) async -> SubscriptionState {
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

    func render(_ state: SubscriptionState) {
        rootView.state = state
    }

    private func setBusy(_ busy: Bool) {
        isBusy = busy
        rootView.isBusy = busy
        // While loading, the screen has its own loader.
        if busy, rootView.state.content != nil { spinner.startAnimating() } else { spinner.stopAnimating() }
    }

    // MARK: Actions

    private func perform(_ action: SubscriptionAction) {
        switch action {
        case .subscribe: subscribe()
        case .retry: retry()
        case .manage: manageSubscription()
        case .refund: requestRefund()
        case .restore: restorePurchases()
        case .support: contactSupport()
        case .terms: showLegalPage(.terms)
        case .privacy: showLegalPage(.privacy)
        }
    }

    private func subscribe() {
        guard let product = product else { return }
        run {
            let outcome = try await StoreManager.shared.purchase(product)
            guard outcome != .cancelled else { return }
            await self.refresh(after: outcome)
            // The screen itself explains every other outcome.
            if outcome == .activated {
                self.showAlert("You're all set".localized, "Prey Starter is now active on your account.".localized)
            }
        }
    }

    private func restorePurchases() {
        run {
            let outcome = try await StoreManager.shared.restore()
            await self.refresh(after: outcome)
            if let text = outcome?.refusal {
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

    private func requestRefund() {
        guard let scene = view.window?.windowScene else { return }
        run {
            guard let transaction = await StoreManager.shared.starterTransaction() else { return await self.refresh() }
            if try await transaction.beginRefundRequest(in: scene) == .success {
                self.showAlert("Refund requested".localized, "Apple will review your request. Cancel the renewal too, so you aren't charged again.".localized)
            }
        }
    }

    private func manageSubscription() {
        guard let scene = view.window?.windowScene else { return }
        run {
            try await AppStore.showManageSubscriptions(in: scene)
            await self.refresh()
        }
    }

    private func retry() {
        render(.loading)
        Task { await refresh() }
    }

    private func contactSupport() {
        guard let url = URL(string: URLHelpPrey) else { return }
        UIApplication.shared.open(url)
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

    private func showLegalPage(_ page: LegalPage) {
        guard let url = URL(string: page.address) else { return }
        navigationController?.pushViewController(LegalWebVC(url: url, title: page.title), animated: true)
    }

    private func showAlert(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - Content

/// Only `.offer` sells, so nobody who can't buy sees a price or payment terms.
enum SubscriptionState {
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

enum SubscriptionAction: CaseIterable {
    case subscribe, retry, manage, refund, restore, support, terms, privacy

    var title: String {
        switch self {
        case .subscribe: return "Subscribe".localized
        case .retry: return "Try again".localized
        case .manage: return "Manage subscription".localized
        case .refund: return "Request a refund".localized
        case .restore: return "Restore Purchases".localized
        case .support: return "Contact Support".localized
        case .terms: return LegalPage.terms.title
        case .privacy: return LegalPage.privacy.title
        }
    }

    var icon: PreyIcon {
        switch self {
        case .subscribe, .manage, .refund: return .billing
        case .retry, .restore: return .update
        case .support: return .help
        case .terms: return .document
        case .privacy: return .lock
        }
    }
}

struct SubscriptionContent {
    enum Tone { case neutral, success, warning }

    var icon = PreyIcon.protection
    var tone = Tone.neutral
    var title = "Prey Starter"
    var price: String?
    var message: String?
    var showsBenefits = false
    var mainAction: SubscriptionAction?
    var disclosure: String?
    /// The rows under the card; the legal links are on every state.
    var links: [SubscriptionAction] = [.restore]
}

extension SubscriptionState {
    /// Nil while loading.
    var content: SubscriptionContent? {
        switch self {
        case .loading:
            return nil
        case let .offer(price):
            return SubscriptionContent(price: price, message: "Renews every year. Cancel anytime.".localized, showsBenefits: true,
                                       mainAction: .subscribe, disclosure: Self.disclosure)
        case .unavailable:
            return SubscriptionContent(message: "We couldn't load the price. Check your connection and try again.".localized,
                                       showsBenefits: true, mainAction: .retry)
        case .pending:
            return SubscriptionContent(icon: .clock, title: "Purchase pending".localized,
                                       message: "We'll activate Prey Starter as soon as the purchase is approved.".localized)
        case .activating:
            return SubscriptionContent(icon: .clock, title: "Payment received".localized,
                                       // swiftlint:disable:next line_length
                                       message: "We're activating Prey Starter on your account. This can take a few minutes, and you don't need to buy it again.".localized,
                                       links: [.support, .restore])
        case .active:
            return SubscriptionContent(icon: .success, tone: .success, message: "Your Prey Starter subscription is active.".localized,
                                       showsBenefits: true, mainAction: .manage)
        case .paidElsewhere:
            return SubscriptionContent(icon: .success, tone: .success, title: "You already have a paid plan".localized,
                                       message: "You don't need to buy Prey Starter for this account.".localized, links: [])
        case .linkedToAnotherAccount:
            let text = StoreManager.PurchaseOutcome.linkedToAnotherAccount.refusal
            return SubscriptionContent(icon: .warning, tone: .warning, title: text?.title.localized ?? "", message: text?.message.localized,
                                       links: [.support, .manage, .restore])
        case .chargedWithoutActivation:
            let text = StoreManager.PurchaseOutcome.accountAlreadyPaid.refusal
            return SubscriptionContent(icon: .warning, tone: .warning, title: text?.title.localized ?? "", message: text?.message.localized,
                                       mainAction: .refund, links: [.manage, .support, .restore])
        }
    }

    private static var disclosure: String {
        // swiftlint:disable:next line_length
        "Payment is charged to your Apple ID when you confirm. The subscription renews automatically every year at the same price unless you turn it off at least 24 hours before the current period ends. You can manage or cancel it anytime in your App Store account settings.".localized
    }
}

private extension StoreManager.PurchaseOutcome {
    /// Keys, not translated texts.
    var refusal: (title: String, message: String)? {
        switch self {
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
}

// MARK: - View

struct SubscriptionView: View {
    var state = SubscriptionState.loading
    var isBusy = false
    var perform: (SubscriptionAction) -> Void = { _ in }

    /// List only what works on iOS; other Starter actions aren't supported by this app.
    static let benefits = ["Protect up to 5 devices".localized, "Locate your devices with enhanced accuracy".localized]

    var body: some View {
        Group {
            if let content = state.content { details(content) } else { loader }
        }
        .brandScreen()
    }

    private var loader: some View {
        VStack(spacing: Spacing.md) {
            ProgressView().scaleEffect(1.5)
            Text("Loading subscription...".localized).font(.prey(.md))
        }
        .accessibilityElement(children: .combine)
    }

    private func details(_ content: SubscriptionContent) -> some View {
        PreyForm {
            Section { hero(content).listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden) }
            Section {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    if let message = content.message { Text(message) }
                    if content.showsBenefits { benefits }
                    if let action = content.mainAction {
                        Button(action.title) { perform(action) }.buttonStyle(PreyButtonStyle()).opacity(isBusy ? 0.5 : 1)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, Spacing.sm)
                .cardRow()
            } footer: {
                if let disclosure = content.disclosure {
                    Text(disclosure).font(.prey(.md)).foregroundColor(Color(PreyPalette.secondaryText)).padding(.top, Spacing.xs)
                }
            }
            PreySection {
                ForEach(content.links + [.terms, .privacy], id: \.self) { action in
                    FormRow(icon: action.icon, title: action.title, opensScreen: action != .restore) { perform(action) }
                }
            }
        }
        .disabled(isBusy)
    }

    private func hero(_ content: SubscriptionContent) -> some View {
        VStack(spacing: Spacing.xs) {
            IconBadge(icon: content.icon).foregroundColor(color(content.tone))
            Text(content.title).font(.prey(.xxl, bold: true)).accessibilityAddTraits(.isHeader)
            if let price = content.price { Text(price).font(.prey(.xxxl, bold: true)) }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.md)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("What's included".localized).font(.prey(.md, bold: true)).accessibilityAddTraits(.isHeader)
            ForEach(Self.benefits, id: \.self) { benefit in
                HStack(alignment: .top, spacing: Spacing.sm) {
                    IconView(.check).foregroundColor(Color(PreyPalette.success)).padding(.top, 3)
                    Text(benefit)
                }
            }
        }
    }

    private func color(_ tone: SubscriptionContent.Tone) -> Color {
        switch tone {
        case .neutral: return Color(PreyPalette.text)
        case .success: return Color(PreyPalette.success)
        case .warning: return Color(PreyPalette.warning)
        }
    }
}
