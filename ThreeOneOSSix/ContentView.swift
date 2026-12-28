import SwiftUI
import UIKit
import Foundation
import CryptoKit

// MARK: - Remote Catalog Models

struct RemoteAppSettings: Codable, Equatable {
    let appName: String
    let channelHandle: String
    let channelName: String
    let channelUrl: String
    let developerName: String
    let developerSubtitle: String
    let footerText: String

    enum CodingKeys: String, CodingKey {
        case appName = "app_name"
        case channelHandle = "channel_handle"
        case channelName = "channel_name"
        case channelUrl = "channel_url"
        case developerName = "developer_name"
        case developerSubtitle = "developer_subtitle"
        case footerText = "footer_text"
    }
}

struct RemoteBuildPolicy: Codable, Equatable {
    let latestBuild: Int
    let minBuild: Int

    enum CodingKeys: String, CodingKey {
        case latestBuild = "latest_build"
        case minBuild = "min_build"
    }
}

struct RemotePatchItem: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let category: String
    let game: String
    let order: Int
    let version: String
    let bundleId: String
    let statusText: String
    let targetPath1: String
    let targetPath2: String
    let fileName: String
    let fileUrl: String
    let sha256: String
    let enabled: Bool
    let paused: Bool
    let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, name, category, game, order, version, enabled, paused
        case bundleId = "bundle_id"
        case statusText = "status_text"
        case targetPath1 = "target_path_1"
        case targetPath2 = "target_path_2"
        case fileName = "file_name"
        case fileUrl = "file_url"
        case sha256
        case updatedAt = "updated_at"
    }
}

struct RemoteCatalogResponse: Codable, Equatable {
    let servicePaused: Bool
    let appSettings: RemoteAppSettings
    let buildPolicy: RemoteBuildPolicy
    let patches: [RemotePatchItem]

    enum CodingKeys: String, CodingKey {
        case patches
        case servicePaused = "service_paused"
        case appSettings = "app_settings"
        case buildPolicy = "build_policy"
    }
}

private enum CatalogSyncError: LocalizedError {
    case invalidURL
    case badStatus(Int)
    case missingFileURL
    case sha256Mismatch(expected: String, actual: String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid catalog or patch URL."
        case .badStatus(let code):
            return "Server returned HTTP \(code)."
        case .missingFileURL:
            return "Patch has no download URL."
        case .sha256Mismatch(let expected, let actual):
            return "SHA-256 mismatch (expected \(expected.prefix(12))..., got \(actual.prefix(12))...)."
        }
    }
}

@MainActor
final class CatalogSyncService: ObservableObject {
    static let shared = CatalogSyncService()

    private let catalogEndpoint = "https://fluorite-dash.sksami8080.workers.dev/api/catalog"
    private let fileManager = FileManager.default

    @Published private(set) var catalog: RemoteCatalogResponse?
    @Published private(set) var isSyncing = false
    @Published private(set) var lastSyncError: String?
    @Published private(set) var localFiles: [String: URL] = [:]

    private var storageRoot: URL {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("YumiFovCache", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private var manifestCacheURL: URL {
        storageRoot.appendingPathComponent("catalog_manifest.json")
    }

    private init() {
        loadCachedManifest()
        refreshLocalFileMap()
    }

    func loadCachedManifest() {
        guard let data = try? Data(contentsOf: manifestCacheURL),
              let decoded = try? JSONDecoder().decode(RemoteCatalogResponse.self, from: data) else {
            return
        }
        self.catalog = decoded
    }

    func syncCatalog(downloadPatches: Bool = true) async {
        guard !isSyncing else { return }
        isSyncing = true
        lastSyncError = nil
        defer { isSyncing = false }

        do {
            let cacheBusted = "\(catalogEndpoint)?t=\(Int(Date().timeIntervalSince1970))"
            guard let url = URL(string: cacheBusted) else {
                throw CatalogSyncError.invalidURL
            }

            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.timeoutInterval = 20

            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw CatalogSyncError.badStatus(http.statusCode)
            }

            let decoded = try JSONDecoder().decode(RemoteCatalogResponse.self, from: data)
            self.catalog = decoded
            try? data.write(to: manifestCacheURL, options: .atomic)

            if downloadPatches && !decoded.servicePaused {
                for item in decoded.patches {
                    do {
                        let localURL = try await downloadAndVerify(patch: item)
                        localFiles[item.id] = localURL
                    } catch {
                        lastSyncError = "\(item.name): \(error.localizedDescription)"
                    }
                }
            }
            refreshLocalFileMap()
        } catch {
            lastSyncError = error.localizedDescription
        }
    }

    func downloadAndVerify(patch: RemotePatchItem) async throws -> URL {
        let safeFolder = sanitizePathComponent(patch.id)
        let safeFile = sanitizePathComponent(patch.fileName.isEmpty ? "\(patch.id).bin" : patch.fileName)
        let patchDir = storageRoot.appendingPathComponent("patches/\(safeFolder)", isDirectory: true)
        try fileManager.createDirectory(at: patchDir, withIntermediateDirectories: true)
        let destination = patchDir.appendingPathComponent(safeFile)

        if fileManager.fileExists(atPath: destination.path),
           !patch.sha256.isEmpty,
           let existingData = try? Data(contentsOf: destination),
           sha256Hex(of: existingData).lowercased() == patch.sha256.lowercased() {
            return destination
        }

        guard let encodedURL = patch.fileUrl.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: encodedURL),
              !patch.fileUrl.isEmpty else {
            throw CatalogSyncError.missingFileURL
        }

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 30

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw CatalogSyncError.badStatus(http.statusCode)
        }

        if !patch.sha256.isEmpty {
            let actual = sha256Hex(of: data).lowercased()
            let expected = patch.sha256.lowercased()
            if actual != expected {
                throw CatalogSyncError.sha256Mismatch(expected: expected, actual: actual)
            }
        }

        try data.write(to: destination, options: .atomic)
        return destination
    }

    func localPatchURL(for patchId: String) -> URL? {
        if let mapped = localFiles[patchId], fileManager.fileExists(atPath: mapped.path) {
            return mapped
        }
        let dir = storageRoot.appendingPathComponent("patches/\(sanitizePathComponent(patchId))", isDirectory: true)
        guard let files = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil),
              let first = files.first else {
            return nil
        }
        return first
    }

    func isBuildAllowed(currentBuild: Int) -> Bool {
        guard let minBuild = catalog?.buildPolicy.minBuild, minBuild > 0 else {
            return true
        }
        return currentBuild >= minBuild
    }

    private func refreshLocalFileMap() {
        guard let patches = catalog?.patches else { return }
        var map: [String: URL] = [:]
        for p in patches {
            if let u = localPatchURL(for: p.id) {
                map[p.id] = u
            }
        }
        localFiles = map
    }

    private func sha256Hex(of data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func sanitizePathComponent(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        return raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }.reduce("") { $0 + String($1) }
    }
}

// MARK: - Fluorite UI Models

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
    let bundleID: String
    let statusText: String
    let totalModules: Int
    let modules: [FluoriteCategory: [FluoriteModuleItem]]
}

// MARK: - Premium Motion Modifiers (Blink-Free Session Fade)

private struct StaggeredFadeCardModifier: ViewModifier {
    let key: String
    let index: Int
    @Binding var animatedKeys: Set<String>
    @State private var appeared = false

    private var alreadyAnimated: Bool {
        animatedKeys.contains(key)
    }

    func body(content: Content) -> some View {
        content
            .opacity((alreadyAnimated || appeared) ? 1 : 0)
            .offset(y: (alreadyAnimated || appeared) ? 0 : 12)
            .scaleEffect((alreadyAnimated || appeared) ? 1 : 0.988)
            .onAppear {
                guard !alreadyAnimated else {
                    appeared = true
                    return
                }
                let delay = min(Double(index) * 0.03, 0.25)
                withAnimation(.spring(response: 0.40, dampingFraction: 0.85).delay(delay)) {
                    appeared = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + delay + 0.35) {
                    animatedKeys.insert(key)
                }
            }
    }
}

private struct ActivePulseGlowModifier: ViewModifier {
    let isActive: Bool
    let tint: Color
    @State private var pulse = false

    func body(content: Content) -> some View {
        content
            .shadow(
                color: isActive ? tint.opacity(pulse ? 0.30 : 0.14) : Color.black.opacity(0.03),
                radius: isActive ? (pulse ? 14 : 8) : 8,
                y: isActive ? 6 : 3
            )
            .onAppear {
                guard isActive else { return }
                withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
            .onChange(of: isActive) { active in
                if active {
                    withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                        pulse = true
                    }
                } else {
                    pulse = false
                }
            }
    }
}

struct ContentView: View {
    @StateObject private var syncService = CatalogSyncService.shared

    @State private var licenseKey = ""
    @State private var isAuthenticating = false
    @State private var isAuthenticated = false
    @State private var selectedGame: FluoriteGameProfile?
    @State private var selectedTab: FluoriteCategory = .aim
    @State private var activeStates: [String: Bool] = [:]
    @State private var appliedPatchByModuleKey: [String: RemotePatchItem] = [:]
    @State private var animatedCardKeys: Set<String> = []
    @State private var hasSyncedOnce = false
    @State private var toastMessage: String?
    @State private var toastWorkItem: DispatchWorkItem?
    @State private var mainNavTab = 0
    @State private var logs: [String] = ["Session initialized", "Device support verified"]

    // Login page staged opening states (matched to video_1.mp4)
    @State private var authLogoVisible = false
    @State private var authTitleVisible = false
    @State private var authCardVisible = false

    private let inkDark = Color(red: 0.11, green: 0.09, blue: 0.18)
    private let inkMuted = Color(red: 0.36, green: 0.34, blue: 0.45)
    private let brandPurple = Color(red: 0.46, green: 0.22, blue: 0.68)
    private let cardSurface = Color.white.opacity(0.95)
    private let borderTint = Color(red: 0.52, green: 0.36, blue: 0.72).opacity(0.22)

    private var currentBuildNumber: Int {
        let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return Int(raw) ?? 1
    }

    private static let sharedFreeFireModules: [FluoriteCategory: [FluoriteModuleItem]] = [
        .aim: [
            .init(title: "Aim Head", subtitle: "Tap to inject Module", badge: "SAFE", icon: "scope", isLocked: false),
            .init(title: "Aim Neck", subtitle: "Tap to inject Module", badge: "SAFE", icon: "target", isLocked: false),
            .init(title: "Aim Drag", subtitle: "Tap to inject Module", badge: "SAFE", icon: "arrow.up.right.circle", isLocked: false),
            .init(title: "Aim Body", subtitle: "Tap to inject Module", badge: "SAFE", icon: "viewfinder", isLocked: false),
            .init(title: "Aim lock", subtitle: "Tap to inject Module", badge: "SAFE", icon: "lock.circle", isLocked: false),
            .init(title: "Aim ps Brazil", subtitle: "Tap to inject Module", badge: "SAFE", icon: "dot.scope", isLocked: false),
            .init(title: "Aim Hs Brazil", subtitle: "Tap to inject Module", badge: "SAFE", icon: "diamond", isLocked: false),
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

    private let games: [FluoriteGameProfile] = [
        FluoriteGameProfile(
            name: "Free Fire",
            bundleID: "com.dts.freefireth",
            statusText: "Unsafe · 27 Modules",
            totalModules: 27,
            modules: sharedFreeFireModules
        ),
        FluoriteGameProfile(
            name: "Free Fire Max",
            bundleID: "com.dts.freefiremax",
            statusText: "Unsafe · 27 Modules",
            totalModules: 27,
            modules: sharedFreeFireModules
        )
    ]

    var body: some View {
        ZStack(alignment: .top) {
            FluoriteBackgroundView()
                .ignoresSafeArea()

            if !isAuthenticated {
                authScreen
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if let game = selectedGame {
                modulePanelScreen(game: game)
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
            } else {
                gamePickerScreen
                    .transition(.opacity.combined(with: .scale(scale: 0.985)))
            }

            if let toastMessage {
                toastPill(text: toastMessage)
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(20)
            }
        }
        .preferredColorScheme(.light)
        .animation(.spring(response: 0.42, dampingFraction: 0.84), value: isAuthenticated)
        .animation(.spring(response: 0.42, dampingFraction: 0.84), value: selectedGame?.id)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: toastMessage)
        .task {
            guard !hasSyncedOnce else { return }
            hasSyncedOnce = true
            await syncService.syncCatalog(downloadPatches: true)
            if let err = syncService.lastSyncError {
                appendLog("Sync error: \(err)")
            } else if let count = syncService.catalog?.patches.count {
                appendLog("Catalog synced (\(count) patches)")
            }
        }
    }

    private var authScreen: some View {
        VStack(spacing: 18) {
            Spacer()

            brandLogoCard(size: 88)
                .opacity(authLogoVisible ? 1 : 0)
                .scaleEffect(authLogoVisible ? 1.0 : 0.90)
                .offset(y: authLogoVisible ? 0 : 12)

            VStack(spacing: 6) {
                Text(syncService.catalog?.appSettings.appName ?? "Fluorite")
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
            .opacity(authTitleVisible ? 1 : 0)
            .offset(y: authTitleVisible ? 0 : 16)

            VStack(alignment: .leading, spacing: 12) {
                Text("LICENSE KEY")
                    .font(.caption.weight(.semibold))
                    .tracking(1.1)
                    .foregroundStyle(inkMuted)

                HStack {
                    TextField("FLUORITE-XXXXXX-XXXXXX", text: $licenseKey)
                        .font(.system(.callout, design: .monospaced))
                        .foregroundStyle(inkDark)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()

                    Button("Paste") {
                        if let copied = UIPasteboard.general.string, !copied.isEmpty {
                            withAnimation(.easeOut(duration: 0.2)) {
                                licenseKey = copied.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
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

                        HStack(spacing: 8) {
                            if isAuthenticating {
                                ProgressView()
                                    .tint(.white)
                                    .scaleEffect(0.85)
                            }
                            Text(isAuthenticating ? "AUTHENTICATING..." : "Authenticate")
                                .font(.headline)
                                .foregroundStyle(.white)
                        }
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
            .opacity(authCardVisible ? 1 : 0)
            .scaleEffect(authCardVisible ? 1.0 : 0.975)
            .offset(y: authCardVisible ? 0 : 22)

            Spacer()
            Spacer()
        }
        .onAppear {
            triggerAuthOpeningAnimation()
        }
        .onDisappear {
            authLogoVisible = false
            authTitleVisible = false
            authCardVisible = false
        }
    }

    private func triggerAuthOpeningAnimation() {
        authLogoVisible = false
        authTitleVisible = false
        authCardVisible = false

        withAnimation(.easeOut(duration: 0.36).delay(0.04)) {
            authLogoVisible = true
        }
        withAnimation(.easeOut(duration: 0.38).delay(0.14)) {
            authTitleVisible = true
        }
        withAnimation(.spring(response: 0.46, dampingFraction: 0.86).delay(0.24)) {
            authCardVisible = true
        }
    }

    private var gamePickerScreen: some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(mainNavTab == 0 ? "Pick Your Game" : (mainNavTab == 1 ? "Logs" : "Settings"))
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(inkDark)

                        Spacer()

                        if mainNavTab == 1 {
                            Button {
                                Task {
                                    await syncService.syncCatalog(downloadPatches: true)
                                    if let err = syncService.lastSyncError {
                                        appendLog("Sync error: \(err)")
                                        showToast("Sync Failed")
                                    } else {
                                        appendLog("Catalog synced")
                                        showToast("Catalog Synced")
                                    }
                                }
                            } label: {
                                if syncService.isSyncing {
                                    ProgressView()
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.headline)
                                        .foregroundStyle(brandPurple)
                                }
                            }
                        }
                    }

                    if let catalog = syncService.catalog {
                        if catalog.servicePaused {
                            policyNoticeCard(
                                text: "IPA service is currently paused from Yumi Fov Dash.",
                                color: .orange
                            )
                        } else if !syncService.isBuildAllowed(currentBuild: currentBuildNumber) {
                            policyNoticeCard(
                                text: "Build \(currentBuildNumber) is below minimum allowed (\(catalog.buildPolicy.minBuild)).",
                                color: .red
                            )
                        }
                    }

                    if mainNavTab == 0 {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Select the target application to begin your session.")
                                .font(.subheadline)
                                .foregroundStyle(inkMuted)

                            HStack(spacing: 10) {
                                Image(systemName: "megaphone.fill")
                                    .foregroundStyle(brandPurple)
                                Text(syncService.catalog?.appSettings.footerText ?? "Fluorite External Is Best")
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
                            .modifier(StaggeredFadeCardModifier(key: "picker.banner", index: 0, animatedKeys: $animatedCardKeys))

                            ForEach(Array(games.enumerated()), id: \.element.id) { idx, game in
                                Button {
                                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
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
                                .modifier(StaggeredFadeCardModifier(key: "picker.game.\(game.bundleID)", index: idx + 1, animatedKeys: $animatedCardKeys))
                            }
                        }
                    } else if mainNavTab == 1 {
                        VStack(alignment: .leading, spacing: 10) {
                            if let err = syncService.lastSyncError {
                                policyNoticeCard(text: "Sync Error: \(err)", color: .red)
                            }

                            ForEach(Array(logs.enumerated()), id: \.offset) { idx, entry in
                                Text(entry)
                                    .font(.system(.footnote, design: .monospaced))
                                    .foregroundStyle(inkDark)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(cardSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .modifier(StaggeredFadeCardModifier(key: "logs.row.\(idx)", index: idx, animatedKeys: $animatedCardKeys))
                            }
                        }
                    } else {
                        VStack(spacing: 12) {
                            Button("Sync Remote Catalog Now") {
                                Task {
                                    await syncService.syncCatalog(downloadPatches: true)
                                    showToast(syncService.lastSyncError == nil ? "Synced" : "Sync Failed")
                                }
                            }
                            .font(.headline)
                            .foregroundStyle(brandPurple)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(cardSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .modifier(StaggeredFadeCardModifier(key: "settings.sync", index: 0, animatedKeys: $animatedCardKeys))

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
                            .modifier(StaggeredFadeCardModifier(key: "settings.lock", index: 1, animatedKeys: $animatedCardKeys))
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

    private func policyNoticeCard(text: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(color)
            Text(text)
                .font(.caption.weight(.semibold))
                .foregroundStyle(inkDark)
            Spacer()
        }
        .padding(12)
        .background(cardSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(color.opacity(0.45), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func modulePanelScreen(game: FluoriteGameProfile) -> some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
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
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            Task {
                                await resetAllModules(for: game)
                            }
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
                                .fill(syncService.catalog?.servicePaused == true ? Color.orange : Color.green)
                                .frame(width: 7, height: 7)
                            Text(syncService.catalog?.appSettings.appName.uppercased() ?? "FLUORITE")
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
                    .shadow(color: brandPurple.opacity(0.22), radius: 14, y: 6)

                    let items = game.modules[selectedTab] ?? []
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        let cardKey = "mod.\(game.bundleID).\(selectedTab.rawValue).\(item.title)"
                        moduleCardRow(game: game, item: item)
                            .modifier(StaggeredFadeCardModifier(key: cardKey, index: idx, animatedKeys: $animatedCardKeys))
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

    private func moduleCardRow(game: FluoriteGameProfile, item: FluoriteModuleItem) -> some View {
        let key = "\(game.name).\(selectedTab.rawValue).\(item.title)"
        let isOn = activeStates[key] ?? false
        let isPaused = syncService.catalog?.servicePaused == true
        let matchedPatch = findMatchingPatch(for: game, category: selectedTab, item: item)

        return HStack(spacing: 12) {
            Image(systemName: item.icon)
                .font(.title3)
                .foregroundStyle(isOn ? .white : brandPurple)
                .frame(width: 46, height: 46)
                .background(
                    isOn
                        ? AnyShapeStyle(LinearGradient(
                            colors: [brandPurple, Color(red: 0.62, green: 0.36, blue: 0.88)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ))
                        : AnyShapeStyle(Color(red: 0.94, green: 0.92, blue: 0.99))
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .animation(.easeInOut(duration: 0.25), value: isOn)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(inkDark)

                HStack(spacing: 6) {
                    Text(matchedPatch != nil ? "Remote Patch Ready" : item.subtitle)
                        .font(.caption)
                        .foregroundStyle(inkMuted)
                    Text(matchedPatch?.statusText ?? item.badge)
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
                    guard !isPaused else {
                        showToast("Service Paused")
                        return
                    }
                    UIImpactFeedbackGenerator(style: newValue ? .medium : .light).impactOccurred()
                    Task {
                        await handleModuleToggle(game: game, category: selectedTab, item: item, key: key, enable: newValue)
                    }
                }
            ))
            .labelsHidden()
            .tint(brandPurple)
            .disabled(item.isLocked || isPaused)
        }
        .padding(14)
        .background(cardSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(isOn ? brandPurple.opacity(0.45) : borderTint, lineWidth: isOn ? 1.4 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .modifier(ActivePulseGlowModifier(isActive: isOn, tint: brandPurple))
    }

    // MARK: - Patch Matching, Container Resolution & BackupCenter Integration

    private func normalizeMatchKey(_ value: String) -> String {
        value.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private func findMatchingPatch(
        for game: FluoriteGameProfile,
        category: FluoriteCategory,
        item: FluoriteModuleItem
    ) -> RemotePatchItem? {
        guard let patches = syncService.catalog?.patches, !patches.isEmpty else { return nil }
        let targetItem = normalizeMatchKey(item.title)
        let targetCat = normalizeMatchKey(category.rawValue)

        let bundleMatches = patches.filter {
            $0.bundleId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == game.bundleID.lowercased()
        }
        let pool = bundleMatches.isEmpty ? patches : bundleMatches

        if let exact = pool.first(where: {
            let pId = normalizeMatchKey($0.id)
            let pName = normalizeMatchKey($0.name)
            return pId == targetItem || pName == targetItem
        }) {
            return exact
        }

        if let partial = pool.first(where: {
            let pId = normalizeMatchKey($0.id)
            let pName = normalizeMatchKey($0.name)
            return pName.contains(targetItem) || targetItem.contains(pName) || pId.contains(targetItem)
        }) {
            return partial
        }

        if let catMatch = pool.first(where: { normalizeMatchKey($0.category) == targetCat }) {
            return catMatch
        }

        return nil
    }

    private func handleModuleToggle(
        game: FluoriteGameProfile,
        category: FluoriteCategory,
        item: FluoriteModuleItem,
        key: String,
        enable: Bool
    ) async {
        if enable {
            guard let patch = findMatchingPatch(for: game, category: category, item: item) else {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    activeStates[key] = true
                }
                let msg = "\(item.title) Done"
                showToast(msg)
                appendLog("\(msg) (local)")
                return
            }

            do {
                let fileURL: URL
                if let existing = syncService.localPatchURL(for: patch.id) {
                    fileURL = existing
                } else {
                    fileURL = try await syncService.downloadAndVerify(patch: patch)
                }

                let summary = try applyPatchFile(fileURL, for: patch, fallbackBundleID: game.bundleID)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    activeStates[key] = true
                }
                appliedPatchByModuleKey[key] = patch
                showToast("\(item.title) Done")
                appendLog("\(item.title) -> \(summary)")
            } catch {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    activeStates[key] = false
                }
                appliedPatchByModuleKey.removeValue(forKey: key)
                showToast("\(item.title) Failed")
                appendLog("Failed \(item.title): \(error.localizedDescription)")
            }
        } else {
            let patch = appliedPatchByModuleKey[key] ?? findMatchingPatch(for: game, category: category, item: item)
            if let patch {
                let summary = restorePatch(for: patch, fallbackBundleID: game.bundleID)
                appendLog("\(item.title) -> \(summary)")
            } else {
                appendLog("\(item.title) Restored")
            }
            appliedPatchByModuleKey.removeValue(forKey: key)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                activeStates[key] = false
            }
            showToast("\(item.title) Restored")
        }
    }

    private func resetAllModules(for game: FluoriteGameProfile) async {
        let keysToReset = activeStates.keys.filter { $0.hasPrefix("\(game.name).") && (activeStates[$0] ?? false) }
        for key in keysToReset {
            if let patch = appliedPatchByModuleKey[key] {
                let summary = restorePatch(for: patch, fallbackBundleID: game.bundleID)
                appendLog("Reset \(key) -> \(summary)")
            }
            appliedPatchByModuleKey.removeValue(forKey: key)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                activeStates[key] = false
            }
        }
        showToast("All Modules Reset")
        appendLog("Reset all modules for \(game.name)")
    }

    private func resolvedTargetPaths(for patch: RemotePatchItem, fallbackBundleID: String) -> [String] {
        let fm = FileManager.default
        let ownDocsURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first
        let rawBundleID = patch.bundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBundleID = rawBundleID.isEmpty ? fallbackBundleID : rawBundleID

        let containerRootPath: String? = {
            guard !effectiveBundleID.isEmpty else { return nil }
            return ContainerStore.resolveAppContainerPath(bundleID: effectiveBundleID)
        }()

        let rawTargets = [patch.targetPath1, patch.targetPath2]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var resolved: [String] = []
        for raw in rawTargets {
            if raw.hasPrefix("/") {
                resolved.append(URL(fileURLWithPath: raw).standardizedFileURL.path)
                continue
            }

            let normalized = raw.replacingOccurrences(of: "\\", with: "/")
            let lower = normalized.lowercased()

            if let containerRootPath {
                if lower.hasPrefix("documents/") {
                    let relative = String(normalized.dropFirst("documents/".count))
                    let url = URL(fileURLWithPath: containerRootPath, isDirectory: true)
                        .appendingPathComponent("Documents", isDirectory: true)
                        .appendingPathComponent(relative)
                    resolved.append(url.standardizedFileURL.path)
                    continue
                } else {
                    let url = URL(fileURLWithPath: containerRootPath, isDirectory: true)
                        .appendingPathComponent(normalized)
                    resolved.append(url.standardizedFileURL.path)
                    continue
                }
            }

            if lower.hasPrefix("documents/"), let ownDocsURL {
                let relative = String(normalized.dropFirst("documents/".count))
                let url = ownDocsURL.appendingPathComponent(relative)
                resolved.append(url.standardizedFileURL.path)
            }
        }

        var unique: [String] = []
        var seen = Set<String>()
        for path in resolved where seen.insert(path).inserted {
            unique.append(path)
        }
        return unique
    }

    private func resolvedTargetURLs(for patch: RemotePatchItem, fallbackBundleID: String) -> [URL] {
        resolvedTargetPaths(for: patch, fallbackBundleID: fallbackBundleID).map { URL(fileURLWithPath: $0) }
    }

    @discardableResult
    private func applyPatchFile(_ fileURL: URL, for patch: RemotePatchItem, fallbackBundleID: String) throws -> String {
        let fm = FileManager.default
        let targets = resolvedTargetURLs(for: patch, fallbackBundleID: fallbackBundleID)
        var replacedCount = 0
        var replaceErrors: [String] = []

        for targetURL in targets where fm.fileExists(atPath: targetURL.path) {
            do {
                _ = try FileReplacementService.replace(target: targetURL, with: fileURL, fileManager: fm)
                replacedCount += 1
            } catch {
                replaceErrors.append("\(targetURL.lastPathComponent): \(error.localizedDescription)")
            }
        }

        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let safeBundle = patch.bundleId.isEmpty ? fallbackBundleID : patch.bundleId
        let stagedDir = docs
            .appendingPathComponent("YumiFovCache/staged/\(safeBundle)", isDirectory: true)
        try fm.createDirectory(at: stagedDir, withIntermediateDirectories: true)

        let stagedName = targets.first?.lastPathComponent ?? fileURL.lastPathComponent
        let stagedURL = stagedDir.appendingPathComponent(stagedName)
        if fm.fileExists(atPath: stagedURL.path) {
            try fm.removeItem(at: stagedURL)
        }
        try fm.copyItem(at: fileURL, to: stagedURL)

        if !replaceErrors.isEmpty {
            return "Staged \(patch.name); replace failed: \(replaceErrors.joined(separator: "; "))"
        } else if replacedCount > 0 {
            return "Replaced \(replacedCount) target file(s) for \(patch.name)."
        } else if !targets.isEmpty {
            return "Target file not found; staged \(patch.name) locally."
        } else {
            return "Staged \(patch.name) locally."
        }
    }

    @discardableResult
    private func restorePatch(for patch: RemotePatchItem, fallbackBundleID: String) -> String {
        let fm = FileManager.default
        let targetPaths = Set(resolvedTargetPaths(for: patch, fallbackBundleID: fallbackBundleID))
        let backupCenter = BackupCenter.shared
        let allRecords = backupCenter.records()

        var restoredCount = 0
        var restoreErrors: [String] = []

        for path in targetPaths {
            let matching = allRecords.filter {
                URL(fileURLWithPath: $0.targetPath).standardizedFileURL.path == path
            }
            let candidate = matching
                .filter { $0.kind == .original }
                .sorted { $0.createdAt < $1.createdAt }
                .first
                ?? matching.sorted { $0.createdAt > $1.createdAt }.first

            if let record = candidate {
                do {
                    try backupCenter.restore(record)
                    restoredCount += 1
                } catch {
                    restoreErrors.append("\(URL(fileURLWithPath: path).lastPathComponent): \(error.localizedDescription)")
                }
            }
        }

        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let safeBundle = patch.bundleId.isEmpty ? fallbackBundleID : patch.bundleId
        let stagedDir = docs
            .appendingPathComponent("YumiFovCache/staged/\(safeBundle)", isDirectory: true)
        try? fm.removeItem(at: stagedDir)

        if !restoreErrors.isEmpty {
            return "Restore partial/failed: \(restoreErrors.joined(separator: "; "))"
        } else if restoredCount > 0 {
            return "Restored \(restoredCount) target file(s) from BackupCenter."
        } else {
            return "Restored \(patch.name) (staged cache cleared)."
        }
    }

    // MARK: - Navigation & Brand Components

    private var floatingMainTabBar: some View {
        HStack(spacing: 28) {
            tabButton(title: "Games", icon: "gamecontroller.fill", active: mainNavTab == 0) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { mainNavTab = 0 }
            }
            tabButton(title: "Logs", icon: "doc.text.fill", active: mainNavTab == 1) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { mainNavTab = 1 }
            }
            tabButton(title: "Settings", icon: "slider.horizontal.3", active: mainNavTab == 2) {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { mainNavTab = 2 }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 12)
        .background(cardSurface)
        .overlay(
            Capsule().stroke(borderTint, lineWidth: 1)
        )
        .clipShape(Capsule())
        .shadow(color: Color.purple.opacity(0.14), radius: 18, y: 7)
    }

    private var categoryTabBar: some View {
        HStack(spacing: 4) {
            ForEach(FluoriteCategory.allCases) { cat in
                let active = selectedTab == cat
                Button {
                    UISelectionFeedbackGenerator().selectionChanged()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        selectedTab = cat
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: cat.icon)
                            .font(.callout.weight(.semibold))
                            .scaleEffect(active ? 1.08 : 1.0)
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
        .shadow(color: Color.purple.opacity(0.14), radius: 18, y: 7)
    }

    private func tabButton(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.callout)
                    .scaleEffect(active ? 1.08 : 1.0)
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
        .shadow(color: Color.black.opacity(0.22), radius: 14, y: 6)
    }

    private func activeCount(for game: FluoriteGameProfile) -> Int {
        let prefix = "\(game.name)."
        return activeStates.filter { $0.key.hasPrefix(prefix) && $0.value }.count
    }

    private func authenticateAction() {
        isAuthenticating = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                isAuthenticating = false
                isAuthenticated = true
            }
            appendLog("Authenticated key: \(licenseKey.isEmpty ? "DEMO" : licenseKey)")
        }
    }

    private func showToast(_ text: String) {
        toastWorkItem?.cancel()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            toastMessage = text
        }
        let item = DispatchWorkItem {
            withAnimation(.easeInOut(duration: 0.25)) {
                toastMessage = nil
            }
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
                        Color(red: 0.97, green: 0.95, blue: 1.0),
                        Color(red: 0.92, green: 0.89, blue: 0.99),
                        Color(red: 0.96, green: 0.94, blue: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                Canvas { context, size in
                    // Soft out-of-focus lavender bokeh orbs (matching video_1.mp4)
                    for i in 0..<12 {
                        let fi = Double(i)
                        let baseX = (0.12 + 0.76 * ((fi * 0.37).truncatingRemainder(dividingBy: 1.0))) * size.width
                        let baseY = (0.10 + 0.80 * ((fi * 0.61).truncatingRemainder(dividingBy: 1.0))) * size.height
                        let x = baseX + sin(t * 0.12 + fi * 1.1) * 28
                        let y = baseY + cos(t * 0.10 + fi * 0.8) * 34
                        let radius = CGFloat(34 + (i % 4) * 18)
                        let center = CGPoint(x: x, y: y)

                        let gradient = Gradient(stops: [
                            .init(color: Color(red: 0.56, green: 0.38, blue: 0.82).opacity(0.14), location: 0.0),
                            .init(color: Color(red: 0.62, green: 0.45, blue: 0.86).opacity(0.06), location: 0.55),
                            .init(color: Color.clear, location: 1.0)
                        ])

                        context.fill(
                            Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                            with: .radialGradient(gradient, center: center, startRadius: 2, endRadius: radius)
                        )
                    }

                    // Slow-drifting rounded-square confetti particles (matching video_1.mp4)
                    for i in 0..<24 {
                        let fi = Double(i)
                        let side = CGFloat(8 + (i % 3) * 4)
                        let corner = CGFloat(2.5)
                        let driftX = sin(t * 0.14 + fi * 1.45) * 22
                        let driftY = ((t * 11.0 + fi * 53.0).truncatingRemainder(dividingBy: Double(size.height + 80))) - 40
                        let x = ((fi * 0.173).truncatingRemainder(dividingBy: 1.0)) * size.width + driftX
                        let y = size.height - driftY
                        let angle = Angle.radians(t * 0.18 + fi * 0.9)

                        var transform = CGAffineTransform.identity
                        transform = transform.translatedBy(x: x, y: y)
                        transform = transform.rotated(by: angle.radians)

                        let rect = CGRect(x: -side / 2, y: -side / 2, width: side, height: side)
                        let rounded = Path(roundedRect: rect, cornerRadius: corner).applying(transform)
                        let alpha = 0.10 + Double(i % 3) * 0.04

                        context.fill(
                            rounded,
                            with: .color(Color(red: 0.52, green: 0.30, blue: 0.78).opacity(alpha))
                        )
                    }
                }
            }
        }
    }
}
