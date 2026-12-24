//
//  HomeVC.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import Combine
import SwiftUI
import UIKit

/// First screen of the app: the onboarding, or Home once the device is added.
final class HomeVC: UIHostingController<HomeView> {
    let model: HomeModel
    private var screenChanges: AnyCancellable?
    private var returnsToApp: AnyCancellable?

    init(model: HomeModel = HomeModel()) {
        self.model = model
        super.init(rootView: HomeView(model: model))
        model.openSettings = { [weak self] in self?.openSettings() }
        rootView.openLegalPage = { [weak self] in self?.openLegalPage($0) }
        applyTheme()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PreyPalette.background
        // The permissions change in the Settings app.
        returnsToApp = NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.model.refresh() }
        screenChanges = model.$screen.dropFirst().removeDuplicates { $0 == $1 }.sink { _ in
            // VoiceOver would stay on an element that no longer exists.
            DispatchQueue.main.async { UIAccessibility.post(notification: .screenChanged, argument: nil) }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        applyTheme()
        model.refresh()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        model.checkAuthorization()
    }

    /// The app's top screen, unless something like Settings is on top of it.
    static var current: HomeVC? {
        let navigation = UIApplication.shared.delegate?.window??.rootViewController as? UINavigationController
        return navigation?.topViewController as? HomeVC
    }

    private func applyTheme() {
        let config = PreyConfig.sharedInstance
        // First run: getDarkModeState turns on "follow the system"; reading before it would lock the light theme.
        _ = config.getDarkModeState(self)
        let style: UIUserInterfaceStyle = config.isSystemDarkMode ? .unspecified : (config.isDarkMode ? .dark : .light)
        overrideUserInterfaceStyle = style
        // Settings and the navigation bar follow the same choice.
        navigationController?.overrideUserInterfaceStyle = style
    }

    private func openSettings() {
        navigationController?.pushViewController(SettingsVC(), animated: true)
    }

    private func openLegalPage(_ page: LegalPage) {
        guard let url = URL(string: page.address) else { return }
        navigationController?.setNavigationBarHidden(false, animated: true)
        navigationController?.pushViewController(LegalWebVC(url: url, title: page.title), animated: true)
    }
}

enum LegalPage: CaseIterable {
    case terms, privacy, cookies

    var title: String {
        switch self {
        case .terms: return "Terms of Service".localized
        case .privacy: return "Privacy Policy".localized
        case .cookies: return "Cookies".localized
        }
    }

    /// Fits the three links on one line; VoiceOver reads the full title.
    var shortTitle: String {
        switch self {
        case .terms: return "Terms".localized
        case .privacy: return "Privacy".localized
        case .cookies: return title
        }
    }

    var address: String {
        switch self {
        case .terms: return URLTermsPrey
        case .privacy: return URLPrivacyPrey
        case .cookies: return "https://www.preyproject.com/privacy#cookies"
        }
    }
}
