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

    private let inkDark = Color(red: 0.11, green: 0.09, blue: 0.18)
    private let inkMuted = Color(red: 0.36, green: 0.34, blue: 0.45)
    private let brandPurple = Color(red: 0.46, green: 0.22, blue: 0.68)
    private let cardSurface = Color.white.opacity(0.95)
    private let borderTint = Color(red: 0.52, green: 0.36, blue: 0.72).opacity(0.22)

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

            brandLogoCard(size: 88)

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
                            licenseKey = copied.trimmingCharacters(in: .whitespacesAndNewlines)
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
            .background(cardSurface)
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(borderTint, lineWidth: 1)
            )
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
                        .foregroundStyle(inkDark)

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

                        ForEach(games) { game in
                            Button {
                                selectedGame = game
                                selectedTab = game.modules.keys.contains(.aim) ? .aim : .skins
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
                            .buttonStyle(.plain)
                        }
                    } else if mainNavTab == 1 {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(logs.indices, id: \.self) { idx in
                                Text(logs[idx])
                                    .font(.system(.footnote, design: .monospaced))
                                    .foregroundStyle(inkDark)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(cardSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    } else {
                        VStack(spacing: 12) {
                            Button("Lock / Sign Out Key") {
                                isAuthenticated = false
                                selectedGame = nil
                            }
                            .font(.headline)
                            .foregroundStyle(inkDark)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(cardSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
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
                            selectedGame = nil
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.headline.weight(.semibold))
                                .frame(width: 40, height: 40)
                                .background(cardSurface)
                                .clipShape(Circle())
                        }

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
                            activeStates.removeAll()
                            showToast("All Modules Reset")
                            appendLog("Reset all modules for \(game.name)")
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.headline.weight(.semibold))
                                .foregroundStyle(Color(red: 0.72, green: 0.16, blue: 0.25))
                                .frame(width: 40, height: 40)
                                .background(cardSurface)
                                .clipShape(Circle())
                        }
                    }
                    .foregroundStyle(inkDark)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(selectedTab.rawValue) Modules")
                            .font(.title.weight(.bold))
                            .foregroundStyle(.white)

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
                    ForEach(items) { item in
                        moduleCardRow(gameName: game.name, item: item)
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
                .foregroundStyle(brandPurple)
                .frame(width: 46, height: 46)
                .background(Color(red: 0.94, green: 0.92, blue: 0.99))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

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
                        showToast("\(item.title) Locked")
                        return
                    }
                    activeStates[key] = newValue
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
                .stroke(borderTint, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: Color.black.opacity(0.03), radius: 8, y: 3)
    }

    private var floatingMainTabBar: some View {
        HStack(spacing: 28) {
            tabButton(title: "Games", icon: "gamecontroller.fill", active: mainNavTab == 0) { mainNavTab = 0 }
            tabButton(title: "Logs", icon: "doc.text.fill", active: mainNavTab == 1) { mainNavTab = 1 }
            tabButton(title: "Settings", icon: "slider.horizontal.3", active: mainNavTab == 2) { mainNavTab = 2 }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 12)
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
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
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
                    .background(active ? Color(red: 0.92, green: 0.88, blue: 0.99) : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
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

    private func tabButton(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.callout)
                Text(title)
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(active ? brandPurple : inkMuted)
        }
        .buttonStyle(.plain)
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
        isAuthenticating = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            isAuthenticating = false
            isAuthenticated = true
            appendLog("Authenticated key: \(licenseKey.isEmpty ? "DEMO" : licenseKey)")
        }
    }

    private func showToast(_ text: String) {
        toastWorkItem?.cancel()
        toastMessage = text
        let item = DispatchWorkItem {
            toastMessage = nil
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: item)
    }

    private func appendLog(_ line: String) {
        logs.insert(line, at: 0)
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
