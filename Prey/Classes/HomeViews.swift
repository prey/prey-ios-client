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
    var changeTheme: (PreyTheme) -> Void = { _ in }

    var body: some View {
        screen
            .busy(model.busyMessage)
            .brandScreen()
            .sheet(item: $model.passwordFor) { destination in
                PasswordCard(icon: .lock, title: "Confirm it's you".localized, message: destination.reason, action: "Continue".localized,
                             busyMessage: model.busyMessage, error: $model.errors[.password], cancel: { model.passwordFor = nil }, submit: model.confirmPassword)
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
            SignInView(model: model, openLegalPage: openLegalPage, changeTheme: changeTheme)
        case .activation:
            ActivationView(model: model)
        case .home:
            StatusView(model: model)
        case .rename:
            RenameView(model: model)
        }
    }
}

private extension HomeModel.Destination {
    var reason: String {
        switch self {
        case .settings: return "Enter your Prey password to open Settings.".localized
        case .rename: return "Enter your Prey password to change the name.".localized
        }
    }
}

private extension HomeModel {
    var protectionText: String {
        isProtected
            ? "If you lose this device, you'll be able to find it.".localized
            : "If you lose this device, Prey can't find it. It needs your location at all times.".localized
    }
}

// MARK: - Screens

private struct StatusView: View {
    @ObservedObject var model: HomeModel
    @Environment(\.sizeCategory) private var sizeCategory

    var body: some View {
        GeometryReader { area in
            // A landscape iPad has room for both side by side, unless the text is very large.
            if area.size.width >= 1000, area.size.width > area.size.height, !sizeCategory.isAccessibilityCategory {
                HStack(spacing: 0) {
                    status(pulse: 320).frame(maxHeight: .infinity)
                    PreyForm { details }
                }
            } else {
                PreyForm {
                    Section {
                        status(pulse: area.size.width >= 700 ? 280 : 160)
                            .listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                    details
                }
            }
        }
    }

    @ViewBuilder private var details: some View {
        PreySection(title: "What Prey needs".localized) {
            CheckRow(icon: .location, title: "Location".localized,
                     reason: model.isProtected
                         ? "Finds it even when the app is closed".localized
                         : "Use Always to find it with the app closed".localized,
                     value: locationText, isOK: model.isProtected, action: model.fixLocation)
            CheckRow(icon: .map, title: "Precise location".localized,
                     reason: "Shows the exact spot, not just the area".localized,
                     value: onOrOff(model.isLocationPrecise), isOK: model.isLocationPrecise, action: model.fixLocation)
            CheckRow(icon: .clock, title: "Background refresh".localized,
                     reason: "Lets Prey check in when you're not using it".localized,
                     value: onOrOff(model.isBackgroundRefreshOn), isOK: model.isBackgroundRefreshOn,
                     action: model.openSystemSettings)
        }
        PreySection(title: "This device".localized) {
            // The account administrator manages these devices, not the person using them.
            FormRow(icon: .phone, title: "Name".localized, value: model.deviceName,
                    action: model.isMsp ? nil : { model.open(.rename) })
            if !model.isMsp {
                FormRow(icon: .settings, title: "Settings".localized) { model.open(.settings) }
            }
        }
        if model.isProtected && !model.isMsp {
            PreySection(title: "If you lose it".localized) {
                FormRow(icon: .desktop, title: "From another phone or computer, go to panel.preyproject.com to see where it is.".localized)
                    .padding(.vertical, Spacing.xs)
            }
        }
    }

    private func onOrOff(_ isOn: Bool) -> String {
        isOn ? "On".localized : "Off".localized
    }

    private func status(pulse: CGFloat) -> some View {
        VStack(spacing: Spacing.md) {
            VStack(spacing: Spacing.xs) {
                // The pulse means Prey is watching, so it stops when the device isn't protected.
                Sonar(isActive: model.isProtected, size: pulse) { PreyMark(size: pulse * 0.44) }
                Text(model.isProtected ? "protected".localized : "unprotected".localized)
                    .font(.prey(.xxxl, bold: true)).foregroundColor(statusColor)
                    .lineLimit(1).minimumScaleFactor(0.4).fixedSize(horizontal: false, vertical: true)
                Text(model.protectionText)
                    .foregroundColor(Color(PreyPalette.text)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if !model.isProtected {
                Button("Set up location".localized, action: model.fixLocation).buttonStyle(PreyButtonStyle())
            }
        }
        .font(.prey(.md))
        .frame(maxWidth: 400)
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity)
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

private struct ActivationView: View {
    @ObservedObject var model: HomeModel

    var body: some View {
        CenteredColumn {
            Sonar(isActive: model.isProtected) { PreyMark() }
            Text((model.isProtected ? "All set! Device added" : "Device added").localized)
                .font(.prey(.xxl, bold: true)).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(model.protectionText)
                .foregroundColor(Color(PreyPalette.text)).multilineTextAlignment(.center)
        }
    }
}

private struct SignInView: View {
    private enum Method { case email, qrCode }
    @ObservedObject var model: HomeModel
    let openLegalPage: (LegalPage) -> Void
    let changeTheme: (PreyTheme) -> Void

    @State private var method = Method.email
    @State private var email = ""
    @State private var password = ""
    @FocusState private var focus: HomeModel.Field?
    @Environment(\.sizeCategory) private var sizeCategory
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        if width == .regular {
            // On iPad the form is one centered block with its button inside, unless large text needs the whole screen.
            form.frame(maxWidth: ScreenWidth.form, maxHeight: sizeCategory.isAccessibilityCategory ? .infinity : 680)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .topTrailing) { themeMenu.padding(Spacing.md) }
        } else {
            form.pinnedButton { mainButton }
        }
    }

    private var form: some View {
        PreyForm {
            Section {} header: {
                // In the header, because iOS 26 clips a row's corners and would cut the tabs' baseline.
                VStack(spacing: Spacing.md) {
                    PreyLogo()
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(alignment: .trailing) { if width != .regular { themeMenu } }
                    Text("Let's add this device to Prey".localized)
                        .font(.prey(.xxl, bold: true)).foregroundColor(Color(PreyPalette.text))
                        .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                    PreyTabs(label: "Login methods".localized, selection: $method,
                             tabs: [(.email, "Email".localized), (.qrCode, "QR code".localized)])
                }
                .textCase(nil)
                .frame(maxWidth: .infinity)
                .listRowInsets(EdgeInsets())
            }
            if method == .email { emailFields } else { qrSteps }
            if width == .regular {
                Section { mainButton.listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }
            }
            PreySection {
                FormRow(icon: .help, title: "Get to know Prey".localized, action: model.showWhatsPrey)
            }
            Section { legalLinks.listRowBackground(Color.clear).listRowInsets(EdgeInsets()) }
        }
    }

    /// In the top corner, like other settings people may want before logging in.
    private var themeMenu: some View {
        ThemeMenu(changeTheme: changeTheme) { theme in
            IconView(.theme, size: 22, isFixed: true)
                .foregroundColor(Color(PreyPalette.link))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .accessibilityElement()
                .accessibilityLabel("Theme".localized)
                .accessibilityValue(theme.title)
        }
    }

    @ViewBuilder private var mainButton: some View {
        if method == .email {
            Button("Add device".localized, action: submit).buttonStyle(PreyButtonStyle())
        } else {
            Button("Scan QR code".localized, action: model.scanQRCode).buttonStyle(PreyButtonStyle())
        }
    }

    private var emailFields: some View {
        PreySection {
            VStack(spacing: Spacing.md) {
                LabeledField(label: "Email".localized, error: model.errors[.email]) {
                    TextField("", text: $email)
                        .keyboardType(.emailAddress).textContentType(.username)
                        .textInputAutocapitalization(.never).disableAutocorrection(true)
                        .focused($focus, equals: .email).submitLabel(.next)
                        .onSubmit { focus = .password }
                        .onChange(of: email) { _ in model.errors[.email] = nil }
                        .accessibilityLabel("Email".localized)
                }
                LabeledField(label: "Password".localized, error: model.errors[.password]) {
                    PasswordField(label: "Password".localized, text: $password, submitLabel: .go, submit: submit)
                        .focused($focus, equals: .password)
                        .onChange(of: password) { _ in model.errors[.password] = nil }
                }
            }
            .padding(.vertical, Spacing.xs)
        }
    }

    private var qrSteps: some View {
        PreySection {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Text("1. " + "Open panel.preyproject.com/add-device/ios on your computer".localized)
                Text("2. " + "Use this device to scan the QR code on that page".localized)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Spacing.xs)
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
        model.addDevice(email: email, password: password)
        focus = [.email, .password].first { model.errors[$0] != nil }
    }
}

private struct RenameView: View {
    @ObservedObject var model: HomeModel
    @State private var name: String
    @FocusState private var isFocused: Bool

    init(model: HomeModel) {
        self.model = model
        _name = State(initialValue: model.deviceName)
    }

    var body: some View {
        VStack(spacing: 0) {
            EditBar(title: "Device name".localized, cancel: model.showHome, save: submit)
            PreyForm {
                Section {
                    LabeledField(error: model.errors[.name]) {
                        HStack(spacing: 0) {
                            TextField("", text: $name)
                                .focused($isFocused).submitLabel(.done).onSubmit(submit)
                                .onChange(of: name) { _ in model.errors[.name] = nil }
                                .accessibilityLabel("Device name".localized)
                            if !name.isEmpty, model.errors[.name] == nil {
                                Button { name = "" } label: {
                                    IconView(.close).frame(width: 44, height: 44)
                                }
                                .buttonStyle(.plain).foregroundColor(Color(PreyPalette.link))
                                .accessibilityLabel("Clear text".localized)
                                .padding(.trailing, -Spacing.sm)
                            }
                        }
                    }
                    .padding(.vertical, Spacing.xs)
                    .cardRow()
                } footer: {
                    Text("Use this name to quickly identify your device in Prey.".localized)
                        .font(.prey(.md)).foregroundColor(Color(PreyPalette.text))
                }
            }
        }
        .onAppear { isFocused = true }
    }

    private func submit() {
        model.rename(to: name)
        isFocused = model.errors[.name] != nil
    }
}
