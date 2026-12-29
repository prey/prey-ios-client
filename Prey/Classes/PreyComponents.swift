//
//  PreyComponents.swift
//  Prey
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import SwiftUI

// Shared by Home, the onboarding and Settings, so they look like one app.

// MARK: - Icons

/// Icons from the Prey Design System: https://storybook.preyhq.com/components/Icon
enum PreyIcon: String, CaseIterable {
    case billing, check, clock, close, delete, desktop, help, hide, information, location, map
    case phone, protection, right, settings, show, success, update, warning
    case lock = "remote-lock"
    // The design system has none for these, so they are Apple's.
    case document = "doc.text.fill"
    case qrCode = "qrcode.viewfinder"
    case faceID = "faceid"
    case touchID = "touchid"
    case theme = "circle.lefthalf.filled"
    case choose = "chevron.up.chevron.down"

    private var isApple: Bool { [.document, .qrCode, .faceID, .touchID, .theme, .choose].contains(self) }

    var image: UIImage? {
        isApple ? UIImage(systemName: rawValue)?.withRenderingMode(.alwaysTemplate) : UIImage(named: "Icons/" + rawValue)
    }

    /// By name, because an `Image` made from a `UIImage` is blurry when it's enlarged.
    var view: Image {
        isApple ? Image(systemName: rawValue) : Image("Icons/" + rawValue)
    }
}

/// Grows with the text next to it, unless `isFixed`. Decorative: the text already says it.
struct IconView: View {
    let icon: PreyIcon
    let size: CGFloat
    let isFixed: Bool
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    init(_ icon: PreyIcon, size: CGFloat = 18, isFixed: Bool = false) {
        self.icon = icon
        self.size = size
        self.isFixed = isFixed
    }

    var body: some View {
        let side = isFixed ? size : size * scale
        icon.view.resizable().scaledToFit().frame(width: side, height: side).accessibilityHidden(true)
    }
}

// MARK: - Brand

/// The faint grid behind every Prey screen.
struct PreyBackground: View {
    var body: some View {
        GeometryReader { area in
            Path { path in
                for x in stride(from: 0, through: area.size.width, by: 20) {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: area.size.height))
                }
                for y in stride(from: 0, through: area.size.height, by: 20) {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: area.size.width, y: y))
                }
            }
            .stroke(Color(PreyPalette.primary.resolved(.dark)).opacity(0.12), lineWidth: 1)
        }
        .background(Color(PreyPalette.background))
        .accessibilityHidden(true)
    }
}

/// One sonar ring: it appears, grows and fades out.
struct SonarRing: Equatable {
    static let count = 3
    static let duration: TimeInterval = 3
    let scale: CGFloat
    let opacity: Double

    init(index: Int, time: TimeInterval) {
        let start = Self.duration * Double(index) / Double(Self.count)
        let progress = (time + start).truncatingRemainder(dividingBy: Self.duration) / Self.duration
        scale = 0.5 + 0.5 * progress
        opacity = 0.6 * (progress < 0.3 ? progress / 0.3 : (1 - progress) / 0.7)
    }
}

/// Sonar rings behind the content. They stand still with Reduce Motion, and are gone when `isActive` is false.
struct Sonar<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isActive = true
    var size: CGFloat = 200
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            if isActive {
                // Driven by the clock: a repeating animation can stay frozen after coming back to the screen.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
                    let time = reduceMotion ? 0.6 : timeline.date.timeIntervalSinceReferenceDate
                    ZStack {
                        ForEach(0..<SonarRing.count, id: \.self) { index in
                            let ring = SonarRing(index: index, time: time)
                            Circle().fill(Color(PreyPalette.primary).opacity(0.12))
                                .overlay(Circle().stroke(Color(PreyPalette.primary), lineWidth: 2))
                                .scaleEffect(ring.scale).opacity(ring.opacity)
                        }
                    }
                }
                .accessibilityHidden(true)
            }
            content
        }
        .frame(width: size, height: isActive ? size : size * 0.56)
    }
}

/// An icon inside still rings, for screens where nothing is being watched.
struct IconBadge: View {
    let icon: PreyIcon

    var body: some View {
        IconView(icon, size: 24, isFixed: true)
            .frame(width: 56, height: 56)
            .background(Circle().fill(Color(PreyPalette.primary).opacity(0.2)))
            .overlay(Circle().stroke(Color(PreyPalette.primary), lineWidth: 1))
            .padding(Spacing.xs)
            .overlay(Circle().stroke(Color(PreyPalette.primary).opacity(0.4), lineWidth: 1))
    }
}

struct PreyMark: View {
    var size: CGFloat = 88

    var body: some View {
        Image("PreyMark").resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
    }
}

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
    }
}

struct PreySection<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        Section {
            content.cardRow()
        } header: {
            if let title = title {
                Text(title).font(.prey(.md, bold: true)).foregroundColor(Color(PreyPalette.text)).textCase(nil)
            }
        }
    }
}

struct FormRow: View {
    @Environment(\.stacksText) private var stacksText
    let icon: PreyIcon
    let title: String
    var value = ""
    var isDestructive = false
    var opensScreen = true
    var action: (() -> Void)?

    var body: some View {
        if let action = action {
            Button(action: action) {
                HStack(spacing: Spacing.xs) {
                    label
                    if opensScreen, !isDestructive {
                        IconView(.right, size: 12).foregroundColor(Color(PreyPalette.border))
                    }
                }
            }
        } else {
            label
        }
    }

    private var label: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            IconView(icon).foregroundColor(Color(isDestructive ? PreyPalette.danger : PreyPalette.link))
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if stacksText {
                    heading
                    valueText
                } else {
                    HStack(alignment: .top, spacing: Spacing.xs) {
                        heading
                        Spacer(minLength: 0)
                        valueText.multilineTextAlignment(.trailing)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private var heading: some View {
        Text(title).font(.prey(.md))
            .foregroundColor(Color(isDestructive ? PreyPalette.danger : PreyPalette.text))
    }

    @ViewBuilder private var valueText: some View {
        if !value.isEmpty { Text(value).foregroundColor(Color(PreyPalette.text)) }
    }
}

/// System, Light or Dark: a row in Settings, an icon on the login screen.
struct ThemeMenu<Label: View>: View {
    let changeTheme: (PreyTheme) -> Void
    @ViewBuilder let label: (PreyTheme) -> Label
    @State private var theme = PreyConfig.sharedInstance.theme

    var body: some View {
        Menu {
            Picker("Theme".localized, selection: $theme) {
                ForEach(PreyTheme.allCases, id: \.self) { Text($0.title) }
            }
        } label: {
            label(theme)
        }
        .onChange(of: theme) { changeTheme($0) }
    }
}

/// Something Prey needs from the phone: what it's for, and whether it's on.
struct CheckRow: View {
    @Environment(\.stacksText) private var stacksText
    let icon: PreyIcon
    let title: String
    let reason: String
    let value: String
    let isOK: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Spacing.sm) {
                IconView(icon).foregroundColor(Color(PreyPalette.link)).padding(.top, 3)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    if stacksText {
                        heading
                        status
                    } else {
                        HStack(alignment: .top, spacing: Spacing.xs) {
                            heading
                            Spacer(minLength: 0)
                            status
                        }
                    }
                    Text(reason).foregroundColor(Color(PreyPalette.text))
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, Spacing.xs)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value), \(isOK ? "Correct".localized : "Needs attention".localized)")
        .accessibilityHint(reason)
        .accessibilityAddTraits(.isButton)
    }

    private var heading: some View {
        Text(title).font(.prey(.md, bold: true)).foregroundColor(Color(PreyPalette.text))
    }

    private var status: some View {
        HStack(alignment: .top, spacing: Spacing.xs) {
            Text(value).foregroundColor(Color(PreyPalette.text))
            IconView(isOK ? .success : .warning)
                .foregroundColor(Color(isOK ? PreyPalette.success : PreyPalette.warning)).padding(.top, 3)
        }
    }
}

// MARK: - Layout

enum ScreenWidth {
    static let column: CGFloat = 480
    /// The system puts 20 points on each side of a form's cards.
    static let form = column + 40
    static var screen = UIScreen.main.bounds.width

    /// Two texts side by side don't fit: words would break in the middle.
    /// Below 375 are the first iPhone SE and small iPhones with Display Zoom on; below 500, every iPhone.
    static func stacksText(_ size: ContentSizeCategory, screen: CGFloat = screen) -> Bool {
        size.isAccessibilityCategory || screen < (size > .extraLarge ? 500 : 375)
    }
}

extension EnvironmentValues {
    var stacksText: Bool { ScreenWidth.stacksText(sizeCategory) }
}

/// Readable width on iPad, and scrolls when the text or the keyboard needs it.
struct ScreenColumn<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: spacing) { content }
                .font(.prey(.md))
                .frame(maxWidth: ScreenWidth.column)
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

/// Centered on the screen, and scrolls when it doesn't fit.
struct CenteredColumn<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                VStack(spacing: Spacing.md) { content }
                    .font(.prey(.md))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: ScreenWidth.column)
                    .padding(Spacing.lg)
                    .frame(maxWidth: .infinity, minHeight: screen.size.height)
            }
        }
    }
}

/// A `CenteredColumn` with its main action: at the bottom on iPhone, and under the content on iPad,
/// where the bottom edge is too far from it.
struct ActionColumn<Content: View, Actions: View>: View {
    @Environment(\.horizontalSizeClass) private var width
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        if width == .regular {
            CenteredColumn {
                content
                actions.padding(.top, Spacing.md)
            }
        } else {
            CenteredColumn { content }.pinnedButton { actions }
        }
    }
}

/// Cancel and Save on top, like the system's edit screens.
struct EditBar: View {
    @Environment(\.stacksText) private var stacksText
    let title: String
    let cancel: () -> Void
    let save: () -> Void

    var body: some View {
        VStack(spacing: Spacing.xs) {
            ZStack {
                HStack {
                    Button("Cancel".localized, action: cancel)
                    Spacer()
                    Button("Save".localized, action: save).font(.prey(.md, bold: true))
                }
                .font(.prey(.md)).foregroundColor(Color(PreyPalette.link))
                .frame(minHeight: 44)
                if !stacksText { heading }
            }
            if stacksText { heading }
        }
        .padding(.horizontal, Spacing.md)
    }

    private var heading: some View {
        Text(title).font(.prey(.lg, bold: true)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
    }
}

/// The label stays visible while typing, unlike a placeholder.
struct LabeledField<Field: View>: View {
    var label: String?
    let error: String?
    @ViewBuilder let field: Field

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            if let label = label { Text(label).font(.prey(.md)).accessibilityHidden(true) }
            HStack(spacing: Spacing.xs) {
                field.accessibilityHint(error ?? "")
                if error != nil { IconView(.close).foregroundColor(Color(PreyPalette.danger)) }
            }
            .padding(.horizontal, Spacing.md)
            .frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: Radius.sm).fill(Color(PreyPalette.field)))
            .overlay(RoundedRectangle(cornerRadius: Radius.sm).stroke(Color(error == nil ? PreyPalette.border : PreyPalette.danger)))
            if let error = error {
                Text(error).font(.prey(.md)).foregroundColor(Color(PreyPalette.danger)).fixedSize(horizontal: false, vertical: true)
            }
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
                IconView(isVisible ? .hide : .show).frame(width: 44, height: 44)
            }
            // In a list, a button without this style takes the taps of its whole row.
            .buttonStyle(.plain).foregroundColor(Color(PreyPalette.link))
            .accessibilityLabel(isVisible ? "Hide password".localized : "Show password".localized)
        }
        .padding(.trailing, -Spacing.sm)
    }
}

/// A sheet that asks for the password before something private or permanent.
struct PasswordCard: View {
    let icon: PreyIcon
    let title: String
    let message: String
    let action: String
    var isDestructive = false
    let busyMessage: String?
    @Binding var error: String?
    let cancel: () -> Void
    let submit: (_ password: String) -> Void
    @State private var password = ""
    @State private var height: CGFloat = 400
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: Spacing.xs) {
                    IconBadge(icon: icon)
                    Text(title).font(.prey(.xxl, bold: true)).accessibilityAddTraits(.isHeader)
                    Text(message).foregroundColor(Color(PreyPalette.text))
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(Spacing.md)
                .frame(maxWidth: .infinity)
                .brandHeader()
                VStack(spacing: Spacing.md) {
                    LabeledField(label: "Password".localized, error: error) {
                        PasswordField(label: "Password".localized, text: $password, submitLabel: .continue) { submit(password) }
                            .focused($isFocused)
                            .onChange(of: password) { _ in error = nil }
                    }
                    ButtonPair(cancel: cancel, title: action, isDestructive: isDestructive) { submit(password) }
                }
                .padding(Spacing.lg)
            }
            .font(.prey(.md))
            .background(GeometryReader { content in
                Color.clear
                    .onAppear { height = content.size.height }
                    .onChange(of: content.size.height) { height = $0 }
            })
        }
        .background(Color(PreyPalette.card).ignoresSafeArea())
        .foregroundColor(Color(PreyPalette.text))
        .busy(busyMessage)
        .interactiveDismissDisabled(busyMessage != nil)
        .sheetHeight(height)
        // The sheet drops a focus that is set before its animation ends.
        .task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            isFocused = true
        }
    }
}

/// Side by side, or stacked when the text is too large.
struct ButtonPair: View {
    @Environment(\.stacksText) private var stacksText
    let cancel: () -> Void
    let title: String
    var isDestructive = false
    let action: () -> Void

    var body: some View {
        if stacksText {
            VStack(spacing: Spacing.xs) { primary; secondary }
        } else {
            HStack(spacing: Spacing.xs) { secondary; primary }
        }
    }

    private var primary: some View {
        Button(title, action: action).buttonStyle(PreyButtonStyle(isDestructive: isDestructive))
    }

    private var secondary: some View {
        Button("Cancel".localized, action: cancel).buttonStyle(PreyButtonStyle(isSecondary: true))
    }
}

// MARK: - Style

struct PreyButtonStyle: ButtonStyle {
    var isSecondary = false
    var isDestructive = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.prey(.md, bold: true))
            .multilineTextAlignment(.center)
            .foregroundColor(Color(isSecondary ? PreyPalette.link : PreyPalette.onPrimary))
            .padding(Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: Radius.sm).fill(isSecondary ? .clear : color))
            .overlay(RoundedRectangle(cornerRadius: Radius.sm).stroke(color))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .modifier(ButtonTheme(isFilled: !isSecondary))
    }

    private var color: Color { Color(isDestructive ? PreyPalette.danger : PreyPalette.primary) }
}

/// On the navy, a filled button follows the person's theme like the cards. An outlined one can't: its text sits on the navy.
private struct ButtonTheme: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.cardScheme) private var cardScheme
    let isFilled: Bool

    func body(content: Content) -> some View {
        content.environment(\.colorScheme, isFilled ? cardScheme ?? scheme : scheme)
    }
}

/// The design system's underline tabs (PageTabs), sharing the width equally.
struct PreyTabs<Value: Hashable>: View {
    let label: String
    @Binding var selection: Value
    let tabs: [(value: Value, title: String)]

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.lg) {
            ForEach(tabs, id: \.value) { tab in
                Button(tab.title) { selection = tab.value }
                    .buttonStyle(PreyTabStyle(isSelected: tab.value == selection))
                    .accessibilityAddTraits(tab.value == selection ? .isSelected : [])
            }
        }
        .background(alignment: .bottom) { Color(PreyPalette.border).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

private struct PreyTabStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.prey(.md, bold: isSelected))
            .foregroundColor(Color(isSelected ? PreyPalette.primary : PreyPalette.text))
            .multilineTextAlignment(.center)
            .padding(.vertical, Spacing.xs)
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(alignment: .bottom) {
                if isSelected { Color(PreyPalette.primary).frame(height: 3) }
            }
            .contentShape(Rectangle())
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

    /// A whole screen on the navy grid. Its cards go back to the person's own theme.
    func brandScreen() -> some View {
        modifier(BrandScreen())
    }

    /// The navy grid behind part of a card.
    func brandHeader() -> some View {
        foregroundColor(Color(PreyPalette.text)).background(PreyBackground()).environment(\.colorScheme, .dark)
    }

    func card() -> some View {
        modifier(CardSurface(isRow: false))
    }

    func cardRow() -> some View {
        modifier(CardSurface(isRow: true))
    }

    func sheetHeight(_ height: CGFloat) -> some View {
        modifier(SheetHeight(height: height))
    }
}

private struct CardSchemeKey: EnvironmentKey {
    static let defaultValue: ColorScheme? = nil
}

extension EnvironmentValues {
    /// The person's theme, for the cards and filled buttons on a `brandScreen`. Nil anywhere else.
    var cardScheme: ColorScheme? {
        get { self[CardSchemeKey.self] }
        set { self[CardSchemeKey.self] = newValue }
    }
}

private struct BrandScreen: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        ZStack {
            PreyBackground().ignoresSafeArea()
            content
        }
        .foregroundColor(Color(PreyPalette.text))
        .environment(\.cardScheme, scheme)
        .environment(\.colorScheme, .dark)
    }
}

private struct CardSurface: ViewModifier {
    @Environment(\.cardScheme) private var cardScheme
    let isRow: Bool

    func body(content: Content) -> some View {
        let scheme = cardScheme ?? .light
        let color = Color(PreyPalette.card.resolved(scheme))
        if isRow {
            content.foregroundColor(Color(PreyPalette.text)).environment(\.colorScheme, scheme)
                .listRowBackground(color)
                .listRowSeparatorTint(Color(PreyPalette.border.resolved(scheme)).opacity(0.5))
        } else {
            content.foregroundColor(Color(PreyPalette.text)).environment(\.colorScheme, scheme)
                .background(RoundedRectangle(cornerRadius: Radius.sm).fill(color))
        }
    }
}

/// As tall as its content, so there is nothing to drag.
private struct SheetHeight: ViewModifier {
    let height: CGFloat

    func body(content: Content) -> some View {
        if #available(iOS 16, *) {
            content.presentationDetents([.height(max(height, 1))]).presentationDragIndicator(.hidden)
        } else {
            content
        }
    }
}
