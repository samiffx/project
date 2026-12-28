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
        let shaPrefix = String(patch.sha256.lowercased().prefix(12))
        let safeFile = sanitizePathComponent(patch.fileName.isEmpty ? "\(patch.id).bin" : patch.fileName)
        let patchDir = storageRoot.appendingPathComponent("patches/\(safeFolder)", isDirectory: true)
        try fileManager.createDirectory(at: patchDir, withIntermediateDirectories: true)
        let destination = patchDir.appendingPathComponent(shaPrefix.isEmpty ? safeFile : "\(shaPrefix)_\(safeFile)")

        if fileManager.fileExists(atPath: destination.path),
           !patch.sha256.isEmpty,
           let existingData = try? Data(contentsOf: destination),
           sha256Hex(of: existingData).lowercased() == patch.sha256.lowercased() {
            return destination
        }

        let sep = patch.fileUrl.contains("?") ? "&" : "?"
        let busted = patch.fileUrl.isEmpty ? "" : "\(patch.fileUrl)\(sep)cb=\(Int(Date().timeIntervalSince1970))"
        guard let encodedURL = busted.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: encodedURL),
              !busted.isEmpty else {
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

    func localPatchURL(for patch: RemotePatchItem) -> URL? {
        let candidate = localFiles[patch.id] ?? {
            let dir = storageRoot.appendingPathComponent("patches/\(sanitizePathComponent(patch.id))", isDirectory: true)
            guard let files = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
                return nil
            }
            return files.first
        }()

        guard let fileURL = candidate, fileManager.fileExists(atPath: fileURL.path) else {
            return nil
        }

        if !patch.sha256.isEmpty {
            guard let data = try? Data(contentsOf: fileURL),
                  sha256Hex(of: data).lowercased() == patch.sha256.lowercased() else {
                return nil
            }
        }
        return fileURL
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
            if let u = localPatchURL(for: p) {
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

// MARK: - Theme Persistence Helpers

private enum ThemeStorage {
    static let hexKey = "fluorite_saved_theme_hex_v1"
    static let expiresKey = "fluorite_license_expires_epoch_v1"
    static let lastCheckKey = "fluorite_license_last_check_epoch_v1"
    static let defaultHex = "7538AD"

    static func loadSavedColor() -> Color {
        let hex = UserDefaults.standard.string(forKey: hexKey) ?? defaultHex
        return Color(hex: hex) ?? Color(red: 0.46, green: 0.22, blue: 0.68)
    }

    static func saveColor(_ color: Color) {
        UserDefaults.standard.set(color.toHexString(), forKey: hexKey)
    }

    static func loadExpiryDate() -> Date {
        let saved = UserDefaults.standard.double(forKey: expiresKey)
        if saved > 0 {
            return Date(timeIntervalSince1970: saved)
        }
        let expiry = Date().addingTimeInterval(30 * 86400)
        UserDefaults.standard.set(expiry.timeIntervalSince1970, forKey: expiresKey)
        return expiry
    }

    static func loadLastCheckDate() -> Date {
        let saved = UserDefaults.standard.double(forKey: lastCheckKey)
        if saved > 0 {
            return Date(timeIntervalSince1970: saved)
        }
        let now = Date()
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: lastCheckKey)
        return now
    }

    static func updateLastCheckNow() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastCheckKey)
    }
}

private extension Color {
    init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6, let intVal = UInt64(cleaned, radix: 16) else { return nil }
        let r = Double((intVal >> 16) & 0xFF) / 255.0
        let g = Double((intVal >> 8) & 0xFF) / 255.0
        let b = Double(intVal & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    func toHexString() -> String {
        let ui = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        guard ui.getRed(&r, green: &g, blue: &b, alpha: &a) else {
            return ThemeStorage.defaultHex
        }
        return String(
            format: "%02X%02X%02X",
            Int(max(0, min(255, r * 255))),
            Int(max(0, min(255, g * 255))),
            Int(max(0, min(255, b * 255)))
        )
    }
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

    @State private var savedThemeColor: Color = ThemeStorage.loadSavedColor()
    @State private var draftThemeColor: Color = ThemeStorage.loadSavedColor()

    @State private var licenseExpiresAt: Date = ThemeStorage.loadExpiryDate()
    @State private var lastCheckAt: Date = ThemeStorage.loadLastCheckDate()
    @State private var nowTick: Date = Date()

    @State private var authLogoVisible = false
    @State private var authTitleVisible = false
    @State private var authCardVisible = false

    private let inkDark = Color(red: 0.11, green: 0.09, blue: 0.18)
    private let inkMuted = Color(red: 0.36, green: 0.34, blue: 0.45)
    private let cardSurface = Color.white.opacity(0.95)

    private var brandPurple: Color { savedThemeColor }
    private var borderTint: Color { savedThemeColor.opacity(0.24) }

    private var telegramChatURL: URL {
        URL(string: "https://t.me/samiffz")!
    }

    private var telegramHandleText: String {
        "@samiffz"
    }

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
            FluoriteBackgroundView(accentColor: savedThemeColor)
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
                    .transition(.opacity.combined(with: .scale(scale: 
