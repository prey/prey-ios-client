//
//  HomeViews.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import SwiftUI

struct HomeView: View {
    @ObservedObject var model: HomeModel
    var openLegalPage: (LegalPage) -> Void = { _ in }

    var body: some View {
        ZStack {
            Color(HomePalette.background).ignoresSafeArea()
            screen
        }
        .foregroundColor(Color(HomePalette.text))
        .busy(model.busyMessage)
        .sheet(item: $model.passwordFor) { _ in
            PasswordView(model: model).preferredColorScheme(Self.chosenScheme)
        }
    }

    @ViewBuilder private var screen: some View {
        switch model.screen {
        case .start:
            IntroView(closeLabel: "Skip".localized, finish: model.showPermissions)
        case .whatsPrey:
            IntroView(closeLabel: "Close".localized, finish: model.showSignIn)
        case .permissions:
            LocationPermissionView(model: model)
        case .signIn:
            SignInView(model: model, openLegalPage: openLegalPage)
        case .activation:
            ActivationView(isProtected: model.isProtected)
        case .home:
            StatusView(model: model)
        case .rename:
            RenameView(model: model)
        }
    }

    /// Sheets don't inherit the controller's own light or dark style.
    private static var chosenScheme: ColorScheme? {
        let config = PreyConfig.sharedInstance
        return config.isSystemDarkMode ? nil : (config.isDarkMode ? .dark : .light)
    }
}

// MARK: - Screens

private struct StatusView: View {
    @ObservedObject var model: HomeModel

    var body: some View {
        ScreenColumn(spacing: Spacing.xl) {
            VStack(spacing: Spacing.xs) {
                Text("Device name".localized).font(.prey(.md)).multilineTextAlignment(.center).accessibilityHidden(true)
                if model.isMsp {
                    nameLabel.accessibilityElement(children: .ignore).accessibilityLabel(nameDescription)
                } else {
                    Button { model.open(.rename) } label: { nameLabel }
                        .accessibilityLabel(nameDescription)
                        .accessibilityHint("Change device name".localized)
                }
            }
            ProtectionStatus(isProtected: model.isProtected)
            Image("PreyShield")
                .resizable().scaledToFit().frame(width: 160, height: 160)
                .foregroundColor(Color(HomePalette.primary))
                .accessibilityHidden(true)
        }
        .safeAreaInset(edge: .bottom) {
            // The account administrator manages these devices, not the person using them.
            if !model.isMsp {
                Button { model.open(.settings) } label: {
                    Label("Settings".localized, systemImage: "gearshape.fill")
                }
                .buttonStyle(PreyButtonStyle(isSecondary: true))
                .frame(maxWidth: 480)
                .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.md)
                .frame(maxWidth: .infinity)
                .background(Color(HomePalette.background).ignoresSafeArea())
            }
        }
    }

    private var nameLabel: some View {
        HStack(spacing: Spacing.xs) {
            Text(model.deviceName).font(.prey(.md)).multilineTextAlignment(.center)
            if !model.isMsp { Image(systemName: "square.and.pencil") }
        }
        .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.xs)
        .frame(minWidth: 240, minHeight: 44)
        .background(RoundedRectangle(cornerRadius: Radius.lg).fill(Color(HomePalette.card)))
        .overlay(RoundedRectangle(cornerRadius: Radius.lg).stroke(Color(HomePalette.border)))
    }

    private var nameDescription: String {
        "Device name".localized + ": " + model.deviceName
    }
}

struct ProtectionStatus: View {
    let isProtected: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text("Current status".localized).font(.prey(.lg))
            Text(isProtected ? "protected".localized : "unprotected".localized)
                .font(.prey(.xxxl, bold: true))
                .lineLimit(1).minimumScaleFactor(0.4)
                .foregroundColor(Color(isProtected ? HomePalette.success : HomePalette.danger))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ActivationView: View {
    let isProtected: Bool

    var body: some View {
        ScreenColumn(spacing: Spacing.xl) {
            Text("All set! Device added".localized)
                .font(.prey(.xxxl, bold: true)).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Image("PreyShield")
                .resizable().scaledToFit().frame(width: 160, height: 160)
                .foregroundColor(Color(HomePalette.primary))
                .accessibilityHidden(true)
            ProtectionStatus(isProtected: isProtected)
        }
    }
}

private struct SignInView: View {
    private enum Method { case email, qrCode }
    private enum Field { case email, password }

    @ObservedObject var model: HomeModel
    let openLegalPage: (LegalPage) -> Void

    @State private var method = Method.email
    @State private var email = ""
    @State private var password = ""
    @FocusState private var focus: Field?

    var body: some View {
        ScreenColumn(spacing: Spacing.lg) {
            PreyLogo()
            Card {
                Text("Add this device to your Prey account".localized)
                    .font(.prey(.xl, bold: true)).accessibilityAddTraits(.isHeader)
                Picker("Login methods".localized, selection: $method) {
                    Text("Email".localized).tag(Method.email)
                    Text("QR code".localized).tag(Method.qrCode)
                }
                .pickerStyle(.segmented)
                if method == .email { emailForm } else { qrCode }
                Divider()
                Button("What's Prey?".localized, action: model.showWhatsPrey).buttonStyle(PreyLinkStyle())
            }
            VStack(spacing: 0) {
                ForEach(LegalPage.allCases, id: \.self) { page in
                    Button(page.title) { openLegalPage(page) }.buttonStyle(PreyLinkStyle())
                }
            }
        }
    }

    private var emailForm: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            LabeledField(label: "Email".localized) {
                TextField("", text: $email)
                    .keyboardType(.emailAddress).textContentType(.username)
                    .textInputAutocapitalization(.never).disableAutocorrection(true)
                    .focused($focus, equals: .email).submitLabel(.next)
                    .onSubmit { focus = .password }
                    .accessibilityLabel("Email".localized)
            }
            LabeledField(label: "Password".localized) {
                PasswordField(label: "Password".localized, text: $password, submitLabel: .go, submit: submit)
                    .focused($focus, equals: .password)
            }
            Button("Add device".localized, action: submit).buttonStyle(PreyButtonStyle())
        }
    }

    private var qrCode: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("On your computer, go to panel.preyproject.com/add-device/ios and scan the QR code.".localized)
            Image(systemName: "qrcode.viewfinder")
                .resizable().scaledToFit().frame(height: 120).frame(maxWidth: .infinity)
                .foregroundColor(Color(HomePalette.primary)).accessibilityHidden(true)
            Button("Scan QR code".localized, action: model.scanQRCode).buttonStyle(PreyButtonStyle())
        }
    }

    private func submit() {
        focus = nil
        model.addDevice(email: email, password: password)
    }
}

private struct RenameView: View {
    @ObservedObject var model: HomeModel
    @State private var newName = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        ScreenColumn(spacing: Spacing.lg) {
            PreyLogo()
            Card {
                Text("Change device name".localized).font(.prey(.xxl, bold: true)).accessibilityAddTraits(.isHeader)
                Text("Use this name to quickly identify your device in Prey.".localized)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Current name".localized).font(.prey(.md, bold: true))
                    Text(model.deviceName)
                }
                .accessibilityElement(children: .combine)
                LabeledField(label: "New name".localized) {
                    TextField("", text: $newName)
                        .focused($isFocused).submitLabel(.done).onSubmit(submit)
                        .accessibilityLabel("New name".localized)
                }
                ButtonPair(cancel: model.showHome, title: "Save changes".localized, action: submit)
            }
        }
    }

    private func submit() {
        isFocused = false
        model.rename(to: newName)
    }
}

private struct PasswordView: View {
    @ObservedObject var model: HomeModel
    @State private var password = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack {
            Color(HomePalette.card).ignoresSafeArea()
            ScreenColumn(spacing: Spacing.lg) {
                LabeledField(label: "Enter your password".localized) {
                    PasswordField(label: "Enter your password".localized, text: $password, submitLabel: .continue, submit: submit)
                        .focused($isFocused)
                }
                ButtonPair(cancel: { model.passwordFor = nil }, title: "Continue".localized, action: submit)
            }
        }
        .foregroundColor(Color(HomePalette.text))
        .busy(model.busyMessage)
        .halfHeight()
        // The sheet drops a focus that is set before its animation ends.
        .task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            isFocused = true
        }
    }

    private func submit() {
        model.confirmPassword(password)
    }
}

// MARK: - Components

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
        Image("PreyLogo").foregroundColor(Color(HomePalette.text)).accessibilityLabel("Prey")
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) { content }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Radius.md).fill(Color(HomePalette.card)))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).stroke(Color(HomePalette.border).opacity(0.5)))
    }
}

private struct LabeledField<Field: View>: View {
    let label: String
    @ViewBuilder let field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(label).font(.prey(.md)).accessibilityHidden(true)
            field
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: Radius.sm).fill(Color(HomePalette.field)))
                .overlay(RoundedRectangle(cornerRadius: Radius.sm).stroke(Color(HomePalette.border)))
        }
    }
}

private struct PasswordField: View {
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
            .foregroundColor(Color(HomePalette.link))
            .accessibilityLabel(isVisible ? "Hide password".localized : "Show password".localized)
        }
        .padding(.trailing, -Spacing.sm)
    }
}

/// Side by side, or stacked when the text is too large.
private struct ButtonPair: View {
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
            .foregroundColor(Color(isSecondary ? HomePalette.link : HomePalette.onPrimary))
            .padding(Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: Radius.sm).fill(Color(isSecondary ? HomePalette.card : HomePalette.primary)))
            .overlay(RoundedRectangle(cornerRadius: Radius.sm).stroke(Color(HomePalette.primary)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct PreyLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.prey(.md))
            .foregroundColor(Color(HomePalette.link))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private extension View {
    func busy(_ message: String?) -> some View {
        allowsHitTesting(message == nil).overlay {
            if let message = message {
                ZStack {
                    Color.black.opacity(0.4).ignoresSafeArea()
                    ProgressView(message)
                        .font(.prey(.md)).tint(Color(HomePalette.text)).foregroundColor(Color(HomePalette.text))
                        .padding(Spacing.lg)
                        .background(RoundedRectangle(cornerRadius: Radius.md).fill(Color(HomePalette.card)))
                }
            }
        }
    }

    @ViewBuilder func halfHeight() -> some View {
        if #available(iOS 16, *) { presentationDetents([.medium, .large]) } else { self }
    }
}
