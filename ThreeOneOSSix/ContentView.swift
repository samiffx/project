import SwiftUI
import UIKit
import Foundation
import Combine
import CryptoKit
import Security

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
    let stateVersion: Int?
    let appSettings: RemoteAppSettings
    let buildPolicy: RemoteBuildPolicy
    let patches: [RemotePatchItem]

    enum CodingKeys: String, CodingKey {
        case patches
        case servicePaused = "service_paused"
        case stateVersion = "state_version"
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

// MARK: - Simple Website Key Login Service

struct LicenseVerifyResponse: Codable {
    let ok: Bool
    let error: String?
    let expiresAt: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case ok, error
        case expiresAt = "expires_at"
    }
}

private enum KeychainHelper {
    static func save(_ value: String, account: String) {
        guard let data = value.data(using: .utf8) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "YumiFovLicense",
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "YumiFovLicense",
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "YumiFovLicense",
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

@MainActor
final class LicenseAuthService {
    static let shared = LicenseAuthService()
    private let verifyEndpoint = "https://yumifov-key-api.sksami8080.workers.dev/api/verify"

    var deviceID: String {
        if let saved = KeychainHelper.load(account: "device_id"), !saved.isEmpty {
            return saved
        }
        let id = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
        KeychainHelper.save(id, account: "device_id")
        return id
    }

    func verify(key: String) async throws -> Date {
        let cleanKey = key.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !cleanKey.isEmpty, let url = URL(string: verifyEndpoint) else {
            throw NSError(domain: "License", code: 400, userInfo: [NSLocalizedDescriptionKey: "Enter a license key."])
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "key": cleanKey,
            "hwid": deviceID
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        let decoded = try? JSONDecoder().decode(LicenseVerifyResponse.self, from: data)

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(domain: "License", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: decoded?.error ?? "Invalid key."])
        }

        guard let result = decoded, result.ok else {
            throw NSError(domain: "License", code: 403, userInfo: [NSLocalizedDescriptionKey: decoded?.error ?? "Invalid key."])
        }

        KeychainHelper.save(cleanKey, account: "saved_key")

        if let rawExp = result.expiresAt, rawExp > 0 {
            let sec = rawExp > 1_000_000_000_000 ? rawExp / 1000.0 : rawExp
            return Date(timeIntervalSince1970: sec)
        }
        return Date().addingTimeInterval(30 * 86400)
    }

    func saveKey(_ key: String) {
        let clean = key.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if !clean.isEmpty { KeychainHelper.save(clean, account: "saved_key") }
    }

    func savedKey() -> String? {
        KeychainHelper.load(account: "saved_key")
    }

    func clearSavedKey() {
        KeychainHelper.delete(account: "saved_key")
        ThemeStorage.clearLicenseMetadata()
    }
}

// MARK: - Catalog Sync Service

@MainActor
final class CatalogSyncService: ObservableObject {
    static let shared = CatalogSyncService()

    private let catalogEndpoint = "https://yumi-files-update.sksami8080.workers.dev/api/catalog"
    private let fileManager = FileManager.default

    @Published private(set) var catalog: RemoteCatalogResponse?
    @Published private(set) var isSyncing = false
    @Published private(set) var lastSyncError: String?
    @Published private(set) var localFiles: [String: URL] = [:]
    @Published private(set) var lastUpdatedCount: Int = 0

    private var lastSyncAt: Date = .distantPast
    private var backgroundDownloadTask: Task<Void, Never>?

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

    func syncCatalog(downloadPatches: Bool = true, forceRefresh: Bool = true, minInterval: TimeInterval = 0) async {
        if minInterval > 0, Date().timeIntervalSince(lastSyncAt) < minInterval {
            return
        }
        guard !isSyncing else { return }
        isSyncing = true
        lastSyncError = nil
        lastUpdatedCount = 0
        defer { isSyncing = false }

        do {
            let nonce = "\(Int(Date().timeIntervalSince1970 * 1000))_\(Int.random(in: 1000...9999))"
            let cacheBusted = "\(catalogEndpoint)?t=\(nonce)"
            guard let url = URL(string: cacheBusted) else {
                throw CatalogSyncError.invalidURL
            }

            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.timeoutInterval = 12
            request.setValue("no-cache, no-store, must-revalidate", forHTTPHeaderField: "Cache-Control")
            request.setValue("no-cache", forHTTPHeaderField: "Pragma")

            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw CatalogSyncError.badStatus(http.statusCode)
            }

            let decoded = try JSONDecoder().decode(RemoteCatalogResponse.self, from: data)
            self.catalog = decoded
            self.lastSyncAt = Date()
            try? data.write(to: manifestCacheURL, options: .atomic)
            refreshLocalFileMap()

            if decoded.servicePaused {
                backgroundDownloadTask?.cancel()
                lastSyncError = "Service paused from remote catalog."
                return
            }

            if downloadPatches {
                schedulePatchDownloads(patches: decoded.patches, forceRefresh: forceRefresh)
            }
        } catch {
            lastSyncError = error.localizedDescription
        }
    }

    private func schedulePatchDownloads(patches: [RemotePatchItem], forceRefresh: Bool) {
        backgroundDownloadTask?.cancel()
        backgroundDownloadTask = Task { [weak self] in
            guard let self else { return }
            var updated = 0
            var patchErrors: [String] = []
            var updatedMap = self.localFiles

            let activePatches = patches.filter { $0.enabled && !$0.paused }
            await withTaskGroup(of: (String, String, Result<URL, Error>).self) { group in
                for item in activePatches {
                    group.addTask {
                        do {
                            let localURL = try await self.downloadAndVerify(patch: item, forceRefresh: forceRefresh)
                            return (item.id, item.name, .success(localURL))
                        } catch {
                            return (item.id, item.name, .failure(error))
                        }
                    }
                }

                for await (id, name, result) in group {
                    if Task.isCancelled { return }
                    switch result {
                    case .success(let localURL):
                        updatedMap[id] = localURL
                        updated += 1
                    case .failure(let error):
                        patchErrors.append("\(name): \(error.localizedDescription)")
                    }
                }
            }

            guard !Task.isCancelled else { return }
            self.localFiles = updatedMap
            self.lastUpdatedCount = updated
            if !patchErrors.isEmpty {
                self.lastSyncError = patchErrors.joined(separator: " | ")
            }
        }
    }

    func downloadAndVerify(patch: RemotePatchItem, forceRefresh: Bool = false) async throws -> URL {
        let safeFolder = sanitizePathComponent(patch.id)
        let expectedSha = patch.sha256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shaPrefix = String(expectedSha.prefix(12))
        let safeFile = sanitizePathComponent(patch.fileName.isEmpty ? "\(patch.id).bin" : patch.fileName)
        let patchDir = storageRoot.appendingPathComponent("patches/\(safeFolder)", isDirectory: true)
        try fileManager.createDirectory(at: patchDir, withIntermediateDirectories: true)
        let destination = patchDir.appendingPathComponent(shaPrefix.isEmpty ? safeFile : "\(shaPrefix)_\(safeFile)")

        if !forceRefresh,
           fileManager.fileExists(atPath: destination.path),
           !expectedSha.isEmpty,
           let existingData = try? Data(contentsOf: destination),
           sha256Hex(of: existingData).lowercased() == expectedSha {
            return destination
        }

        let trimmedURL = patch.fileUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty else {
            throw CatalogSyncError.missingFileURL
        }

        let sep = trimmedURL.contains("?") ? "&" : "?"
        let nonce = "\(Int(Date().timeIntervalSince1970 * 1000))_\(Int.random(in: 1000...9999))"
        let busted = "\(trimmedURL)\(sep)cb=\(nonce)"
        guard let url = URL(string: busted) ?? URL(string: busted.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "") else {
            throw CatalogSyncError.invalidURL
        }

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 25
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw CatalogSyncError.badStatus(http.statusCode)
        }

        if !expectedSha.isEmpty {
            let actual = sha256Hex(of: data).lowercased()
            if actual != expectedSha {
                throw CatalogSyncError.sha256Mismatch(expected: expectedSha, actual: actual)
            }
        }

        if let existingFiles = try? fileManager.contentsOfDirectory(at: patchDir, includingPropertiesForKeys: nil) {
            for oldURL in existingFiles where oldURL.lastPathComponent != destination.lastPathComponent {
                try? fileManager.removeItem(at: oldURL)
            }
        }

        try data.write(to: destination, options: .atomic)
        return destination
    }

    func localPatchURL(for patch: RemotePatchItem) -> URL? {
        let expectedSha = patch.sha256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let shaPrefix = String(expectedSha.prefix(12))
        let dir = storageRoot.appendingPathComponent("patches/\(sanitizePathComponent(patch.id))", isDirectory: true)

        let candidate: URL? = {
            if let mapped = localFiles[patch.id], fileManager.fileExists(atPath: mapped.path) {
                if shaPrefix.isEmpty || mapped.lastPathComponent.hasPrefix("\(shaPrefix)_") {
                    return mapped
                }
            }
            guard let files = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
                return nil
            }
            if !shaPrefix.isEmpty, let matched = files.first(where: { $0.lastPathComponent.hasPrefix("\(shaPrefix)_") }) {
                return matched
            }
            return files.first
        }()

        guard let fileURL = candidate, fileManager.fileExists(atPath: fileURL.path) else {
            return nil
        }

        if !expectedSha.isEmpty {
            guard let data = try? Data(contentsOf: fileURL),
                  sha256Hex(of: data).lowercased() == expectedSha else {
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
        for p in patches where p.enabled && !p.paused {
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

// MARK: - Verified Versions View

private struct VerifiedVersionBadgeRow: Identifiable {
    let id = UUID()
    let range: String
    let label: String
    let textColor: Color
    let bgColor: Color
}

private struct VerifiedVersionGroup: Identifiable {
    let id = UUID()
    let title: String
    let rows: [VerifiedVersionBadgeRow]
}

struct VerifiedVersionsSheetView: View {
    @Environment(\.dismiss) private var dismiss
    let currentIOSVersion: String
    let isSupported: Bool

    private let badgeGold = Color(red: 0.96, green: 0.72, blue: 0.22)
    private let badgePurple = Color(red: 0.72, green: 0.56, blue: 0.96)
    private let badgeTeal = Color(red: 0.24, green: 0.80, blue: 0.76)
    private let badgeRed = Color(red: 0.95, green: 0.36, blue: 0.38)
    private let badgeBlue = Color(red: 0.24, green: 0.64, blue: 0.98)
    private let badgeAmber = Color(red: 0.98, green: 0.58, blue: 0.24)
    private let badgeIndigo = Color(red: 0.44, green: 0.48, blue: 0.98)
    private let badgeMint = Color(red: 0.24, green: 0.86, blue: 0.56)

    private var groups: [VerifiedVersionGroup] {
        [
            .init(title: "iOS 15", rows: [
                .init(range: "15.0–15.7.x", label: "MHA", textColor: badgeGold, bgColor: badgeGold.opacity(0.18))
            ]),
            .init(title: "iOS 16", rows: [
                .init(range: "16.0–16.7.x", label: "MHA / TrollStore", textColor: badgeGold, bgColor: badgeGold.opacity(0.18))
            ]),
            .init(title: "iOS 17", rows: [
                .init(range: "17.0–17.7.x", label: "Kernel", textColor: badgePurple, bgColor: badgePurple.opacity(0.18))
            ]),
            .init(title: "iOS 18", rows: [
                .init(range: "18.0–18.7.1", label: "Kernel", textColor: badgePurple, bgColor: badgePurple.opacity(0.18)),
                .init(range: "18.7.2–18.7.10", label: "AirLift", textColor: badgeTeal, bgColor: badgeTeal.opacity(0.18)),
                .init(range: "18.0–18.7.x", label: "hotd0g", textColor: badgeRed, bgColor: badgeRed.opacity(0.18))
            ]),
            .init(title: "iOS 26", rows: [
                .init(range: "26.0–26.6.1", label: "bad_query", textColor: badgeBlue, bgColor: badgeBlue.opacity(0.18)),
                .init(range: "26.6.2–26.7.2", label: "worse_query", textColor: badgeAmber, bgColor: badgeAmber.opacity(0.20)),
                .init(range: "26.0–26.7.x", label: "hotd0g", textColor: badgeRed, bgColor: badgeRed.opacity(0.18)),
                .init(range: "26.7.3+", label: "AirLift", textColor: badgeTeal, bgColor: badgeTeal.opacity(0.18))
            ]),
            .init(title: "iOS 27", rows: [
                .init(range: "27.0–27.2.1", label: "worse_query", textColor: badgeAmber, bgColor: badgeAmber.opacity(0.20)),
                .init(range: "27.3 beta 2+ / RC", label: "hotd0g", textColor: badgeRed, bgColor: badgeRed.opacity(0.18))
            ]),
            .init(title: "iOS 27.3", rows: [
                .init(range: "27.3.0 beta 1", label: "24C5037i", textColor: badgeIndigo, bgColor: badgeIndigo.opacity(0.18))
            ]),
            .init(title: "iOS 27.3.1", rows: [
                .init(range: "27.3.1", label: "zero-day", textColor: badgeMint, bgColor: badgeMint.opacity(0.18))
            ])
        ]
    }

    var body: some View {
        ZStack {
            Color(red: 0.09, green: 0.09, blue: 0.12).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("VERIFIED VERSIONS")
                            .font(.subheadline.weight(.semibold))
                            .tracking(0.6)
                            .foregroundStyle(Color(white: 0.68))

                        Spacer()

                        Button("Done") {
                            dismiss()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(red: 0.28, green: 0.85, blue: 0.45))
                    }
                    .padding(.horizontal, 6)

                    VStack(spacing: 0) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Current version")
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text("iOS \(currentIOSVersion)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(Color(white: 0.62))
                            }

                            Spacer()

                            HStack(spacing: 8) {
                                Image(systemName: isSupported ? "checkmark.circle.fill" : "xmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(isSupported ? Color(red: 0.22, green: 0.88, blue: 0.42) : Color(red: 0.96, green: 0.34, blue: 0.36))
                                Text(isSupported ? "Supported" : "Not Supported")
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(isSupported ? Color(red: 0.22, green: 0.88, blue: 0.42) : Color(red: 0.96, green: 0.34, blue: 0.36))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background((isSupported ? Color.green : Color.red).opacity(0.18))
                            .clipShape(Capsule())
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 16)

                        Divider().overlay(Color.white.opacity(0.10))

                        ForEach(Array(groups.enumerated()), id: \.element.id) { idx, group in
                            HStack(alignment: .top, spacing: 12) {
                                Text(group.title)
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 96, alignment: .leading)
                                    .padding(.top, 2)

                                VStack(alignment: .trailing, spacing: 10) {
                                    ForEach(group.rows) { row in
                                        HStack(spacing: 10) {
                                            Text(row.range)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(Color(white: 0.68))

                                            Text(row.label)
                                                .font(.subheadline.weight(.bold))
                                                .foregroundStyle(row.textColor)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 5)
                                                .background(row.bgColor)
                                                .clipShape(Capsule())
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .trailing)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)

                            if idx < groups.count - 1 {
                                Divider()
                                    .overlay(Color.white.opacity(0.10))
                                    .padding(.horizontal, 18)
                            }
                        }
                    }
                    .background(Color(red: 0.14, green: 0.14, blue: 0.17))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
        }
        .preferredColorScheme(.dark)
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
        if saved > 0 { return Date(timeIntervalSince1970: saved) }
        let expiry = Date().addingTimeInterval(30 * 86400)
        UserDefaults.standard.set(expiry.timeIntervalSince1970, forKey: expiresKey)
        return expiry
    }

    static func saveExpiryDate(_ date: Date) {
        UserDefaults.standard.set(date.timeIntervalSince1970, forKey: expiresKey)
    }

    static func loadLastCheckDate() -> Date {
        let saved = UserDefaults.standard.double(forKey: lastCheckKey)
        if saved > 0 { return Date(timeIntervalSince1970: saved) }
        let now = Date()
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: lastCheckKey)
        return now
    }

    static func updateLastCheckNow() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastCheckKey)
    }

    static func clearLicenseMetadata() {
        UserDefaults.standard.removeObject(forKey: expiresKey)
        UserDefaults.standard.removeObject(forKey: lastCheckKey)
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

// MARK: - Premium Motion Modifiers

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
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var syncService = CatalogSyncService.shared

    @State private var licenseKey = LicenseAuthService.shared.savedKey() ?? ""
    @State private var isAuthenticating = false
    @State private var isAutoVerifying = false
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
    @State private var showVerifiedVersions = false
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

    private var currentIOSVersion: String {
        UIDevice.current.systemVersion.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var deviceModelLabel: String {
        "\(UIDevice.current.model) · iOS \(currentIOSVersion)"
    }

    private var isDeviceVersionSupported: Bool {
        let parts = currentIOSVersion.split(separator: ".").compactMap { Int($0) }
        guard let major = parts.first else { return false }
        let minor = parts.count > 1 ? parts[1] : 0
        let patch = parts.count > 2 ? parts[2] : 0

        switch major {
        case 15, 16, 17, 18, 26:
            return true
        case 27:
            if minor < 3 { return true }
            if minor == 3 && patch <= 1 { return true }
            return false
        default:
            return false
        }
    }

    private var hasValidSession: Bool {
        isAuthenticated
    }

    private var telegramChatURL: URL {
        let remote = syncService.catalog?.appSettings.channelUrl.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !remote.isEmpty, let url = URL(string: remote) {
            return url
        }
        return URL(string: "https://t.me/samiffz")!
    }

    private var whatsappChatURL: URL {
        URL(string: "https://wa.me/message/XHV4X34TWY77P1")!
    }

    private var telegramHandleText: String {
        let remote = syncService.catalog?.appSettings.channelHandle.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return remote.isEmpty ? "@samiffz" : remote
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
            .init(title: "Aim Lock", subtitle: "Tap to inject Module", badge: "SAFE", icon: "lock.circle", isLocked: false),
            .init(title: "Aim ps Brazil", subtitle: "Tap to inject Module", badge: "SAFE", icon: "dot.scope", isLocked: false),
            .init(title: "Aim Hs Brazil", subtitle: "Tap to inject Module", badge: "SAFE", icon: "diamond", isLocked: false),
            .init(title: "Aim VX Brazil", subtitle: "Tap to inject Module", badge: "SAFE", icon: "waveform", isLocked: false)
        ],
        .antenna: [
            .init(title: "Aim Head Antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "antenna.radiowaves.left.and.right", isLocked: false),
            .init(title: "Aim Neck Antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "dot.radiowaves.left.and.right", isLocked: false),
            .init(title: "Aim Drag Antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "wave.3.right", isLocked: false),
            .init(title: "Aim Body Antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "circle.dotted", isLocked: false),
            .init(title: "Aim Lock Antenna", subtitle: "Tap to inject Module", badge: "SAFE", icon: "scope", isLocked: false),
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
            .init(title: "Skin 6", subtitle: "Use Awakened Alok", badge: "SAFE", icon: "seal", isLocked: false),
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

            if !hasValidSession {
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
        .sheet(isPresented: $showVerifiedVersions) {
            VerifiedVersionsSheetView(
                currentIOSVersion: currentIOSVersion,
                isSupported: isDeviceVersionSupported
            )
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.84), value: hasValidSession)
        .animation(.spring(response: 0.42, dampingFraction: 0.84), value: selectedGame?.id)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: toastMessage)
        .task {
            guard !hasSyncedOnce else { return }
            hasSyncedOnce = true
            reconcilePausedModulesWithCatalog(syncService.catalog)
            await autoVerifySavedKeyIfPresent()
            appendLog("Fast-syncing catalog state...")
            await syncService.syncCatalog(downloadPatches: true, forceRefresh: false)
            ThemeStorage.updateLastCheckNow()
            lastCheckAt = Date()
            if !syncService.isBuildAllowed(currentBuild: currentBuildNumber) {
                let minBuild = syncService.catalog?.buildPolicy.minBuild ?? 0
                appendLog("Build \(currentBuildNumber) below minimum allowed (\(minBuild))")
            }
            if let err = syncService.lastSyncError {
                appendLog("Sync notice: \(err)")
            } else if let count = syncService.catalog?.patches.count {
                appendLog("Catalog ready (\(count) patches)")
            }
        }
        .onChange(of: scenePhase) { phase in
            guard phase == .active, hasSyncedOnce else { return }
            Task {
                await syncService.syncCatalog(downloadPatches: false, forceRefresh: false, minInterval: 2)
                ThemeStorage.updateLastCheckNow()
                lastCheckAt = Date()
            }
        }
        .onChange(of: syncService.catalog) { newCatalog in
            reconcilePausedModulesWithCatalog(newCatalog)
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { date in
            nowTick = date
            let seconds = Int(date.timeIntervalSince1970)
            if hasSyncedOnce && seconds % 6 == 0 {
                Task {
                    await syncService.syncCatalog(downloadPatches: false, forceRefresh: false, minInterval: 5)
                }
            }
        }
    }

    private var authScreen: some View {
        VStack(spacing: 16) {
            Spacer()

            brandLogoCard(size: 88)
                .opacity(authLogoVisible ? 1 : 0)
                .scaleEffect(authLogoVisible ? 1.0 : 0.90)
                .offset(y: authLogoVisible ? 0 : 12)

            VStack(spacing: 6) {
                Text(syncService.catalog?.appSettings.appName ?? "Yumi Fov")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(inkDark)

                Text("Enter your license key to activate\nthis device.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(inkMuted)

                HStack(spacing: 6) {
                    Text(deviceModelLabel)
                        .foregroundStyle(brandPurple)
                    Image(systemName: isDeviceVersionSupported ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(isDeviceVersionSupported ? .green : .red)
                    Text(isDeviceVersionSupported ? "Device Supported" : "Not Supported")
                        .foregroundStyle(isDeviceVersionSupported ? inkMuted : .red)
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
                    TextField("YUMI-XXXXXX-XXXXXX", text: $licenseKey)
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
                            colors: [brandPurple, brandPurple.opacity(0.76)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .opacity((isAuthenticating || isAutoVerifying) ? 0.55 : 1.0)

                        HStack(spacing: 8) {
                            if isAuthenticating || isAutoVerifying {
                                ProgressView()
                                    .tint(.white)
                                    .scaleEffect(0.85)
                            }
                            Text(
                                isAuthenticating
                                    ? "AUTHENTICATING..."
                                    : (isAutoVerifying ? "VERIFYING SAVED KEY..." : "Authenticate")
                            )
                                .font(.headline)
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .disabled(isAuthenticating || isAutoVerifying)

                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            UIApplication.shared.open(telegramChatURL)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "paperplane.fill")
                                    .font(.subheadline.weight(.semibold))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Telegram")
                                        .font(.caption.weight(.bold))
                                    Text(telegramHandleText)
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 2)
                                Image(systemName: "arrow.up.right")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(brandPurple)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Color(red: 0.96, green: 0.94, blue: 1.0))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(brandPurple.opacity(0.32), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            UIApplication.shared.open(whatsappChatURL)
                        } label: {
                            let waGreen = Color(red: 0.10, green: 0.62, blue: 0.34)
                            HStack(spacing: 8) {
                                Image(systemName: "message.fill")
                                    .font(.subheadline.weight(.semibold))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("WhatsApp")
                                        .font(.caption.weight(.bold))
                                    Text("Chat")
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 2)
                                Image(systemName: "arrow.up.right")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(waGreen)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Color(red: 0.93, green: 0.99, blue: 0.95))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(waGreen.opacity(0.32), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    Text("Buy Key")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(inkMuted)
                }
            }
            .padding(18)
            .background(cardSurface)
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(borderTint, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: brandPurple.opacity(0.10), radius: 18, y: 8)
            .padding(.horizontal, 22)
            .opacity(authCardVisible ? 1 : 0)
            .scaleEffect(authCardVisible ? 1.0 : 0.975)
            .offset(y: authCardVisible ? 0 : 22)

            Spacer()
            Spacer()
        }
        .onAppear { triggerAuthOpeningAnimation() }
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
        withAnimation(.easeOut(duration: 0.36).delay(0.04)) { authLogoVisible = true }
        withAnimation(.easeOut(duration: 0.38).delay(0.14)) { authTitleVisible = true }
        withAnimation(.spring(response: 0.46, dampingFraction: 0.86).delay(0.24)) { authCardVisible = true }
    }

    private var gamePickerScreen: some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(mainNavTab == 0 ? "Pick Your Game" : (mainNavTab == 1 ? "Settings" : "Logs"))
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(inkDark)

                        Spacer()

                        if mainNavTab == 2 {
                            Button {
                                Task {
                                    await syncService.syncCatalog(downloadPatches: true, forceRefresh: true)
                                    ThemeStorage.updateLastCheckNow()
                                    lastCheckAt = Date()
                                    if let err = syncService.lastSyncError {
                                        appendLog("Sync notice: \(err)")
                                        showToast("Sync Checked")
                                    } else {
                                        appendLog("Catalog synced (\(syncService.catalog?.patches.count ?? 0) patches)")
                                        showToast("Patches Updated")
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
                            policyNoticeCard(text: "IPA service is currently paused from Yumi Fov Dash.", color: .orange)
                        } else if !syncService.isBuildAllowed(currentBuild: currentBuildNumber) {
                            policyNoticeCard(text: "Build \(currentBuildNumber) is below minimum allowed (\(catalog.buildPolicy.minBuild)).", color: .red)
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
                                Text(syncService.catalog?.appSettings.footerText ?? "Yumi Fov • READY")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(inkDark)
                                Spacer()
                            }
                            .padding(14)
                            .background(Color(red: 0.94, green: 0.91, blue: 0.99).opacity(0.92))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(borderTint, lineWidth: 1))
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
                                            Text(game.name).font(.title3.weight(.bold)).foregroundStyle(inkDark)
                                            Text(game.statusText).font(.caption.weight(.semibold)).foregroundStyle(Color(red: 0.82, green: 0.22, blue: 0.34))
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").foregroundStyle(inkMuted)
                                    }
                                    .padding(16)
                                    .background(cardSurface)
                                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(borderTint, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    .shadow(color: Color.black.opacity(0.04), radius: 10, y: 4)
                                }
                                .buttonStyle(.plain)
                                .modifier(StaggeredFadeCardModifier(key: "picker.game.\(game.bundleID)", index: idx + 1, animatedKeys: $animatedCardKeys))
                            }
                        }
                    } else if mainNavTab == 1 {
                        settingsTabContent
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            if let err = syncService.lastSyncError {
                                policyNoticeCard(text: "Sync Notice: \(err)", color: .orange)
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
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 20)
                .padding(.bottom, 110)
            }

            floatingMainTabBar.padding(.bottom, 18)
        }
    }

    private var settingsTabContent: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Circle()
                        .fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                        .frame(width: 28, height: 28)
                        .overlay(Circle().stroke(Color.white, lineWidth: 2))
                        .shadow(color: brandPurple.opacity(0.22), radius: 5, y: 2)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("THEME COLOR WHEEL").font(.caption.weight(.bold)).tracking(0.8).foregroundStyle(inkMuted)
                        Text("Saved: #\(savedThemeColor.toHexString())").font(.caption2.monospaced()).foregroundStyle(brandPurple)
                    }
                    Spacer()
                    ColorPicker("", selection: $draftThemeColor, supportsOpacity: false).labelsHidden()
                }

                HStack(spacing: 10) {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.easeInOut(duration: 0.25)) { savedThemeColor = draftThemeColor }
                        ThemeStorage.saveColor(draftThemeColor)
                        appendLog("Saved theme color #\(draftThemeColor.toHexString())")
                        showToast("Color Saved")
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Save Color")
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(draftThemeColor)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        let defaultColor = Color(hex: ThemeStorage.defaultHex) ?? Color(red: 0.46, green: 0.22, blue: 0.68)
                        draftThemeColor = defaultColor
                        savedThemeColor = defaultColor
                        ThemeStorage.saveColor(defaultColor)
                        showToast("Default Reset")
                    } label: {
                        Text("Reset").font(.subheadline.weight(.semibold)).foregroundStyle(inkDark)
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            .background(Color(red: 0.95, green: 0.94, blue: 0.99))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16).background(cardSurface)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(borderTint, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .modifier(StaggeredFadeCardModifier(key: "settings.colorwheel", index: 0, animatedKeys: $animatedCardKeys))

            licenseTimeLeftCard
                .modifier(StaggeredFadeCardModifier(key: "settings.license", index: 1, animatedKeys: $animatedCardKeys))

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                UIApplication.shared.open(telegramChatURL)
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(brandPurple.opacity(0.14)).frame(width: 44, height: 44)
                        Image(systemName: "paperplane.fill").font(.headline).foregroundStyle(brandPurple)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("OWNER SUPPORT").font(.caption.weight(.bold)).tracking(0.8).foregroundStyle(inkDark)
                        Text("Telegram: \(telegramHandleText)").font(.subheadline.weight(.semibold)).foregroundStyle(brandPurple)
                        Text("Contact the owner if you have a problem").font(.caption).foregroundStyle(inkMuted)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.headline.weight(.semibold)).foregroundStyle(brandPurple)
                }
                .padding(16).background(cardSurface)
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(borderTint, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.plain)
            .modifier(StaggeredFadeCardModifier(key: "settings.support", index: 2, animatedKeys: $animatedCardKeys))

            Button("VERIFIED VERSIONS") {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showVerifiedVersions = true
            }
            .font(.headline).foregroundStyle(brandPurple).frame(maxWidth: .infinity).padding()
            .background(cardSurface).clipShape(RoundedRectangle(cornerRadius: 16))
            .modifier(StaggeredFadeCardModifier(key: "settings.verifiedversions", index: 3, animatedKeys: $animatedCardKeys))

            Button("Sync Remote Catalog Now") {
                Task {
                    await syncService.syncCatalog(downloadPatches: true, forceRefresh: true)
                    ThemeStorage.updateLastCheckNow()
                    lastCheckAt = Date()
                    showToast(syncService.lastSyncError == nil ? "Synced" : "Sync Checked")
                }
            }
            .font(.headline).foregroundStyle(brandPurple).frame(maxWidth: .infinity).padding()
            .background(cardSurface).clipShape(RoundedRectangle(cornerRadius: 16))
            .modifier(StaggeredFadeCardModifier(key: "settings.sync", index: 4, animatedKeys: $animatedCardKeys))

            Button("Lock / Sign Out Key") {
                LicenseAuthService.shared.clearSavedKey()
                isAuthenticated = false
                selectedGame = nil
                appendLog("Signed out license key")
            }
            .font(.headline).foregroundStyle(inkDark).frame(maxWidth: .infinity).padding()
            .background(cardSurface).clipShape(RoundedRectangle(cornerRadius: 16))
            .modifier(StaggeredFadeCardModifier(key: "settings.lock", index: 5, animatedKeys: $animatedCardKeys))
        }
    }

    private var licenseTimeLeftCard: some View {
        let remaining = max(0, Int(licenseExpiresAt.timeIntervalSince(nowTick)))
        let days = remaining / 86400
        let hours = (remaining % 86400) / 3600
        let minutes = (remaining % 3600) / 60
        let seconds = remaining % 60

        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy 'at' HH:mm"
        let expiresText = formatter.string(from: licenseExpiresAt)

        let checkFormatter = DateFormatter()
        checkFormatter.dateFormat = "MMM d, yyyy 'at' HH:mm:ss"
        let lastCheckText = checkFormatter.string(from: lastCheckAt)

        return HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle().fill(brandPurple.opacity(0.14)).frame(width: 44, height: 44)
                Image(systemName: "clock.badge.checkmark").font(.headline).foregroundStyle(brandPurple)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("LICENSE TIME LEFT").font(.caption.weight(.bold)).tracking(0.8).foregroundStyle(inkMuted)
                Text("\(days) d \(hours) h \(minutes) m \(seconds) s remaining").font(.system(.headline, design: .monospaced).weight(.bold)).foregroundStyle(inkDark)
                Text("EXPIRES \(expiresText)").font(.caption2.weight(.semibold)).foregroundStyle(inkMuted)
                Text("LAST CHECK \(lastCheckText)").font(.caption2.weight(.medium)).foregroundStyle(inkMuted)
            }
            Spacer()
        }
        .padding(16).background(cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(borderTint, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func policyNoticeCard(text: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(color)
            Text(text).font(.caption.weight(.semibold)).foregroundStyle(inkDark)
            Spacer()
        }
        .padding(12).background(cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(color.opacity(0.45), lineWidth: 1))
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
                            Image(systemName: "chevron.left").font(.headline.weight(.semibold)).frame(width: 40, height: 40).background(cardSurface).clipShape(Circle())
                        }
                        HStack(spacing: 8) {
                            brandLogoCard(size: 32)
                            Text(game.name).font(.headline.weight(.bold))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6).background(cardSurface).clipShape(Capsule())
                        Spacer()
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            Task { await resetAllModules(for: game) }
                        } label: {
                            Image(systemName: "arrow.counterclockwise").font(.headline.weight(.semibold)).foregroundStyle(Color(red: 0.72, green: 0.16, blue: 0.25))
                                .frame(width: 40, height: 40).background(cardSurface).clipShape(Circle())
                        }
                    }
                    .foregroundStyle(inkDark)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(selectedTab.rawValue) Modules").font(.title.weight(.bold)).foregroundStyle(.white)
                        HStack(spacing: 8) {
                            Circle().fill(syncService.catalog?.servicePaused == true ? Color.orange : Color.green).frame(width: 7, height: 7)
                            Text(syncService.catalog?.appSettings.appName.uppercased() ?? "YUMI FOV")
                                .font(.caption2.weight(.bold)).padding(.horizontal, 8).padding(.vertical, 3).background(Color.white.opacity(0.18)).clipShape(Capsule())
                            Text("\(activeCount(for: game)) / \(game.totalModules) ACTIVE")
                                .font(.caption2.weight(.bold)).foregroundStyle(Color.white.opacity(0.88))
                        }
                        .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(18)
                    .background(LinearGradient(colors: [Color(red: 0.18, green: 0.08, blue: 0.30), brandPurple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: brandPurple.opacity(0.22), radius: 14, y: 6)

                    let items = game.modules[selectedTab] ?? []
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        let cardKey = "mod.\(game.bundleID).\(selectedTab.rawValue).\(item.title)"
                        moduleCardRow(game: game, item: item)
                            .modifier(StaggeredFadeCardModifier(key: cardKey, index: idx, animatedKeys: $animatedCardKeys))
                    }
                }
                .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 110)
            }
            categoryTabBar.padding(.horizontal, 12).padding(.bottom, 14)
        }
    }

    private func moduleCardRow(game: FluoriteGameProfile, item: FluoriteModuleItem) -> some View {
        let key = "\(game.name).\(selectedTab.rawValue).\(item.title)"
        let matchedPatch = findMatchingPatch(for: game, category: selectedTab, item: item)
        let isPaused = (syncService.catalog?.servicePaused == true) || (matchedPatch?.paused == true) || (matchedPatch?.enabled == false)
        let isOn = !isPaused && (activeStates[key] ?? false)

        return HStack(spacing: 12) {
            Image(systemName: item.icon)
                .font(.title3).foregroundStyle(isOn ? .white : brandPurple)
                .frame(width: 46, height: 46)
                .background(isOn ? AnyShapeStyle(LinearGradient(colors: [brandPurple, brandPurple.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color(red: 0.94, green: 0.92, blue: 0.99)))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .animation(.easeInOut(duration: 0.25), value: isOn)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.headline).foregroundStyle(inkDark)
                HStack(spacing: 6) {
                    Text(isPaused ? "Paused from Panel" : (matchedPatch != nil ? "Remote Patch Ready" : item.subtitle))
                        .font(.caption)
                        .foregroundStyle(isPaused ? Color.orange : inkMuted)
                    Text(isPaused ? "PAUSED" : (matchedPatch?.statusText ?? item.badge))
                        .font(.system(size: 10, weight: .bold)).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(isPaused ? Color.orange.opacity(0.18) : (item.isLocked ? Color.gray.opacity(0.18) : Color.green.opacity(0.16)))
                        .foregroundStyle(isPaused ? Color.orange : (item.isLocked ? inkMuted : Color.green.opacity(0.85)))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { isOn },
                set: { newValue in
                    guard !item.isLocked else { showToast("\(item.title) Locked"); return }
                    guard !isPaused else { showToast("Service Paused"); return }
                    UIImpactFeedbackGenerator(style: newValue ? .medium : .light).impactOccurred()
                    Task { await handleModuleToggle(game: game, category: selectedTab, item: item, key: key, enable: newValue) }
                }
            ))
            .labelsHidden().tint(brandPurple).disabled(item.isLocked || isPaused)
        }
        .padding(14).background(cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(isOn ? brandPurple.opacity(0.45) : borderTint, lineWidth: isOn ? 1.4 : 1))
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

        if let exactCat = pool.first(where: {
            let pCat = normalizeMatchKey($0.category)
            let pId = normalizeMatchKey($0.id)
            let pName = normalizeMatchKey($0.name)
            return pCat == targetCat && (pId == targetItem || pName == targetItem)
        }) { return exactCat }

        if let exact = pool.first(where: {
            let pId = normalizeMatchKey($0.id)
            let pName = normalizeMatchKey($0.name)
            return pId == targetItem || pName == targetItem
        }) { return exact }

        if category != .antenna {
            if let catMatch = pool.first(where: {
                let pCat = normalizeMatchKey($0.category)
                let pId = normalizeMatchKey($0.id)
                let pName = normalizeMatchKey($0.name)
                let hasAntenna = pId.contains("antenna") || pName.contains("antenna")
                return !hasAntenna && pCat == targetCat && (pName == targetItem || pId == targetItem)
            }) { return catMatch }
        }
        return nil
    }

    private func reconcilePausedModulesWithCatalog(_ catalog: RemoteCatalogResponse?) {
        guard let catalog else { return }
        if catalog.servicePaused {
            var changed = false
            for (key, patch) in appliedPatchByModuleKey {
                let summary = restorePatch(for: patch, fallbackBundleID: patch.bundleId)
                appendLog("Service paused — restored \(key): \(summary)")
                changed = true
            }
            if activeStates.values.contains(true) || changed {
                activeStates = activeStates.mapValues { _ in false }
                appliedPatchByModuleKey.removeAll()
                appendLog("Service paused — all active modules reset")
            }
            return
        }

        let pausedIDs = Set(catalog.patches.filter { $0.paused || !$0.enabled }.map { normalizeMatchKey($0.id) })
        let pausedNames = Set(catalog.patches.filter { $0.paused || !$0.enabled }.map { normalizeMatchKey($0.name) })
        guard !pausedIDs.isEmpty || !pausedNames.isEmpty else { return }

        var changed = false
        for (key, patch) in appliedPatchByModuleKey {
            if pausedIDs.contains(normalizeMatchKey(patch.id)) || pausedNames.contains(normalizeMatchKey(patch.name)) {
                let summary = restorePatch(for: patch, fallbackBundleID: patch.bundleId)
                activeStates[key] = false
                appliedPatchByModuleKey.removeValue(forKey: key)
                appendLog("Paused patch \(patch.name) — \(summary)")
                changed = true
            }
        }
        if changed {
            showToast("Paused Patch Disabled")
        }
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
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { activeStates[key] = true }
                showToast("\(item.title) Done")
                appendLog("\(item.title) Done (local)")
                return
            }

            do {
                let fileURL = try await syncService.downloadAndVerify(patch: patch, forceRefresh: false)
                let summary = try applyPatchFile(fileURL, for: patch, fallbackBundleID: game.bundleID)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { activeStates[key] = true }
                appliedPatchByModuleKey[key] = patch
                let shaShort = String(patch.sha256.prefix(8))
                showToast("\(item.title) Done")
                appendLog("\(item.title) [\(patch.id) | sha:\(shaShort)] -> \(summary)")
            } catch {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { activeStates[key] = false }
                appliedPatchByModuleKey.removeValue(forKey: key)
                showToast("\(item.title) Failed")
                appendLog("Failed \(item.title): \(error.localizedDescription)")
            }
        } else {
            let patch = appliedPatchByModuleKey[key] ?? findMatchingPatch(for: game, category: category, item: item)
            if let patch {
                let summary = restorePatch(for: patch, fallbackBundleID: game.bundleID)
                let shaShort = String(patch.sha256.prefix(8))
                appendLog("\(item.title) [\(patch.id) | sha:\(shaShort)] -> \(summary)")
            } else {
                appendLog("\(item.title) Restored")
            }
            appliedPatchByModuleKey.removeValue(forKey: key)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { activeStates[key] = false }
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
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { activeStates[key] = false }
        }
        showToast("All Modules Reset")
        appendLog("Reset all modules for \(game.name)")
    }

    private func candidateContainerRoots(bundleID: String) -> [String] {
        var roots: [String] = []
        var seen = Set<String>()

        func addRoot(_ path: String?) {
            guard let path, !path.isEmpty else { return }
            let canonical = ContainerDiscoveryMerger.canonicalPath(path)
            if seen.insert(canonical.lowercased()).inserted {
                roots.append(canonical)
            }
        }

        // 1. Live MCM / LaunchServices current container
        addRoot(ContainerStore.currentAppContainerPath(bundleID: bundleID))

        // 2. Full ContainerStore resolver (MCM activate + SandboxAccess grant + snapshot + metadata scan)
        addRoot(ContainerStore.resolveAppContainerPath(bundleID: bundleID))

        // 3. Cached LaunchServices catalog entries
        if let catalogEntries = ContainerStore.cachedLaunchServicesCatalog()?.entries {
            for entry in catalogEntries where entry.kind == .application && entry.bundleID == bundleID {
                addRoot(entry.containerPath)
            }
        }

        // 4. LaunchServices snapshot map
        if let snapshot = ContainerStore.launchServicesSnapshot() {
            addRoot(snapshot.containerPath(forBundleID: bundleID))
        }

        // 5. Enumerate appDataRoot using ContainerStore's traversal grant (works on iOS 26+ when sandbox grant is active)
        let dirs = ContainerStore.enumerateDirectoriesWithTraversalGrant(path: ContainerStore.appDataRoot)
        let snapshot = ContainerStore.launchServicesSnapshot()
        for dir in dirs {
            let canonical = ContainerDiscoveryMerger.canonicalPath(dir)
            guard ContainerStore.isApplicationContainerPath(canonical),
                  !ContainerStore.isMissingContainer(at: canonical) else { continue }
            if snapshot?.bundleID(forContainerPath: canonical) == bundleID {
                addRoot(canonical)
                continue
            }
            let grant = ContainerStore.grantContainerAccess(canonical)
            if let meta = ContainerStore.readContainerMetadata(containerPath: canonical),
               meta.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame {
                addRoot(canonical)
            }
            if grant >= 0 { SandboxAccess.release(grant) }
        }

        return roots
    }

    private func resolveRelativeTarget(relative: String, under containerRoot: String) -> [String] {
        let fm = FileManager.default
        let normalized = relative
            .replacingOccurrences(of: "\\", with: "/")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let lower = normalized.lowercased()
        let rootURL = URL(fileURLWithPath: containerRoot, isDirectory: true)
        let docsDir = rootURL.appendingPathComponent("Documents", isDirectory: true)

        let stripped: String
        if lower.hasPrefix("documents/") {
            stripped = String(normalized.dropFirst("documents/".count))
        } else if lower.hasPrefix("library/") || lower.hasPrefix("tmp/") || lower.hasPrefix("appdata/") {
            let candidate = rootURL.appendingPathComponent(normalized).standardizedFileURL.path
            var results = [candidate]
            let parentURL = URL(fileURLWithPath: candidate).deletingLastPathComponent()
            let wantedName = URL(fileURLWithPath: candidate).lastPathComponent.lowercased()
            if let siblings = try? fm.contentsOfDirectory(at: parentURL, includingPropertiesForKeys: nil) {
                for item in siblings where item.lastPathComponent.lowercased() == wantedName {
                    let matchPath = item.standardizedFileURL.path
                    if !results.contains(matchPath) { results.append(matchPath) }
                }
            }
            return results
        } else {
            stripped = normalized
        }

        let primary = docsDir.appendingPathComponent(stripped).standardizedFileURL.path
        var results = [primary]

        let parentURL = URL(fileURLWithPath: primary).deletingLastPathComponent()
        let wantedName = URL(fileURLWithPath: primary).lastPathComponent.lowercased()
        if let siblings = try? fm.contentsOfDirectory(at: parentURL, includingPropertiesForKeys: nil) {
            for item in siblings where item.lastPathComponent.lowercased() == wantedName {
                let matchPath = item.standardizedFileURL.path
                if !results.contains(matchPath) {
                    results.append(matchPath)
                }
            }
        }
        return results
    }

    private func resolvedTargetPaths(for patch: RemotePatchItem, fallbackBundleID: String) -> [String] {
        let fm = FileManager.default
        let rawBundleID = patch.bundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBundleID = rawBundleID.isEmpty ? fallbackBundleID : rawBundleID
        let roots = effectiveBundleID.isEmpty ? [] : candidateContainerRoots(bundleID: effectiveBundleID)

        let rawTargets = [patch.targetPath1, patch.targetPath2]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var resolved: [String] = []
        for raw in rawTargets {
            if raw.hasPrefix("/") {
                resolved.append(URL(fileURLWithPath: raw).standardizedFileURL.path)
                continue
            }
            if !roots.isEmpty {
                for root in roots {
                    resolved.append(contentsOf: resolveRelativeTarget(relative: raw, under: root))
                }
            } else if let ownDocs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
                let cleaned = raw.replacingOccurrences(of: "\\", with: "/")
                let rel = cleaned.lowercased().hasPrefix("documents/")
                    ? String(cleaned.dropFirst("documents/".count))
                    : cleaned
                resolved.append(ownDocs.appendingPathComponent(rel).standardizedFileURL.path)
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

    private func stagedPatchDirectory(for patch: RemotePatchItem, fallbackBundleID: String) -> URL {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let safeBundle = patch.bundleId.isEmpty ? fallbackBundleID : patch.bundleId
        let safePatchId = patch.id.unicodeScalars
            .map { CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.")).contains($0) ? Character($0) : "_" }
            .reduce("") { $0 + String($1) }
        return docs.appendingPathComponent("YumiFovCache/staged/\(safeBundle)/\(safePatchId)", isDirectory: true)
    }

    private func withContainerGrants<T>(
        roots: [String],
        bundleID: String,
        operation: () throws -> T
    ) throws -> T {
        var handles: [Int64] = []
        for root in roots {
            var err: NSString?
            _ = MCMActivateContainerPath(2, bundleID, false, &err)
            let h = ContainerStore.grantContainerAccess(root)
            if h >= 0 { handles.append(h) }
        }
        defer {
            for h in handles { SandboxAccess.release(h) }
        }
        return try operation()
    }

    @discardableResult
    private func applyPatchFile(_ fileURL: URL, for patch: RemotePatchItem, fallbackBundleID: String) throws -> String {
        let fm = FileManager.default
        let effectiveBundle = patch.bundleId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? fallbackBundleID
            : patch.bundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        let roots = candidateContainerRoots(bundleID: effectiveBundle)
        let targets = resolvedTargetURLs(for: patch, fallbackBundleID: fallbackBundleID)

        var replacedCount = 0
        var replaceErrors: [String] = []
        let patchData = try Data(contentsOf: fileURL, options: .mappedIfSafe)

        try withContainerGrants(roots: roots, bundleID: effectiveBundle) {
            for targetURL in targets {
                let parentDir = targetURL.deletingLastPathComponent()
                let parentGrant = ContainerStore.grantContainerAccess(parentDir.path)
                defer { if parentGrant >= 0 { SandboxAccess.release(parentGrant) } }

                guard fm.fileExists(atPath: targetURL.path) else { continue }
                do {
                    _ = try FileReplacementService.replace(target: targetURL, with: fileURL, fileManager: fm)
                    replacedCount += 1
                } catch {
                    // Fallback to VerifiedFileWriter (in-place write with BackupCenter snapshot + journal)
                    do {
                        _ = try VerifiedFileWriter.write(
                            patchData,
                            to: targetURL,
                            feature: .patch,
                            reason: "patch \(patch.name)",
                            containerPath: roots.first,
                            bundleID: effectiveBundle
                        )
                        replacedCount += 1
                    } catch let writeErr {
                        replaceErrors.append("\(targetURL.lastPathComponent): \(writeErr.localizedDescription)")
                    }
                }
            }
        }

        let stagedDir = stagedPatchDirectory(for: patch, fallbackBundleID: fallbackBundleID)
        try fm.createDirectory(at: stagedDir, withIntermediateDirectories: true)
        let stagedName = targets.first?.lastPathComponent ?? fileURL.lastPathComponent
        let stagedURL = stagedDir.appendingPathComponent(stagedName)
        if fm.fileExists(atPath: stagedURL.path) { try fm.removeItem(at: stagedURL) }
        try fm.copyItem(at: fileURL, to: stagedURL)

        if !replaceErrors.isEmpty {
            return "Staged \(patch.name); replace failed: \(replaceErrors.joined(separator: "; "))"
        }
        if replacedCount > 0 {
            return "Replaced \(replacedCount) target file(s) for \(patch.name)."
        }
        if roots.isEmpty {
            let sbStatus = KernelExploit.requiresSandboxEscape
                ? (KernelExploit.hasSandboxAccess() ? "sandbox=OK" : "sandbox=DENIED")
                : "sandbox=N/A"
            return "Container not resolved for \(effectiveBundle) on iOS \(UIDevice.current.systemVersion) [\(sbStatus)]; staged \(patch.name) locally."
        }
        return "Target file not found in \(roots.count) container(s); staged \(patch.name) locally."
    }

    @discardableResult
    private func restorePatch(for patch: RemotePatchItem, fallbackBundleID: String) -> String {
        let fm = FileManager.default
        let effectiveBundle = patch.bundleId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? fallbackBundleID
            : patch.bundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        let roots = candidateContainerRoots(bundleID: effectiveBundle)
        let targetPaths = Set(resolvedTargetPaths(for: patch, fallbackBundleID: fallbackBundleID))
        let backupCenter = BackupCenter.shared
        let allRecords = backupCenter.records()
        var restoredCount = 0
        var restoreErrors: [String] = []

        _ = try? withContainerGrants(roots: roots, bundleID: effectiveBundle) {
            for path in targetPaths {
                let matching = allRecords.filter { URL(fileURLWithPath: $0.targetPath).standardizedFileURL.path == path }
                let candidate = matching.filter { $0.kind == .original }.sorted { $0.createdAt < $1.createdAt }.first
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
        }

        let stagedDir = stagedPatchDirectory(for: patch, fallbackBundleID: fallbackBundleID)
        try? fm.removeItem(at: stagedDir)

        if !restoreErrors.isEmpty { return "Restore partial/failed: \(restoreErrors.joined(separator: "; "))" }
        if restoredCount > 0 { return "Restored \(restoredCount) target file(s) from BackupCenter." }
        return "Restored \(patch.name) (staged cache cleared)."
    }

    private var floatingMainTabBar: some View {
        HStack(spacing: 28) {
            tabButton(title: "Games", icon: "gamecontroller.fill", active: mainNavTab == 0) { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { mainNavTab = 0 } }
            tabButton(title: "Settings", icon: "slider.horizontal.3", active: mainNavTab == 1) { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { mainNavTab = 1 } }
            tabButton(title: "Logs", icon: "doc.text.fill", active: mainNavTab == 2) { withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { mainNavTab = 2 } }
        }
        .padding(.horizontal, 28).padding(.vertical, 12).background(cardSurface)
        .overlay(Capsule().stroke(borderTint, lineWidth: 1)).clipShape(Capsule())
        .shadow(color: brandPurple.opacity(0.14), radius: 18, y: 7)
    }

    private var categoryTabBar: some View {
        HStack(spacing: 4) {
            ForEach(FluoriteCategory.allCases) { cat in
                let active = selectedTab == cat
                Button {
                    UISelectionFeedbackGenerator().selectionChanged()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) { selectedTab = cat }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: cat.icon).font(.callout.weight(.semibold)).scaleEffect(active ? 1.08 : 1.0)
                        Text(cat.rawValue).font(.caption2.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 9)
                    .foregroundStyle(active ? brandPurple : inkMuted)
                    .background(active ? brandPurple.opacity(0.14) : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6).background(cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(borderTint, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: brandPurple.opacity(0.14), radius: 18, y: 7)
    }

    private func tabButton(title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.callout).scaleEffect(active ? 1.08 : 1.0)
                Text(title).font(.caption2.weight(.semibold))
            }
            .foregroundStyle(active ? brandPurple : inkMuted)
        }
        .buttonStyle(.plain)
    }

    private func brandLogoCard(size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(Color.white)
                .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).stroke(borderTint, lineWidth: 1))
                .shadow(color: brandPurple.opacity(0.10), radius: 10, y: 4)

            if let logo = resolveBrandLogo() {
                Image(uiImage: logo).resizable().scaledToFill()
                    .frame(width: size * 0.80, height: size * 0.80)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.20, style: .continuous))
            } else {
                Image(systemName: "sparkles.rectangle.stack.fill").font(.system(size: size * 0.42))
                    .foregroundStyle(LinearGradient(colors: [brandPurple, Color.indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .frame(width: size, height: size)
    }

    private func resolveBrandLogo() -> UIImage? {
        UIImage(named: "samiffz")
            ?? UIImage(named: "FluoriteLogo")
            ?? UIImage(named: "YumiLogo")
            ?? UIImage(named: "AppIcon")
    }

    private func toastPill(text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text(text).font(.footnote.weight(.semibold)).foregroundStyle(.white)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Color(red: 0.11, green: 0.12, blue: 0.16)).clipShape(Capsule())
        .shadow(color: Color.black.opacity(0.22), radius: 14, y: 6)
    }

    private func activeCount(for game: FluoriteGameProfile) -> Int {
        let prefix = "\(game.name)."
        return activeStates.filter { $0.key.hasPrefix(prefix) && $0.value }.count
    }

    private func applyVerificationExpiry(_ expiry: Date) {
        ThemeStorage.saveExpiryDate(expiry)
        ThemeStorage.updateLastCheckNow()
        licenseExpiresAt = expiry
        lastCheckAt = Date()
    }

    private func autoVerifySavedKeyIfPresent() async {
        guard !isAuthenticated,
              let saved = LicenseAuthService.shared.savedKey()?.trimmingCharacters(in: .whitespacesAndNewlines),
              !saved.isEmpty else {
            return
        }

        licenseKey = saved
        isAutoVerifying = true
        do {
            let expiry = try await LicenseAuthService.shared.verify(key: saved)
            applyVerificationExpiry(expiry)
            withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                isAuthenticated = true
            }
            appendLog("Auto-verified key: \(saved.uppercased())")
        } catch {
            appendLog("Auto-verify failed: \(error.localizedDescription)")
        }
        isAutoVerifying = false
    }

    private func authenticateAction() {
        let trimmed = licenseKey.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else {
            showToast("Enter License Key")
            return
        }

        isAuthenticating = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        appendLog("Verifying license key...")

        Task {
            do {
                let expiry = try await LicenseAuthService.shared.verify(key: trimmed)
                applyVerificationExpiry(expiry)
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                    isAuthenticating = false
                    isAuthenticated = true
                }
                appendLog("Authenticated: \(trimmed)")
                showToast("Authenticated")
            } catch {
                isAuthenticating = false
                appendLog("Auth failed: \(error.localizedDescription)")
                showToast(error.localizedDescription)
            }
        }
    }

    private func showToast(_ text: String) {
        toastWorkItem?.cancel()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { toastMessage = text }
        let item = DispatchWorkItem { withAnimation(.easeInOut(duration: 0.25)) { toastMessage = nil } }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: item)
    }

    private func appendLog(_ line: String) {
        logs.insert(line, at: 0)
        if logs.count > 120 {
            logs.removeLast(logs.count - 120)
        }
    }
}

struct FluoriteBackgroundView: View {
    let accentColor: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.96, green: 0.94, blue: 1.0), accentColor.opacity(0.14), Color(red: 0.95, green: 0.93, blue: 1.0)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Canvas { context, size in
                    for i in 0..<14 {
                        let fi = Double(i)
                        let x = ((sin(t * 0.25 + fi * 1.3) * 0.5 + 0.5) * size.width)
                        let y = ((cos(t * 0.19 + fi * 0.9) * 0.5 + 0.5) * size.height)
                        let radius = CGFloat(26 + (i % 4) * 16)
                        context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)), with: .color(accentColor.opacity(0.065)))
                    }
                    for i in 0..<18 {
                        let fi = Double(i)
                        let x = ((cos(t * 0.32 + fi * 1.7) * 0.5 + 0.5) * size.width)
                        let y = ((sin(t * 0.27 + fi * 2.1) * 0.5 + 0.5) * size.height)
                        let side = CGFloat(8 + (i % 3) * 4)
                        var transform = CGAffineTransform.identity
                        transform = transform.translatedBy(x: x, y: y)
                        transform = transform.rotated(by: Angle.radians(t * 0.4 + fi).radians)
                        context.fill(Path(CGRect(x: -side / 2, y: -side / 2, width: side, height: side)).applying(transform), with: .color(accentColor.opacity(0.16)))
                    }
                }
            }
        }
    }
}
