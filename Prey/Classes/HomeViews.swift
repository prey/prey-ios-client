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
            Color(PreyPalette.background).ignoresSafeArea()
            screen
        }
        .foregroundColor(Color(PreyPalette.text))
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
        PreyForm {
            Section { statusCard.listRowBackground(Color(PreyPalette.card)) } header: {
                PreyLogo().frame(maxWidth: .infinity).padding(.vertical, Spacing.md)
            }
            PreySection {
                // The account administrator manages these devices, not the person using them.
                FormRow(icon: "iphone", title: "Name".localized, value: model.deviceName,
                        action: model.isMsp ? nil : { model.open(.rename) })
                FormRow(icon: "location", title: "Location".localized, value: locationText, action: model.fixLocation)
                if !model.isMsp {
                    FormRow(icon: "gearshape", title: "Settings".localized) { model.open(.settings) }
                }
            }
        }
    }

    private var statusCard: some View {
        VStack(spacing: Spacing.md) {
            VStack(spacing: Spacing.xs) {
                Image(systemName: model.isProtected ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .font(.system(size: 80)).foregroundColor(statusColor).accessibilityHidden(true)
                Text(model.isProtected ? "protected".localized : "unprotected".localized)
                    .font(.prey(.xxxl, bold: true)).foregroundColor(statusColor)
                    .lineLimit(1).minimumScaleFactor(0.4)
                Text(model.isProtected
                    ? "If you lose this device, you'll be able to find it.".localized
                    : "If you lose this device, Prey can't find it. It needs your location at all times.".localized)
                    .foregroundColor(Color(PreyPalette.secondaryText)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if !model.isProtected {
                Button("Turn on location".localized, action: model.fixLocation).buttonStyle(PreyButtonStyle())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.md)
    }

    private var statusColor: Color {
        Color(model.isProtected ? PreyPalette.success : PreyPalette.danger)
    }

    private var locationText: String {
        switch model.locationAccess {
        case .always: return "Always".localized
        case .whileUsing: return "While using the app".localized
        case .off: return "Off".localized
        case .notAsked: return "Not set up".localized
        }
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
                .foregroundColor(Color(isProtected ? PreyPalette.success : PreyPalette.danger))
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
                .foregroundColor(Color(PreyPalette.primary))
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
    @Environment(\.sizeCategory) private var sizeCategory

    var body: some View {
        PreyForm {
            Section {
                Picker("Login methods".localized, selection: $method) {
                    Text("Email".localized).tag(Method.email)
                    Text("QR code".localized).tag(Method.qrCode)
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            } header: {
                VStack(spacing: Spacing.md) {
                    PreyLogo()
                    Text("Add this device to your Prey account".localized)
                        .font(.prey(.xxl, bold: true)).foregroundColor(Color(PreyPalette.text))
                        .multilineTextAlignment(.center).textCase(nil).accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity).padding(.bottom, Spacing.md)
            }
            if method == .email { emailFields } else { qrSteps }
            PreySection {
                FormRow(icon: "questionmark.circle", title: "What's Prey?".localized, action: model.showWhatsPrey)
            }
            Section { legalLinks.listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }
        }
        .pinnedButton {
            if method == .email {
                Button("Add device".localized, action: submit).buttonStyle(PreyButtonStyle())
            } else {
                Button("Scan QR code".localized, action: model.scanQRCode).buttonStyle(PreyButtonStyle())
            }
        }
    }

    private var emailFields: some View {
        PreySection {
            FormField(label: "Email".localized) {
                TextField("", text: $email)
                    .keyboardType(.emailAddress).textContentType(.username)
                    .textInputAutocapitalization(.never).disableAutocorrection(true)
                    .focused($focus, equals: .email).submitLabel(.next)
                    .onSubmit { focus = .password }
                    .accessibilityLabel("Email".localized)
            }
            FormField(label: "Password".localized) {
                PasswordField(label: "Password".localized, text: $password, submitLabel: .go, submit: submit)
                    .focused($focus, equals: .password)
            }
        }
    }

    private var qrSteps: some View {
        PreySection {
            FormRow(icon: "desktopcomputer", title: "On your computer, go to panel.preyproject.com/add-device/ios".localized)
            FormRow(icon: "qrcode.viewfinder", title: "Scan the QR code you see there".localized)
        }
    }

    @ViewBuilder private var legalLinks: some View {
        if sizeCategory.isAccessibilityCategory {
            VStack(spacing: 0) { links }.frame(maxWidth: .infinity)
        } else {
            HStack(spacing: Spacing.lg) { links }.frame(maxWidth: .infinity)
        }
    }

    private var links: some View {
        ForEach(LegalPage.allCases, id: \.self) { page in
            Button(page.shortTitle) { openLegalPage(page) }
                .buttonStyle(PreyLinkStyle()).accessibilityLabel(page.title)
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
            Color(PreyPalette.card).ignoresSafeArea()
            ScreenColumn(spacing: Spacing.lg) {
                LabeledField(label: "Enter your password".localized) {
                    PasswordField(label: "Enter your password".localized, text: $password, submitLabel: .continue, submit: submit)
                        .focused($isFocused)
                }
                ButtonPair(cancel: { model.passwordFor = nil }, title: "Continue".localized, action: submit)
            }
        }
        .foregroundColor(Color(PreyPalette.text))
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
