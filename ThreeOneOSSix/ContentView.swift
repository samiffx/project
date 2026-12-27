import SwiftUI
import UIKit

struct FluoriteModuleItem: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let badge: String
    let icon: String
    let isLocked: Bool
}

enum FluoriteCategory: String, CaseIterable, Identifiable {
    case aim = "Aim"
    case antenna = "Antenna"
    case skins = "Skins"
    case menu = "Menu"
    case tweak = "Tweak"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .aim: return "scope"
        case .antenna: return "antenna.radiowaves.left.and.right"
        case .skins: return "tshirt"
        case .menu: return "sparkles"
        case .tweak: return "slider.horizontal.3"
        }
    }
}

struct FluoriteGameProfile: Identifiable {
    let id = UUID()
    let name: String
    let statusText: String
    let totalModules: Int
    let modules: [FluoriteCategory: [FluoriteModuleItem]]
}

private struct FluoriteContentTransition: ViewModifier {
    let numeric: Bool

    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            if numeric {
                content.contentTransition(.numericText())
            } else {
                content.contentTransition(.opacity)
            }
        } else {
            content
        }
    }
}

private struct FluoritePressButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.965

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .brightness(configuration.isPressed ? -0.02 : 0)
            .animation(.spring(response: 0.24, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

private enum FluoriteHaptics {
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(type)
    }
}

struct ContentView: View {
    @State private var licenseKey = ""
    @State private var isAuthenticating = false
    @State private var isAuthenticated = false
    @State private var selectedGame: FluoriteGameProfile?
    @State private var selectedTab: FluoriteCategory = .aim
    @State private var activeStates: [String: Bool] = [:]
    @State private var toastMessage: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var authTask: Task<Void, Never>?
    @State private var mainNavTab = 0
    @State private var logs: [String] = ["Session initialized", "Device support verified"]
    @State private var authCardAppeared = false
    @State private var resetSpinAngle: Double = 0
    @State private var navDirectionForward = true

    @Namespace private var mainTabNamespace
    @Namespace private var categoryTabNamespace

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let inkDark = Color(red: 0.11, green: 0.09, blue: 0.18)
    private let inkMuted = Color(red: 0.36, green: 0.34, blue: 0.45)
    private let brandPurple = Color(red: 0.46, green: 0.22, blue: 0.68)
    private let cardSurface = Color.white.opacity(0.95)
    private let borderTint = Color(red: 0.52, green: 0.36, blue: 0.72).opacity(0.22)

    private var smoothSpring: Animation {
        reduceMotion ? .linear(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.82, blendDuration: 0.12)
    }

    private var snappySpring: Animation {
        reduceMotion ? .linear(duration: 0.12) : .spring(response: 0.30, dampingFraction: 0.76)
    }

    private let games: [FluoriteGameProfile] = [
        FluoriteGameProfile(
            name: "Free Fire",
            statusText: "Unsafe · 27 Modules",
            totalModules: 27,
            modules: [
                .aim: [
                    .init(title: "Aim Head", subtitle: "Tap to inject Module", badge: "SAFE", icon: "scope", isLocked: false),
                    .init(title: "Aim Neck", subtitle: "Tap to inject Module", badge: "SAFE", icon: "target", isLocked: false),
                    .init(title: "Aim Drag", subtitle: "Tap to inject Module", badge: "SAFE", icon: "arrow.up.right.circle", isLocked: false),
                    .init(title: "Aim Body", subtitle: "Tap to inject Module", badge: "SAFE", icon: "viewfinder", isLocked: false),
                    .init(title: "Aim Hs Brazil", subtitle: "Tap to inject Module", badge: "SAFE", icon: "diamond", isLocked: false),
                    .init(title: "Aim ps Brazil", subtitle: "Tap to inject Module", badge: "SAFE", icon: "dot.scope", isLocked: false),
                    .init(title: "Aim lock", subtitle: "Tap to inject Module", badge: "SAFE", icon: "lock.circle", isLocked: false),
                    .init(title: "Aim VX Brazil", subtitle: "Tap to inject Module", badge: "SAFE", icon: "waveform", isLocked: false)
                ],
                .antenna: [
                    .init(title: "Aim Head Antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "antenna.radiowaves.left.and.right", isLocked: false),
                    .init(title: "Aim Neck Antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "dot.radiowaves.left.and.right", isLocked: false),
                    .init(title: "Aim Drag Antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "wave.3.right", isLocked: false),
                    .init(title: "Aim Body Antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "circle.dotted", isLocked: false),
                    .init(title: "Aim body V1 antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "scope", isLocked: false),
                    .init(title: "Aim HS antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "antenna.radiowaves.left.and.right", isLocked: false),
                    .init(title: "Aim X Brazil antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "sparkles", isLocked: false),
                    .init(title: "Aim V1 antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "bolt.horizontal", isLocked: false)
                ],
                .skins: [
                    .init(title: "Skin 1", subtitle: "Use Awakened Alok", badge: "SAFE", icon: "tshirt", isLocked: false),
                    .init(title: "Skin 2", subtitle: "Use Awakened Alok", badge: "SAFE", icon: "jacket", isLocked: false),
                    .init(title: "Skin 3", subtitle: "Use Awakened Alok", badge: "SAFE", icon: "person.crop.rectangle", isLocked: false),
                    .init(title: "Skin 4", subtitle: "Use Awakened Alok", badge: "SAFE", icon: "tshirt.fill", isLocked: false),
                    .init(title: "Skin 5", subtitle: "Use Awakened Alok", badge: "SAFE", icon: "sparkles", isLocked: false),
                    .init(title: "Mickey", subtitle: "Use Awakened Alok", badge: "SAFE", icon: "seal", isLocked: false),
                    .init(title: "Golden s1", subtitle: "Use Awakened Alok", badge: "SAFE", icon: "crown", isLocked: false)
                ],
                .menu: [
                    .init(title: "Menu", subtitle: "Require Patch from Panel", badge: "PATCH", icon: "crown", isLocked: false)
                ],
                .tweak: [
                    .init(title: "Local Config", subtitle: "Locked", badge: "LOCKED", icon: "lock.fill", isLocked: true)
                ]
            ]
        ),
        FluoriteGameProfile(
            name: "Free Fire Max",
            statusText: "Unsafe · 3 Modules",
            totalModules: 3,
            modules: [
                .skins: [
                    .init(title: "Skin 3", subtitle: "Use Awakened Alok", badge: "SAFE", icon: "tshirt", isLocked: false)
                ]
            ]
        )
    ]

    var body: some View {
        ZStack(alignment: .top) {
            FluoriteBackgroundView()
                .ignoresSafeArea()

            Group {
                if !isAuthenticated {
                    authScreen
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .opacity.combined(with: .scale(scale: 0.96)),
                                    removal: .opacity.combined(with: .scale(scale: 1.04))
                                )
                        )
                } else if let game = selectedGame {
                    modulePanelScreen(game: game)
                        .id(game.id)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)
                                )
                        )
                } else {
                    gamePickerScreen
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .asymmetric(
                                    insertion: .move(edge: navDirectionForward ? .trailing : .leading).combined(with: .opacity),
                                    removal: .move(edge: navDirectionForward ? .leading : .trailing).combined(with: .opacity)
                                )
                        )
                }
            }
            .animation(smoothSpring, value: isAuthenticated)
            .animation(smoothSpring, value: selectedGame?.id)

            if let toastMessage {
                toastPill(text: toastMessage)
                    .padding(.top, 10)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .move(edge: .top)
                                .combined(with: .scale(scale: 0.92))
                                .combined(with: .opacity)
                    )
                    .zIndex(20)
            }
        }
        .animation(snappySpring, value: toastMessage)
        .onDisappear {
            toastTask?.cancel()
            authTask?.cancel()
        }
    }

    private var authScreen: some View {
        VStack(spacing: 18) {
            Spacer()

            brandLogoCard(size: 88)
                .scaleEffect(authCardAppeared ? 1.0 : 0.88)
                .opacity(authCardAppeared ? 1.0 : 0.0)

            VStack(spacing: 6) {
                Text("Yumi Fov")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(inkDark)

                Text("Enter your license key to activate\nthis device.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(inkMuted)

                HStack(spacing: 6) {
                    Text("iPhone · iOS 18.5")
                        .foregroundStyle(brandPurple)
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Device Support")
                        .foregroundStyle(inkMuted)
                }
                .font(.caption.weight(.semibold))
                .padding(.top, 2)
            }
            .offset(y: authCardAppeared ? 0 : 12)
            .opacity(authCardAppeared ? 1.0 : 0.0)

            VStack(alignment: .leading, spacing: 12) {
                Text("LICENSE KEY")
                    .font(.caption.weight(.semibold))
                    .tracking(1.1)
                    .foregroundStyle(inkMuted)

                HStack {
                    TextField("YUMIFOV-XXXXXX-XXXXXX", text: $licenseKey)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(inkDark)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()

                    Button("Paste") {
                        if let copied = UIPasteboard.general.string, !copied.isEmpty {
                            withAnimation(snappySpring) {
                                licenseKey = copied.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                            FluoriteHaptics.impact(.light)
                            showToast("Key Pasted")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(brandPurple)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(Color(red: 0.96, green: 0.95, blue: 0.99))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(borderTint, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                Button {
                    authenticateAction()
                } label: {
                    ZStack {
                        LinearGradient(
                            colors: [
                                Color(red: 0.44, green: 0.24, blue: 0.63),
                                Color(red: 0.58, green: 0.36, blue: 0.74)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .opacity(isAuthenticating ? 0.82 : 1.0)

                        HStack(spacing: 10) {
                            if isAuthenticating {
                                ProgressView()
                                    .tint(.white)
                                    .controlSize(.small)
                            }
                            Text(isAuthenticating ? "AUTHENTICATING..." : "Authenticate")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .modifier(FluoriteContentTransition(numeric: false))
                        }
                    }
                    .frame(height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(
                        color: brandPurple.opacity(isAuthenticating ? 0.42 : 0.22),
                        radius: isAuthenticating ? 14 : 8,
                        y: isAuthenticating ? 6 : 4
                    )
                }
                .buttonStyle(FluoritePressButtonStyle(scale: 0.97))
                .disabled(isAuthenticating)
            }
            .padding(18)
            .background(cardSurface)
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(borderTint, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: Color.purple.opacity(0.08), radius: 18, y: 8)
            .padding(.horizontal, 22)
            .offset(y: authCardAppeared ? 0 : 20)
            .opacity(authCardAppeared ? 1.0 : 0.0)

            Spacer()
            Spacer()
        }
        .onAppear {
            withAnimation(smoothSpring.delay(0.06)) {
                authCardAppeared = true
            }
        }
        .onDisappear {
            authCardAppeared = false
        }
    }

    private var gamePickerScreen: some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Text(mainNavTabTitle)
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(inkDark)
                        .modifier(FluoriteContentTransition(numeric: false))
                        .animation(snappySpring, value: mainNavTab)

                    if mainNavTab == 0 {
                        Text("Select the target application to begin your session.")
                            .font(.subheadline)
                            .foregroundStyle(inkMuted)

                        HStack(spacing: 10) {
                            Image(systemName: "megaphone.fill")
                                .foregroundStyle(brandPurple)
                            Text("Yumi Fov External Is Best")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(inkDark)
                            Spacer()
                        }
                        .padding(14)
                        .background(Color(red: 0.94, green: 0.91, blue: 0.99).opacity(0.92))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(borderTint, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                        ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                            Button {
                                navDirectionForward = true
                                FluoriteHaptics.impact(.medium)
                                withAnimation(smoothSpring) {
                                    selectedGame = game
                                    selectedTab = game.modules.keys.contains(.aim) ? .aim : .skins
                                }
                                appendLog("Opened \(game.name)")
                            } label: {
                                HStack(spacing: 14) {
                                    brandLogoCard(size: 56)

                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(game.name)
                                            .font(.title3.weight(.bold))
                                            .foregroundStyle(inkDark)
                                        Text(game.statusText)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(Color(red: 0.82, green: 0.22, blue: 0.34))
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundStyle(inkMuted)
                                }
                                .padding(16)
                                .background(cardSurface)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                                        .stroke(borderTint, lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                .shadow(color: Color.black.opacity(0.04), radius: 10, y: 4)
                            }
                            .buttonStyle(FluoritePressButtonStyle(scale: 0.975))
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .move(edge: .bottom).combined(with: .opacity)
                            )
                            .animation(smoothSpring.delay(Double(index) * 0.05), value: isAuthenticated)
                        }
                    } else if mainNavTab == 1 {
                        BundleDataScannerView(
                            inkDark: inkDark,
                            inkMuted: inkMuted,
                            brandPurple: brandPurple,
                            cardSurface: cardSurface,
                            borderTint: borderTint,
                            onLog: { msg in appendLog(msg) },
                            onToast: { msg in showToast(msg) }
                        )
                    } else if mainNavTab == 2 {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(logs.indices, id: \.self) { idx in
                                Text(logs[idx])
                                    .font(.system(.footnote, design: .monospaced))
                                    .foregroundStyle(inkDark)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(cardSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }
                        }
                        .animation(snappySpring, value: logs.count)
                    } else {
                        VStack(spacing: 12) {
                            Button("Lock / Sign Out Key") {
                                FluoriteHaptics.impact(.medium)
                                withAnimation(smoothSpring) {
                                    isAuthenticated = false
                                    selectedGame = nil
                                    mainNavTab = 0
                                }
                            }
                            .font(.headline)
                            .foregroundStyle(inkDark)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(cardSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .buttonStyle(FluoritePressButtonStyle(scale: 0.975))
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 20)
                .padding(.bottom, 110)
            }

            floatingMainTabBar
                .padding(.bottom, 18)
        }
    }

    private func modulePanelScreen(game: FluoriteGameProfile) -> some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Button {
                            navDirectionForward = false
                            FluoriteHaptics.impact(.light)
                            withAnimation(smoothSpring) {
                                selectedGame = nil
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.headline.weight(.semibold))
                                .frame(width: 40, height: 40)
                                .background(cardSurface)
                                .clipShape(Circle())
                        }
                        .buttonStyle(FluoritePressButtonStyle(scale: 0.92))

                        HStack(spacing: 8) {
                            brandLogoCard(size: 32)
                            Text(game.name)
                                .font(.headline.weight(.bold))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(cardSurface)
                        .clipShape(Capsule())

                        Spacer()

                        Button {
                            FluoriteHaptics.notify(.warning)
                            withAnimation(.spring(response: 0.45, dampingFraction: 0.65)) {
                                resetSpinAngle -= 360
                                activeStates.removeAll()
                            }
                            showToast("All Modules Reset")
                            appendLog("Reset all modules for \(game.name)")
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(Color(red: 0.72, green: 0.16, blue: 0.25))
                                .rotationEffect(.degrees(resetSpinAngle))
                                .frame(width: 40, height: 40)
                                .background(cardSurface)
                                .clipShape(Circle())
                        }
                        .buttonStyle(FluoritePressButtonStyle(scale: 0.92))
                    }
                    .foregroundStyle(inkDark)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(selectedTab.rawValue) Modules")
                            .font(.title.weight(.bold))
                            .foregroundStyle(.white)
                            .modifier(FluoriteContentTransition(numeric: false))

                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color.green)
                                .frame(width: 7, height: 7)
                            Text("YUMI FOV")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.white.opacity(0.18))
                                .clipShape(Capsule())

                            Text("\(activeCount(for: game)) / \(game.totalModules) ACTIVE")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.white.opacity(0.88))
                                .modifier(FluoriteContentTransition(numeric: true))
                                .animation(snappySpring, value: activeCount(for: game))
                        }
                        .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .background(
                        LinearGradient(
                            colors: [
                                Color(red: 0.18, green: 0.08, blue: 0.30),
                                Color(red: 0.43, green: 0.18, blue: 0.62)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    let items = game.modules[selectedTab] ?? []
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        moduleCardRow(gameName: game.name, item: item)
                            .transition(
                                reduceMotion
                                    ? .opacity
                                    : .move(edge: .bottom).combined(with: .opacity)
                            )
                            .animation(smoothSpring.delay(Double(min(index, 6)) * 0.03), value: selectedTab)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 110)
            }

            categoryTabBar
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
        }
    }

    private func moduleCardRow(gameName: String, item: FluoriteModuleItem) -> some View {
        let key = "\(gameName).\(selectedTab.rawValue).\(item.title)"
        let isOn = activeStates[key] ?? false

        return HStack(spacing: 12) {
            Image(systemName: item.icon)
                .font(.title3)
                .foregroundStyle(isOn ? .white : brandPurple)
                .frame(width: 46, height: 46)
                .background(
                    ZStack {
                        Color(red: 0.94, green: 0.92, blue: 0.99)
                        LinearGradient(
                            colors: [brandPurple, Color(red: 0.62, green: 0.34, blue: 0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .opacity(isOn ? 1 : 0)
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .animation(snappySpring, value: isOn)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(inkDark)

                HStack(spacing: 6) {
                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(inkMuted)
                    Text(item.badge)
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(item.isLocked ? Color.gray.opacity(0.18) : Color.green.opacity(0.16))
                        .foregroundStyle(item.isLocked ? inkMuted : Color.green.opacity(0.85))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }

            Spacer()

            Toggle("", isOn: Binding(
                get: { isOn },
                set: { newValue in
                    guard !item.isLocked else {
                        FluoriteHaptics.notify(.error)
                        showToast("\(item.title) Locked")
                        return
                    }
                    withAnimation(snappySpring) {
                        activeStates[key] = newValue
                    }
                    FluoriteHaptics.impact(newValue ? .medium : .light)
                    let msg = newValue ? "\(item.title) Done" : "\(item.title) Restored"
                    showToast(msg)
                    appendLog(msg)
                }
            ))
            .labelsHidden()
            .tint(brandPurple)
            .disabled(item.isLocked)
        }
        .padding(14)
        .background(cardSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(isOn ? brandPurple.opacity(0.42) : borderTint, lineWidth: isOn ? 1.4 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: isOn ? brandPurple.opacity(0.10) : Color.black.opacity(0.03), radius: isOn ? 12 : 8, y: 3)
        .animation(snappySpring, value: isOn)
    }

    private var mainNavTabTitle: String {
        switch mainNavTab {
        case 0: return "Pick Your Game"
        case 1: return "Bundle Scanner"
        case 2: return "Logs"
        default: return "Settings"
        }
    }

    private var floatingMainTabBar: some View {
        HStack(spacing: 8) {
            tabButton(title: "Games", icon: "gamecontroller.fill", tag: 0)
            tabButton(title: "Bundle", icon: "shippingbox.fill", tag: 1)
            tabButton(title: "Logs", icon: "doc.text.fill", tag: 2)
            tabButton(title: "Settings", icon: "slider.horizontal.3", tag: 3)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(cardSurface)
        .overlay(
            Capsule().stroke(borderTint, lineWidth: 1)
        )
        .clipShape(Capsule())
        .shadow(color: Color.purple.opacity(0.12), radius: 16, y: 6)
    }

    private var categoryTabBar: some View {
        HStack(spacing: 4) {
            ForEach(FluoriteCategory.allCases) { cat in
                let active = selectedTab == cat
                Button {
                    FluoriteHaptics.impact(.light)
                    withAnimation(snappySpring) {
                        selectedTab = cat
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: cat.icon)
                            .font(.callout.weight(.semibold))
                        Text(cat.rawValue)
                            .font(.caption2.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .foregroundStyle(active ? brandPurple : inkMuted)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(red: 0.92, green: 0.88, blue: 0.99))
                                .matchedGeometryEffect(id: "categoryPill", in: categoryTabNamespace)
                        }
                    }
                }
                .buttonStyle(FluoritePressButtonStyle(scale: 0.94))
            }
        }
        .padding(6)
        .background(cardSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(borderTint, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color.purple.opacity(0.12), radius: 16, y: 6)
    }

    private func tabButton(title: String, icon: String, tag: Int) -> some View {
        let active = mainNavTab == tag
        return Button {
            FluoriteHaptics.impact(.light)
            withAnimation(snappySpring) {
                mainNavTab = tag
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.callout)
                Text(title)
                    .font(.caption2.weight(.semibold))
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .foregroundStyle(active ? brandPurple : inkMuted)
            .background {
                if active {
                    Capsule()
                        .fill(Color(red: 0.92, green: 0.88, blue: 0.99))
                        .matchedGeometryEffect(id: "mainTabPill", in: mainTabNamespace)
                }
            }
        }
        .buttonStyle(FluoritePressButtonStyle(scale: 0.94))
    }

    private func brandLogoCard(size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(Color.white)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .stroke(borderTint, lineWidth: 1)
                )
                .shadow(color: Color.purple.opacity(0.10), radius: 10, y: 4)

            if let logo = resolveBrandLogo() {
                Image(uiImage: logo)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size * 0.80, height: size * 0.80)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.20, style: .continuous))
            } else {
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: size * 0.42))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.purple, Color.indigo],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        }
        .frame(width: size, height: size)
    }

    private func resolveBrandLogo() -> UIImage? {
        if let custom = UIImage(named: "FluoriteLogo") {
            return custom
        }
        if let yumi = UIImage(named: "YumiLogo") {
            return yumi
        }
        if let appIcon = UIImage(named: "AppIcon") {
            return appIcon
        }
        return nil
    }

    private func toastPill(text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(text)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(red: 0.11, green: 0.12, blue: 0.16))
        .clipShape(Capsule())
        .shadow(color: Color.black.opacity(0.2), radius: 12, y: 6)
    }

    private func activeCount(for game: FluoriteGameProfile) -> Int {
        let prefix = "\(game.name)."
        return activeStates.filter { $0.key.hasPrefix(prefix) && $0.value }.count
    }

    private func authenticateAction() {
        authTask?.cancel()
        FluoriteHaptics.impact(.medium)
        withAnimation(snappySpring) {
            isAuthenticating = true
        }
        authTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled else { return }
            FluoriteHaptics.notify(.success)
            withAnimation(smoothSpring) {
                isAuthenticating = false
                isAuthenticated = true
            }
            appendLog("Authenticated key: \(licenseKey.isEmpty ? "DEMO" : licenseKey)")
        }
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(snappySpring) {
            toastMessage = text
        }
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(snappySpring) {
                toastMessage = nil
            }
        }
    }

    private func appendLog(_ line: String) {
        withAnimation(snappySpring) {
            logs.insert(line, at: 0)
        }
    }
}

struct FluoriteBackgroundView: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.96, green: 0.94, blue: 1.0),
                        Color(red: 0.91, green: 0.87, blue: 0.99),
                        Color(red: 0.95, green: 0.93, blue: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                Canvas { context, size in
                    for i in 0..<14 {
                        let fi = Double(i)
                        let x = ((sin(t * 0.25 + fi * 1.3) * 0.5 + 0.5) * size.width)
                        let y = ((cos(t * 0.19 + fi * 0.9) * 0.5 + 0.5) * size.height)
                        let radius = CGFloat(26 + (i % 4) * 16)
                        let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                        context.fill(
                            Path(ellipseIn: rect),
                            with: .color(Color.purple.opacity(0.055))
                        )
                    }

                    for i in 0..<18 {
                        let fi = Double(i)
                        let x = ((cos(t * 0.32 + fi * 1.7) * 0.5 + 0.5) * size.width)
                        let y = ((sin(t * 0.27 + fi * 2.1) * 0.5 + 0.5) * size.height)
                        let side = CGFloat(8 + (i % 3) * 4)
                        let angle = Angle.radians(t * 0.4 + fi)
                        var transform = CGAffineTransform.identity
                        transform = transform.translatedBy(x: x, y: y)
                        transform = transform.rotated(by: angle.radians)
                        let square = Path(CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
                            .applying(transform)
                        context.fill(
                            square,
                            with: .color(Color(red: 0.54, green: 0.30, blue: 0.80).opacity(0.14))
                        )
                    }
                }
            }
        }
    }
}

private enum BundleScanFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case hasData = "Has Data"
    case user = "User"
    case system = "System"
    var id: String { rawValue }
}

private struct ScannedAppBundleItem: Identifiable {
    let id: String
    let name: String
    let bundleID: String
    let version: String
    let executable: String
    let minOS: String
    let bundlePath: String
    let dataPath: String
    let isSystem: Bool
    let icon: UIImage?
}

private enum BundleBrowserTarget: Identifiable {
    case bundle(ScannedAppBundleItem)
    case data(ScannedAppBundleItem)

    var id: String {
        switch self {
        case .bundle(let item): return "bundle:\(item.id)"
        case .data(let item): return "data:\(item.id)"
        }
    }
}

private struct BundleDataScannerView: View {
    @EnvironmentObject private var appState: AppState
    let inkDark: Color
    let inkMuted: Color
    let brandPurple: Color
    let cardSurface: Color
    let borderTint: Color
    let onLog: (String) -> Void
    let onToast: (String) -> Void

    @State private var items: [ScannedAppBundleItem] = []
    @State private var searchText = ""
    @State private var filter: BundleScanFilter = .all
    @State private var isScanning = false
    @State private var hasScanned = false
    @State private var scanSummaryText = ""
    @State private var selectedItem: ScannedAppBundleItem?
    @State private var browserTarget: BundleBrowserTarget?

    private var filteredItems: [ScannedAppBundleItem] {
        items.filter { item in
            switch filter {
            case .all: break
            case .hasData: if item.dataPath.isEmpty { return false }
            case .user: if item.isSystem { return false }
            case .system: if !item.isSystem { return false }
            }
            guard !searchText.isEmpty else { return true }
            let q = searchText.lowercased()
            return item.name.lowercased().contains(q)
                || item.bundleID.lowercased().contains(q)
                || item.executable.lowercased().contains(q)
        }
    }

    private var sandboxReady: Bool {
        let backend = SandboxAccess.backend
        let needsVerified = backend == .kernel || backend == .badQuery || backend == .worseQuery
        let groupOK = !SandboxAccess.needsWorseQuery || SandboxAccess.hasAppGroup
        return appState.isSupported && (!needsVerified || appState.exploitStatus.isSuccess) && groupOK
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: sandboxReady ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .foregroundStyle(sandboxReady ? Color(red: 0.14, green: 0.56, blue: 0.36) : Color(red: 0.86, green: 0.45, blue: 0.12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(sandboxReady ? "Sandbox Ready (\(SandboxAccess.backend.rawValue))" : "Sandbox Not Ready (\(SandboxAccess.backend.rawValue))")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(inkDark)
                    if !scanSummaryText.isEmpty {
                        Text(scanSummaryText)
                            .font(.caption2)
                            .foregroundStyle(inkMuted)
                            .lineLimit(1)
                    } else if !sandboxReady {
                        Text("Tap Activate to initialize container access")
                            .font(.caption2)
                            .foregroundStyle(inkMuted)
                    }
                }
                Spacer()
                if !sandboxReady {
                    Button("Activate") {
                        appState.detectSupport()
                        onLog("Triggered SandboxAccess detectSupport()")
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(brandPurple)
                    .clipShape(Capsule())
                }
            }
            .padding(12)
            .background(cardSurface)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(borderTint, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(inkMuted)
                    TextField("Search app name, bundle ID...", text: $searchText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(inkDark)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(inkMuted)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(borderTint, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                Button {
                    startScan()
                } label: {
                    HStack(spacing: 6) {
                        if isScanning {
                            ProgressView()
                                .tint(.white)
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.subheadline.weight(.semibold))
                        }
                        Text(isScanning ? "Scanning" : "Scan")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(brandPurple)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(isScanning)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BundleScanFilter.allCases) { f in
                        let active = filter == f
                        Button {
                            filter = f
                        } label: {
                            Text(f.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(active ? brandPurple : inkMuted)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(active ? Color(red: 0.92, green: 0.88, blue: 0.99) : cardSurface)
                                .overlay(
                                    Capsule().stroke(active ? brandPurple.opacity(0.35) : borderTint, lineWidth: 1)
                                )
                                .clipShape(Capsule())
                        }
                    }

                    Spacer(minLength: 4)

                    Text("\(filteredItems.count) apps")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(inkMuted)
                }
            }

            if isScanning && items.isEmpty {
                VStack(spacing: 10) {
                    ProgressView()
                        .tint(brandPurple)
                    Text("Scanning app bundles & data containers...")
                        .font(.subheadline)
                        .foregroundStyle(inkMuted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
                .background(cardSurface)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else if filteredItems.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "shippingbox")
                        .font(.title2)
                        .foregroundStyle(brandPurple)
                    Text(hasScanned ? "No matching bundles found" : "Tap Scan to inspect app bundles & data")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(inkMuted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
                .background(cardSurface)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(borderTint, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(filteredItems) { item in
                        Button {
                            selectedItem = item
                        } label: {
                            HStack(spacing: 12) {
                                if let uiImage = item.icon {
                                    Image(uiImage: uiImage)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 44, height: 44)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                } else {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color(red: 0.92, green: 0.88, blue: 0.99))
                                            .frame(width: 44, height: 44)
                                        Image(systemName: item.isSystem ? "gearshape.fill" : "app.fill")
                                            .foregroundStyle(brandPurple)
                                    }
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(item.name)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(inkDark)
                                            .lineLimit(1)
                                        if !item.version.isEmpty {
                                            Text("v\(item.version)")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(brandPurple)
                                        }
                                    }
                                    Text(item.bundleID)
                                        .font(.caption)
                                        .foregroundStyle(inkMuted)
                                        .lineLimit(1)
                                    HStack(spacing: 6) {
                                        if !item.bundlePath.isEmpty {
                                            bundleTag("BUNDLE", color: brandPurple)
                                        }
                                        if !item.dataPath.isEmpty {
                                            bundleTag("DATA", color: Color(red: 0.14, green: 0.56, blue: 0.36))
                                        }
                                        if !item.executable.isEmpty {
                                            Text(item.executable)
                                                .font(.system(.caption2, design: .monospaced))
                                                .foregroundStyle(inkMuted)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(inkMuted)
                            }
                            .padding(12)
                            .background(cardSurface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(borderTint, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(FluoritePressButtonStyle(scale: 0.98))
                    }
                }
            }
        }
        .onAppear {
            if !sandboxReady {
                appState.detectSupport()
            }
            if !hasScanned && !isScanning {
                startScan()
            }
        }
        .onChange(of: appState.exploitStatus.isSuccess) { ready in
            if ready && !isScanning {
                onLog("Sandbox ready -> auto rescanning bundles & data")
                startScan()
            }
        }
        .sheet(item: $selectedItem) { item in
            BundleDetailSheet(
                item: item,
                inkDark: inkDark,
                inkMuted: inkMuted,
                brandPurple: brandPurple,
                onCopy: { label, value in
                    UIPasteboard.general.string = value
                    onToast("Copied \(label)")
                    onLog("Copied \(label) for \(item.bundleID)")
                },
                onOpenBundle: {
                    selectedItem = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        browserTarget = .bundle(item)
                    }
                },
                onOpenData: {
                    selectedItem = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        browserTarget = .data(item)
                    }
                }
            )
        }
        .sheet(item: $browserTarget) { target in
            NavigationView {
                switch target {
                case .bundle(let item):
                    FileBrowserView(
                        containerPath: item.bundlePath,
                        title: "\(item.name) (.app)",
                        bundleID: item.bundleID,
                        readOnly: true
                    )
                case .data(let item):
                    FileBrowserView(
                        containerPath: item.dataPath,
                        title: "\(item.name) (Data)",
                        bundleID: item.bundleID,
                        readOnly: false
                    )
                }
            }
            .navigationViewStyle(.stack)
        }
    }

    private func bundleTag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
    }

    private func startScan() {
        guard !isScanning else { return }
        isScanning = true
        Task.detached(priority: .userInitiated) {
            let (scanned, summary) = Self.performScan()
            await MainActor.run {
                items = scanned
                scanSummaryText = summary
                hasScanned = true
                isScanning = false
                onLog("Bundle scan: \(summary)")
            }
        }
    }

    private static func mergeInstalledApp(_ app: InstalledApp, into byID: inout [String: ScannedAppBundleItem]) {
        let key = app.bundleID.isEmpty ? app.containerPath : app.bundleID
        guard !key.isEmpty else { return }
        let existing = byID[key]
        let resolvedName = (existing?.name.isEmpty == false && existing?.name != existing?.bundleID)
            ? existing!.name
            : app.displayName
        let resolvedData = !app.containerPath.isEmpty ? app.containerPath : (existing?.dataPath ?? "")
        byID[key] = ScannedAppBundleItem(
            id: key,
            name: resolvedName,
            bundleID: app.bundleID.isEmpty ? (existing?.bundleID ?? key) : app.bundleID,
            version: !app.version.isEmpty ? app.version : (existing?.version ?? ""),
            executable: existing?.executable ?? "",
            minOS: existing?.minOS ?? "",
            bundlePath: existing?.bundlePath ?? "",
            dataPath: resolvedData,
            isSystem: existing?.isSystem ?? app.bundleID.hasPrefix("com.apple."),
            icon: app.icon ?? existing?.icon
        )
    }

    private static func performScan() -> ([ScannedAppBundleItem], String) {
        var byID: [String: ScannedAppBundleItem] = [:]

        let catalogApps = ContainerStore.installedAppsFromCatalog()
        for app in catalogApps { mergeInstalledApp(app, into: &byID) }

        let apiApps = ContainerStore.installedAppsFromAPI(resolveContainers: true, includeUnresolved: true)
        for app in apiApps { mergeInstalledApp(app, into: &byID) }

        let mcmApps = ContainerStore.installedAppsFromMCM()
        for app in mcmApps { mergeInstalledApp(app, into: &byID) }

        let fsApps = ContainerStore.containersFromFilesystem()
        for app in fsApps { mergeInstalledApp(app, into: &byID) }

        let roots: [(path: String, nested: Bool, isSystem: Bool)] = [
            ("/var/containers/Bundle/Application", true, false),
            ("/Applications", false, true),
            ("/System/Applications", false, true)
        ]

        var bundleCount = 0
        let fm = FileManager.default
        for root in roots {
            let handle = ContainerStore.grantContainerAccess(root.path)
            defer {
                if handle >= 0 { SandboxAccess.release(handle) }
            }
            guard let entries = try? fm.contentsOfDirectory(atPath: root.path) else { continue }
            let bundlePaths: [String]
            if root.nested {
                bundlePaths = entries.prefix(2_048).flatMap { entry -> [String] in
                    guard UUID(uuidString: entry) != nil else { return [] }
                    let dir = (root.path as NSString).appendingPathComponent(entry)
                    let children = (try? fm.contentsOfDirectory(atPath: dir)) ?? []
                    return children.prefix(16).compactMap { child in
                        child.hasSuffix(".app") ? (dir as NSString).appendingPathComponent(child) : nil
                    }
                }
            } else {
                bundlePaths = entries.prefix(2_048).compactMap { entry in
                    entry.hasSuffix(".app") ? (root.path as NSString).appendingPathComponent(entry) : nil
                }
            }

            for bundlePath in bundlePaths {
                let infoPath = (bundlePath as NSString).appendingPathComponent("Info.plist")
                guard let data = try? Data(contentsOf: URL(fileURLWithPath: infoPath)),
                      let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                      let bundleID = plist["CFBundleIdentifier"] as? String, !bundleID.isEmpty else {
                    continue
                }
                bundleCount += 1
                let displayName = (plist["CFBundleDisplayName"] as? String)
                    ?? (plist["CFBundleName"] as? String)
                    ?? (bundlePath as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "")
                let version = (plist["CFBundleShortVersionString"] as? String)
                    ?? (plist["CFBundleVersion"] as? String) ?? ""
                let executable = plist["CFBundleExecutable"] as? String ?? ""
                let minOS = plist["MinimumOSVersion"] as? String ?? ""

                let existing = byID[bundleID]
                let dataPath = (existing?.dataPath.isEmpty == false)
                    ? existing!.dataPath
                    : (ContainerStore.currentAppContainerPath(bundleID: bundleID) ?? "")
                byID[bundleID] = ScannedAppBundleItem(
                    id: bundleID,
                    name: (existing?.name.isEmpty == false && existing?.name != bundleID) ? existing!.name : displayName,
                    bundleID: bundleID,
                    version: version.isEmpty ? (existing?.version ?? "") : version,
                    executable: executable,
                    minOS: minOS,
                    bundlePath: bundlePath,
                    dataPath: dataPath,
                    isSystem: root.isSystem || bundleID.hasPrefix("com.apple."),
                    icon: existing?.icon
                )
            }
        }

        let sorted = byID.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        let summary = "total=\(sorted.count) (cat=\(catalogApps.count) api=\(apiApps.count) mcm=\(mcmApps.count) fs=\(fsApps.count) app=\(bundleCount))"
        return (sorted, summary)
    }
}

private struct BundleDetailSheet: View {
    let item: ScannedAppBundleItem
    let inkDark: Color
    let inkMuted: Color
    let brandPurple: Color
    let onCopy: (String, String) -> Void
    let onOpenBundle: () -> Void
    let onOpenData: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section("App Info") {
                    detailRow("Name", value: item.name)
                    detailRow("Bundle ID", value: item.bundleID)
                    if !item.version.isEmpty { detailRow("Version", value: item.version) }
                    if !item.executable.isEmpty { detailRow("Executable", value: item.executable) }
                    if !item.minOS.isEmpty { detailRow("Min iOS", value: item.minOS) }
                }

                Section("Paths") {
                    if !item.bundlePath.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Bundle (.app)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(inkMuted)
                            Text(item.bundlePath)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(inkDark)
                                .textSelection(.enabled)
                        }
                        Button {
                            onOpenBundle()
                        } label: {
                            Label("Browse Bundle Files", systemImage: "shippingbox.fill")
                        }
                        Button {
                            onCopy("Bundle Path", item.bundlePath)
                        } label: {
                            Label("Copy Bundle Path", systemImage: "doc.on.doc")
                        }
                    }

                    if !item.dataPath.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Data Container")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(inkMuted)
                            Text(item.dataPath)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(inkDark)
                                .textSelection(.enabled)
                        }
                        Button {
                            onOpenData()
                        } label: {
                            Label("Browse Data Container", systemImage: "folder.fill")
                        }
                        Button {
                            onCopy("Data Path", item.dataPath)
                        } label: {
                            Label("Copy Data Path", systemImage: "doc.on.doc")
                        }
                    }
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func detailRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(inkMuted)
            Spacer()
            Text(value)
                .foregroundStyle(inkDark)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .onTapGesture {
            onCopy(label, value)
        }
    }
}
