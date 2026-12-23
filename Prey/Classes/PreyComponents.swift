//
//  PreyComponents.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import SwiftUI

// Shared by Home, the onboarding and Settings, so they look like one app.

// MARK: - Forms

/// The system's grouped form with Prey's colors.
struct PreyForm<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Form { content }
            .font(.prey(.md))
            .foregroundColor(Color(PreyPalette.text))
            .clearFormBackground()
            .compactSections()
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .background(Color(PreyPalette.background).ignoresSafeArea())
    }
}

struct PreySection<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        Section {
            content.listRowBackground(Color(PreyPalette.card))
        } header: {
            if let title = title {
                Text(title).font(.prey(.md, bold: true)).foregroundColor(Color(PreyPalette.secondaryText)).textCase(nil)
            }
        }
    }
}

struct FormRow: View {
    @Environment(\.sizeCategory) private var sizeCategory
    let icon: String
    let title: String
    var value = ""
    var isDestructive = false
    var action: (() -> Void)?

    var body: some View {
        if let action = action {
            Button(action: action) {
                HStack(spacing: Spacing.xs) {
                    label
                    if !isDestructive {
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold)).foregroundColor(Color(PreyPalette.border))
                            .accessibilityHidden(true)
                    }
                }
            }
        } else {
            label
        }
    }

    private var label: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: icon)
                .frame(minWidth: 28).foregroundColor(Color(isDestructive ? PreyPalette.danger : PreyPalette.link))
                .accessibilityHidden(true)
            if sizeCategory.isAccessibilityCategory {
                VStack(alignment: .leading, spacing: Spacing.xxs) { texts }
            } else {
                texts
            }
            if value.isEmpty || sizeCategory.isAccessibilityCategory { Spacer(minLength: 0) }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var texts: some View {
        Text(title).foregroundColor(Color(isDestructive ? PreyPalette.danger : PreyPalette.text))
        if !value.isEmpty {
            if !sizeCategory.isAccessibilityCategory { Spacer(minLength: Spacing.xs) }
            Text(value).foregroundColor(Color(PreyPalette.secondaryText)).multilineTextAlignment(.trailing)
        }
    }
}

/// The label stays visible while typing, unlike a placeholder.
struct FormField<Field: View>: View {
    let label: String
    @ViewBuilder let field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).foregroundColor(Color(PreyPalette.secondaryText)).accessibilityHidden(true)
            field.frame(minHeight: 32)
        }
        .padding(.vertical, Spacing.xxs)
    }
}

// MARK: - Layout

/// Readable width on iPad, and scrolls when the text or the keyboard needs it.
struct ScreenColumn<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: spacing) { content }
                .font(.prey(.md))
                .frame(maxWidth: 480)
                .padding(Spacing.lg)
                .frame(maxWidth: .infinity)
        }
    }
}

struct PreyLogo: View {
    var body: some View {
        Image("PreyLogo").foregroundColor(Color(PreyPalette.text)).accessibilityLabel("Prey")
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) { content }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.md).fill(Color(PreyPalette.card)))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).stroke(Color(PreyPalette.border).opacity(0.5)))
    }
}

struct LabeledField<Field: View>: View {
    let label: String
    @ViewBuilder let field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(label).font(.prey(.md)).accessibilityHidden(true)
            field
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: Radius.sm).fill(Color(PreyPalette.field)))
                .overlay(RoundedRectangle(cornerRadius: Radius.sm).stroke(Color(PreyPalette.border)))
        }
    }
}

struct PasswordField: View {
    let label: String
    @Binding var text: String
    let submitLabel: SubmitLabel
    let submit: () -> Void
    @State private var isVisible = false

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if isVisible { TextField("", text: $text) } else { SecureField("", text: $text) }
            }
            .textContentType(.password).textInputAutocapitalization(.never).disableAutocorrection(true)
            .submitLabel(submitLabel).onSubmit(submit)
            .accessibilityLabel(label)
            Button { isVisible.toggle() } label: {
                Image(systemName: isVisible ? "eye.slash" : "eye").frame(width: 44, height: 44)
            }
            .foregroundColor(Color(PreyPalette.link))
            .accessibilityLabel(isVisible ? "Hide password".localized : "Show password".localized)
        }
        .padding(.trailing, -Spacing.sm)
    }
}

/// Side by side, or stacked when the text is too large.
struct ButtonPair: View {
    @Environment(\.sizeCategory) private var sizeCategory
    let cancel: () -> Void
    let title: String
    let action: () -> Void

    var body: some View {
        if sizeCategory.isAccessibilityCategory {
            VStack(spacing: Spacing.xs) { primary; secondary }
        } else {
            HStack(spacing: Spacing.xs) { secondary; primary }
        }
    }

    private var primary: some View {
        Button(title, action: action).buttonStyle(PreyButtonStyle())
    }

    private var secondary: some View {
        Button("Cancel".localized, action: cancel).buttonStyle(PreyButtonStyle(isSecondary: true))
    }
}

// MARK: - Style

struct PreyButtonStyle: ButtonStyle {
    var isSecondary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.prey(.md, bold: true))
            .multilineTextAlignment(.center)
            .foregroundColor(Color(isSecondary ? PreyPalette.link : PreyPalette.onPrimary))
            .padding(Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: Radius.sm).fill(Color(isSecondary ? PreyPalette.card : PreyPalette.primary)))
            .overlay(RoundedRectangle(cornerRadius: Radius.sm).stroke(Color(PreyPalette.primary)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct PreyLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.prey(.md))
            .foregroundColor(Color(PreyPalette.link))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension View {
    func busy(_ message: String?) -> some View {
        allowsHitTesting(message == nil).overlay {
            if let message = message {
                ZStack {
                    Color.black.opacity(0.4).ignoresSafeArea()
                    ProgressView(message)
                        .font(.prey(.md)).tint(Color(PreyPalette.text)).foregroundColor(Color(PreyPalette.text))
                        .padding(Spacing.lg)
                        .background(RoundedRectangle(cornerRadius: Radius.md).fill(Color(PreyPalette.card)))
                }
            }
        }
    }

    /// Keeps the main action in reach at the bottom, above the keyboard.
    func pinnedButton<Content: View>(@ViewBuilder _ button: () -> Content) -> some View {
        safeAreaInset(edge: .bottom) {
            button()
                .frame(maxWidth: 600)
                .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
                .frame(maxWidth: .infinity)
                .background(Color(PreyPalette.background).ignoresSafeArea())
        }
    }

    /// iOS 15 has no modifier for this; `configNavigationBar` clears it there.
    @ViewBuilder func clearFormBackground() -> some View {
        if #available(iOS 16, *) { scrollContentBackground(.hidden) } else { self }
    }

    @ViewBuilder func compactSections() -> some View {
        if #available(iOS 17, *) { listSectionSpacing(Spacing.md) } else { self }
    }

    @ViewBuilder func halfHeight() -> some View {
        if #available(iOS 16, *) { presentationDetents([.medium, .large]) } else { self }
    }
}
