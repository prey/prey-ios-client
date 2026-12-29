//
//  OnboardingViews.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import SwiftUI

/// The five slides shown on the first launch and from "Get to know Prey".
struct IntroView: View {
    private static let slides = [
        ("Lost devices put your data at risk".localized,
         "Phones and computers go missing, along with what's on them. Prey helps you keep track of them from one place.".localized),
        ("See where your devices are".localized,
         "If you don't know where you left one, check its last known location on a map from any browser.".localized),
        ("Act fast if a device goes missing".localized,
         "From another phone or computer, log in to Prey, mark the device as missing, and start looking for it.".localized),
        ("Know who has each device".localized,
         "It's easy to lose track of what you lend. With some Prey plans, you can record who has each device and until when.".localized),
        ("Know what happened and when".localized,
         "When someone asks what happened with a device, skip the guesswork and check its recent activity in Prey.".localized)
    ]

    let closeLabel: String
    let finish: () -> Void
    @State private var current = 0
    @Environment(\.sizeCategory) private var sizeCategory
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        VStack(spacing: Spacing.md) {
            ZStack {
                // On the smallest screens, large text makes the button reach a centered logo.
                PreyLogo().frame(maxWidth: .infinity, alignment: ScreenWidth.screen < 375 && sizeCategory > .extraLarge ? .leading : .center)
                if !isWide { closeButton.frame(maxWidth: .infinity, alignment: .trailing) }
            }
            .padding(.horizontal, Spacing.lg).padding(.top, Spacing.xs)
            dots
            TabView(selection: $current) {
                ForEach(Self.slides.indices, id: \.self) { index in
                    slide(index).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            Button(current == 0 ? "See how Prey helps".localized : "Continue".localized, action: next)
                .buttonStyle(PreyButtonStyle())
                .frame(maxWidth: ScreenWidth.column)
                .padding(.horizontal, Spacing.md).padding(.bottom, Spacing.sm)
        }
        // On iPad the slide is one centered block, unless large text needs the whole screen.
        .frame(maxHeight: isWide && !sizeCategory.isAccessibilityCategory ? (sizeCategory > .extraLarge ? 760 : 640) : .infinity)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            if isWide { closeButton.padding(.horizontal, Spacing.lg).padding(.top, Spacing.xs) }
        }
    }

    private var isWide: Bool { width == .regular }

    private var closeButton: some View {
        Button(closeLabel, action: finish).buttonStyle(PreyLinkStyle())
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
            VStack(spacing: Spacing.xs) {
                Text(Self.slides[index].0).font(.prey(.xxl, bold: true)).accessibilityAddTraits(.isHeader)
                Text(Self.slides[index].1).foregroundColor(Color(PreyPalette.text))
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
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
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        if model.isLocationDenied { denied } else { request }
    }

    // App Review 5.1.1: one neutral button before the system prompt, no way to skip it.
    private var request: some View {
        ActionColumn {
            Sonar(size: 128) { IconView(.location, size: 48, isFixed: true).foregroundColor(Color(PreyPalette.primary)) }
            title("Allow access to your location".localized)
            message("Prey needs your location, even in the background, to protect this device. This allows:".localized)
            VStack(alignment: .leading, spacing: Spacing.md) {
                benefit(.map, "Real-time tracking".localized)
                benefit(.document, "Location in missing reports".localized)
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            steps.multilineTextAlignment(.center)
        } actions: {
            Button("Continue".localized, action: model.requestLocation).buttonStyle(PreyButtonStyle())
        }
    }

    private var denied: some View {
        ActionColumn {
            IconBadge(icon: .warning).foregroundColor(Color(PreyPalette.warning))
            title("Prey can't protect this device without its location".localized)
            message("If it's lost, you won't be able to find it. To turn on location, open Settings, tap Location, and choose Always.".localized)
            // Two pinned buttons would hide the explanation with very large text.
            if !canPinBoth { skipButton }
        } actions: {
            VStack(spacing: Spacing.xs) {
                Button("Open Settings".localized) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(PreyButtonStyle())
                if canPinBoth { skipButton }
            }
        }
    }

    private var canPinBoth: Bool { width == .regular || !sizeCategory.isAccessibilityCategory }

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
        Text(text).foregroundColor(Color(PreyPalette.text)).multilineTextAlignment(.center)
    }

    private func benefit(_ icon: PreyIcon, _ text: String) -> some View {
        HStack(spacing: Spacing.sm) {
            IconView(icon).foregroundColor(Color(PreyPalette.link))
            Text(text)
        }
    }
}
