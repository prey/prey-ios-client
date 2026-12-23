//
//  OnboardingViews.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import SwiftUI

/// The five slides shown on the first launch and from "What's Prey?".
struct IntroView: View {
    private static let slides = [
        ("Mobile device safety is essential to data security".localized,
         "Prey helps organizations unify asset management, data protection, and regulatory compliance from a single dashboard.".localized),
        ("Always-on, 24/7 device tracking".localized,
         "Keep daily tabs with geofences and review overall device movements to detect trends and ensure safe use across your company's fleet.".localized),
        ("Quick response to security events".localized,
         "Protect data and prevent unauthorized access from your remote panel; lock or wipe devices and take immediate action, including suspicious activity detection.".localized),
        ("Simplify device operations across your organization".localized,
         "Automate device actions, create and manage smart device loans and assignments and keep track of users and permissions across your teams and departments.".localized),
        ("Audit-ready logs".localized,
         "Take control with traceable data, automatic logs and customizable roles and users. Face audits with facts and stay compliant.".localized)
    ]

    let closeLabel: String
    let finish: () -> Void
    @State private var current = 0
    @Environment(\.sizeCategory) private var sizeCategory

    var body: some View {
        VStack(spacing: Spacing.md) {
            ZStack {
                PreyLogo()
                Button(closeLabel, action: finish).buttonStyle(PreyLinkStyle()).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, Spacing.lg).padding(.top, Spacing.xs)
            dots
            TabView(selection: $current) {
                ForEach(Self.slides.indices, id: \.self) { index in
                    slide(index).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            Button(current == 0 ? "Explore Prey’s potential".localized : "Continue".localized, action: next)
                .buttonStyle(PreyButtonStyle())
                .frame(maxWidth: 600)
                .padding(.horizontal, Spacing.md).padding(.bottom, Spacing.sm)
        }
    }

    private var dots: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(Self.slides.indices, id: \.self) { index in
                Capsule()
                    .fill(Color(index == current ? PreyPalette.primary : PreyPalette.border))
                    .frame(width: index == current ? 24 : 8, height: 8)
            }
        }
        .accessibilityHidden(true)
    }

    private func slide(_ index: Int) -> some View {
        ScreenColumn(spacing: Spacing.md) {
            // With very large text, the picture would push the words off the screen.
            if !sizeCategory.isAccessibilityCategory {
                Image("Onboarding\(index + 1)")
                    .frame(width: 270, height: 270)
                    .background(Rings())
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(Self.slides[index].0).font(.prey(.xl, bold: true)).accessibilityAddTraits(.isHeader)
                Text(Self.slides[index].1).foregroundColor(Color(PreyPalette.secondaryText))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func next() {
        guard current < Self.slides.count - 1 else { return finish() }
        withAnimation { current += 1 }
    }
}

private struct Rings: View {
    var body: some View {
        ZStack {
            Circle().stroke(style: StrokeStyle(lineWidth: 5, dash: [170, 40]))
            Circle().stroke(lineWidth: 1).padding(Spacing.sm)
            Circle().stroke(style: StrokeStyle(lineWidth: 3, dash: [6, 5])).padding(38)
        }
        .foregroundColor(Color(PreyPalette.border).opacity(0.5))
    }
}

struct LocationPermissionView: View {
    @ObservedObject var model: HomeModel
    @Environment(\.sizeCategory) private var sizeCategory

    var body: some View {
        if model.isLocationDenied { denied } else { request }
    }

    // App Review 5.1.1: one neutral button before the system prompt, no way to skip it.
    private var request: some View {
        CenteredColumn {
            Sonar(size: 128) { IconView(.location, size: 48, isFixed: true).foregroundColor(Color(PreyPalette.primary)) }
            title("Allow access to your location".localized)
            message("Prey needs your location, even in the background, to protect this device. This allows:".localized)
            VStack(alignment: .leading, spacing: Spacing.md) {
                benefit(.map, "Real-time tracking".localized)
                benefit(.notifications, "Instant notifications".localized)
                benefit(.geofences, "Geofence alerts and actions".localized)
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.md).fill(Color(PreyPalette.card)))
            steps.multilineTextAlignment(.center)
        }
        .pinnedButton {
            Button("Continue".localized, action: model.requestLocation).buttonStyle(PreyButtonStyle())
        }
    }

    private var denied: some View {
        CenteredColumn {
            IconView(.warning, size: 72, isFixed: true).foregroundColor(Color(PreyPalette.danger))
            title("Prey can't protect this device without its location".localized)
            message("If it's lost, you won't be able to find it. To turn on location, open Settings, tap Location, and choose Always.".localized)
            // Two pinned buttons would hide the explanation with very large text.
            if sizeCategory.isAccessibilityCategory { skipButton }
        }
        .pinnedButton {
            VStack(spacing: Spacing.xs) {
                Button("Open Settings".localized) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(PreyButtonStyle())
                if !sizeCategory.isAccessibilityCategory { skipButton }
            }
        }
    }

    private var skipButton: some View {
        Button("Continue without location".localized, action: model.showSignIn).buttonStyle(PreyButtonStyle(isSecondary: true))
    }

    /// The font has no bold trait SwiftUI can find, so Markdown alone wouldn't show it.
    private var steps: Text {
        "First choose *Allow While Using App*. We'll ask for *Always* access later.".localized
            .components(separatedBy: "*").enumerated()
            .reduce(Text("")) { $0 + Text($1.element).font(.prey(.md, bold: $1.offset % 2 == 1)) }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.prey(.xxl, bold: true)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
    }

    private func message(_ text: String) -> some View {
        Text(text).foregroundColor(Color(PreyPalette.secondaryText)).multilineTextAlignment(.center)
    }

    private func benefit(_ icon: PreyIcon, _ text: String) -> some View {
        HStack(spacing: Spacing.sm) {
            IconView(icon).foregroundColor(Color(PreyPalette.link))
            Text(text)
        }
    }
}
