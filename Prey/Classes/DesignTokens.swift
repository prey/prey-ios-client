//
//  DesignTokens.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import SwiftUI
import UIKit

// Prey Design System tokens, with its names: https://storybook.preyhq.com/tokens

enum PreyColor {
    static let neutral100 = 0xFFFFFF
    static let neutral200 = 0xF3F5F8
    static let neutral500 = 0x718291
    static let neutral700 = 0x122F48
    static let neutral800 = 0x1A222C
    static let neutral900 = 0x12171E
    static let yellow400 = 0xFFC107
    static let starter700 = 0xC27A33
    static let blue400 = 0x8FB6CF
    static let blue600 = 0x3B79B9
    static let blue700 = 0x095098
    static let green500 = 0x5CB786
    static let green700 = 0x0F814D
    static let red500 = 0xCE6B82
    static let red700 = 0xC42E45
}

enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
}

enum Radius {
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
}

enum FontSize: CGFloat {
    case md = 16
    case lg = 18
    case xl = 20
    case xxl = 24
    case xxxl = 28

    /// Large text grows less in titles, so they leave room for what they introduce.
    var textStyle: Font.TextStyle {
        switch self {
        case .md: return .body
        case .lg, .xl: return .title3
        case .xxl: return .title2
        case .xxxl: return .title
        }
    }
}

/// What each token is for. The light and dark pairs are the ones the web panel uses.
enum PreyPalette {
    /// The same navy in both themes: what sits right on it always uses the dark colors.
    static let background = dynamic(PreyColor.neutral700, PreyColor.neutral700)
    static let card = dynamic(PreyColor.neutral100, PreyColor.neutral800)
    static let field = dynamic(PreyColor.neutral100, PreyColor.neutral900)
    // The panel's borders are too faint to show where a field is (3:1 minimum).
    static let border = dynamic(PreyColor.neutral500, PreyColor.neutral500)
    static let text = dynamic(PreyColor.neutral700, PreyColor.neutral100)
    static let link = dynamic(PreyColor.blue700, PreyColor.blue400)
    static let primary = dynamic(PreyColor.blue600, PreyColor.blue400)
    static let onPrimary = dynamic(PreyColor.neutral100, PreyColor.neutral900)
    static let success = dynamic(PreyColor.green700, PreyColor.green500)
    static let danger = dynamic(PreyColor.red700, PreyColor.red500)
    // The Warning yellow is invisible on white, so light mode uses the orange the panel has for "High".
    static let warning = dynamic(PreyColor.starter700, PreyColor.yellow400)

    private static func dynamic(_ light: Int, _ dark: Int) -> UIColor {
        UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }
}

/// Light or dark, chosen in Settings.
enum PreyTheme: CaseIterable {
    case system, light, dark

    /// The same two keys as the old Settings, so an update keeps the person's choice. A new install has none.
    init(savedIn defaults: UserDefaults) {
        if defaults.object(forKey: PreyConfigDevice.IsSystemDarkMode.rawValue) as? Bool ?? true {
            self = .system
        } else {
            self = defaults.bool(forKey: PreyConfigDevice.IsDarkMode.rawValue) ? .dark : .light
        }
    }

    func save(in defaults: UserDefaults) {
        defaults.set(self == .system, forKey: PreyConfigDevice.IsSystemDarkMode.rawValue)
        defaults.set(self == .dark, forKey: PreyConfigDevice.IsDarkMode.rawValue)
    }

    var title: String {
        switch self {
        case .system: return "System".localized
        case .light: return "Light".localized
        case .dark: return "Dark".localized
        }
    }

    /// Set it on the window: sheets and alerts don't inherit it from a screen.
    var style: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension UIColor {
    func resolved(_ scheme: ColorScheme) -> UIColor {
        resolvedColor(with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light))
    }
}

extension Font {
    static func prey(_ size: FontSize, bold: Bool = false) -> Font {
        .custom(bold ? fontTitilliumBold : fontTitilliumRegular, size: size.rawValue, relativeTo: size.textStyle)
    }
}
