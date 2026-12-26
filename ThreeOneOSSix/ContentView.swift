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

struct ContentView: View {
    @State private var licenseKey = ""
    @State private var isAuthenticating = false
    @State private var isAuthenticated = false
    @State private var selectedGame: FluoriteGameProfile?
    @State private var selectedTab: FluoriteCategory = .aim
    @State private var activeStates: [String: Bool] = [:]
    @State private var toastMessage: String?
    @State private var toastWorkItem: DispatchWorkItem?
    @State private var mainNavTab = 0
    @State private var logs: [String] = ["Session initialized", "Device support verified"]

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

            if !isAuthenticated {
                authScreen
                    .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else if let game = selectedGame {
                modulePanelScreen(game: game)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                gamePickerScreen
                    .transition(.opacity)
            }

            if let toastMessage {
                toastPill(text: toastMessage)
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(20)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: isAuthenticated)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: selectedGame?.id)
        .animation(.easeInOut(duration: 0.22), value: toastMessage)
    }

    private var authScreen: some View {
        VStack(spacing: 18) {
            Spacer()

            brandLogoCard(size: 84)

            VStack(spacing: 6) {
                Text("Fluorite")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(Color(red: 0.14, green: 0.10, blue: 0.22))

                Text("Enter your license key to activate\nthis device.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    Text("iPhone · iOS 18.5")
                        .foregroundStyle(Color(red: 0.56, green: 0.28, blue: 0.85))
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Device Support")
                        .foregroundStyle(.secondary)
                }
                .font(.caption.weight(.medium))
                .padding(.top, 2)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("LICENSE KEY")
                    .font(.caption.weight(.semibold))
                    .tracking(1.1)
                    .foregroundStyle(.secondary)

                HStack {
                    TextField("FLUORITE-XXXXXX-XXXXXX", text: $licenseKey)
                        .font(.system(.callout, design: .monospaced))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()

                    Button("Paste") {
                        if let copied = UIPasteboard.general.string, !copied.isEmpty {
                            licenseKey = copied.trimmingCharacters(in: .whitespacesAndNewlines)
                            showToast("Key Pasted")
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(red: 0.45, green: 0.23, blue: 0.68))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(Color(red: 0.96, green: 0.95, blue: 0.99))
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
                        .opacity(isAuthenticating ? 0.55 : 1.0)

                        Text(isAuthenticating ? "AUTHENTICATING..." : "Authenticate")
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                    .frame(height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .disabled(isAuthenticating)
            }
            .padding(18)
            .background(.ultraThinMaterial)
            .background(Color.white.opacity(0.72))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: Color.purple.opacity(0.08), radius: 18, y: 8)
            .padding(.horizontal, 22)

            Spacer()
            Spacer()
        }
    }

    private var gamePickerScreen: some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Text(mainNavTab == 0 ? "Pick Your Game" : (mainNavTab == 1 ? "Logs" : "Settings"))
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(Color(red: 0.13, green: 0.09, blue: 0.20))

                    if mainNavTab == 0 {
                        Text("Select the target application to begin your session.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 10) {
                            Image(systemName: "megaphone")
                                .foregroundStyle(Color(red: 0.52, green: 0.28, blue: 0.74))
                            Text("Fluorite External Is Best")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.62))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                        ForEach(games) { game in
