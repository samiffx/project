import SwiftUI
import Foundation
import CryptoKit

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
            request.cachePolicy = URLRequest.CachePolicy.reloadIgnoringLocalCacheData
            request.timeoutInterval = 20

            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw CatalogSyncError.badStatus(http.statusCode)
            }

            let decoded = try JSONDecoder().decode(RemoteCatalogResponse.self, from: data)
            self.catalog = decoded
            try? data.write(to: manifestCacheURL, options: Data.WritingOptions.atomic)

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
        request.cachePolicy = URLRequest.CachePolicy.reloadIgnoringLocalCacheData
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

        try data.write(to: destination, options: Data.WritingOptions.atomic)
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

struct ContentView: View {
    @StateObject private var syncService = CatalogSyncService.shared
    @State private var enabledPatchIDs: Set<String> = []
    @State private var statusBanner: String = ""

    private var currentBuildNumber: Int {
        let raw = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return Int(raw) ?? 1
    }

    private var appSettings: RemoteAppSettings? {
        syncService.catalog?.appSettings
    }

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack {
                    contentList
                }
            } else {
                NavigationView {
                    contentList
                }
            }
        }
    }

    private var contentList: some View {
        List {
            if let catalog = syncService.catalog {
                if catalog.servicePaused {
                    Section {
                        Text("IPA service is currently paused from Yumi Fov Dash.")
                            .foregroundColor(.orange)
                    }
                } else if !syncService.isBuildAllowed(currentBuild: currentBuildNumber) {
                    Section {
                        Text("Build \(currentBuildNumber) is below minimum allowed (\(catalog.buildPolicy.minBuild)).")
                            .foregroundColor(.red)
                    }
                }
            }

            Section("Remote Patches") {
                if let patches = syncService.catalog?.patches, !patches.isEmpty {
                    ForEach(patches) { patch in
                        Toggle(isOn: bindingForPatch(patch)) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(patch.name).font(.headline)
                                    Text(patch.statusText)
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.18))
                                        .clipShape(Capsule())
                                }
                                Text("\(patch.game) • v\(patch.version)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .disabled(syncService.catalog?.servicePaused == true)
                    }
                } else {
                    Text("No active patches available.")
                        .foregroundColor(.secondary)
                }
            }

            if !statusBanner.isEmpty {
                Section("Status") {
                    Text(statusBanner).font(.footnote)
                }
            }

            if let err = syncService.lastSyncError {
                Section("Sync Error") {
                    Text(err).font(.footnote).foregroundColor(.red)
                }
            }
        }
        .navigationTitle(appSettings?.appName ?? "Yumi Fov")
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Text(appSettings?.channelHandle ?? "@samiffx")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await syncService.syncCatalog(downloadPatches: true) }
                } label: {
                    if syncService.isSyncing {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Text(appSettings?.footerText ?? "Yumi Fov • READY")
                .font(.caption2)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial)
        }
        .task {
            await syncService.syncCatalog(downloadPatches: true)
        }
    }

    private func bindingForPatch(_ patch: RemotePatchItem) -> Binding<Bool> {
        Binding(
            get: { enabledPatchIDs.contains(patch.id) },
            set: { isOn in
                Task { await handleToggle(patch: patch, enable: isOn) }
            }
        )
    }

    private func handleToggle(patch: RemotePatchItem, enable: Bool) async {
        if enable {
            do {
                let fileURL: URL
                if let existing = syncService.localPatchURL(for: patch.id) {
                    fileURL = existing
                } else {
                    fileURL = try await syncService.downloadAndVerify(patch: patch)
                }
                try applyPatchFile(fileURL, for: patch)
                enabledPatchIDs.insert(patch.id)
                if statusBanner.isEmpty || statusBanner.hasPrefix("Restored") {
                    statusBanner = "Applied \(patch.name) from verified cache."
                }
            } catch {
                enabledPatchIDs.remove(patch.id)
                statusBanner = "Failed to apply \(patch.name): \(error.localizedDescription)"
            }
        } else {
            restorePatch(for: patch)
            enabledPatchIDs.remove(patch.id)
        }
    }

    private func resolvedTargetPaths(for patch: RemotePatchItem) -> [String] {
        let fm = FileManager.default
        let ownDocsURL = fm.urls(for: .documentDirectory, in: .userDomainMask).first
        let trimmedBundleID = patch.bundleId.trimmingCharacters(in: .whitespacesAndNewlines)

        let containerRootPath: String? = {
            guard !trimmedBundleID.isEmpty else { return nil }
            return ContainerStore.resolveAppContainerPath(bundleID: trimmedBundleID)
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

    private func resolvedTargetURLs(for patch: RemotePatchItem) -> [URL] {
        resolvedTargetPaths(for: patch).map { URL(fileURLWithPath: $0) }
    }

    private func applyPatchFile(_ fileURL: URL, for patch: RemotePatchItem) throws {
        let fm = FileManager.default
        let targets = resolvedTargetURLs(for: patch)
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
        let safeBundle = patch.bundleId.isEmpty ? "default" : patch.bundleId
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
            statusBanner = "Staged \(patch.name); replace failed: \(replaceErrors.joined(separator: "; "))"
        } else if replacedCount > 0 {
            statusBanner = "Replaced \(replacedCount) target file(s) for \(patch.name)."
        } else if !targets.isEmpty {
            statusBanner = "Target file not found on device; staged \(patch.name) locally."
        } else {
            statusBanner = "Staged \(patch.name) locally (no target path configured)."
        }
    }

    private func restorePatch(for patch: RemotePatchItem) {
        let fm = FileManager.default
        let targetPaths = Set(resolvedTargetPaths(for: patch))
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
        let safeBundle = patch.bundleId.isEmpty ? "default" : patch.bundleId
        let stagedDir = docs
            .appendingPathComponent("YumiFovCache/staged/\(safeBundle)", isDirectory: true)
        try? fm.removeItem(at: stagedDir)

        if !restoreErrors.isEmpty {
            statusBanner = "Restore partial/failed for \(patch.name): \(restoreErrors.joined(separator: "; "))"
        } else if restoredCount > 0 {
            statusBanner = "Restored \(restoredCount) target file(s) from BackupCenter."
        } else {
            statusBanner = "Restored \(patch.name) (staged cache cleared)."
        }
    }
}
