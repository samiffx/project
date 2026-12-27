import SwiftUI

struct ContentView: View {
    @StateObject private var syncService = CatalogSyncService.shared
    @State private var enabledPatchIDs: Set<String> = []
    @State private var statusBanner: String = ""

    // তোমার IPA-এর বর্তমান Build নম্বর (Info.plist থেকে নিলে সেটাই বসাও)
    private let currentBuildNumber: Int = 1

    private var appSettings: RemoteAppSettings? {
        syncService.catalog?.appSettings
    }

    var body: some View {
        NavigationStack {
            List {
                // Service / Build Policy Status
                if let catalog = syncService.catalog {
                    if catalog.servicePaused {
                        Section {
                            Text("IPA service is currently paused from Yumi Fov Dash.")
                                .foregroundStyle(.orange)
                        }
                    } else if !syncService.isBuildAllowed(currentBuild: currentBuildNumber) {
                        Section {
                            Text("Build \(currentBuildNumber) is below minimum allowed (\(catalog.buildPolicy.minBuild)).")
                                .foregroundStyle(.red)
                        }
                    }
                }

                // Remote Patches + Toggle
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
                                            .background(.ultraThinMaterial)
                                            .clipShape(Capsule())
                                    }
                                    Text("\(patch.game) • v\(patch.version)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .disabled(syncService.catalog?.servicePaused == true)
                        }
                    } else {
                        Text("No active patches available.")
                            .foregroundStyle(.secondary)
                    }
                }

                if !statusBanner.isEmpty {
                    Section("Status") {
                        Text(statusBanner).font(.footnote)
                    }
                }

                if let err = syncService.lastSyncError {
                    Section("Sync Error") {
                        Text(err).font(.footnote).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(appSettings?.appName ?? "Yumi Fov")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(appSettings?.channelHandle ?? "@samiffx")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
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
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial)
            }
            .task {
                await syncService.syncCatalog(downloadPatches: true)
            }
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
                statusBanner = "Applied \(patch.name) from verified cache."
            } catch {
                enabledPatchIDs.remove(patch.id)
                statusBanner = "Failed to apply \(patch.name): \(error.localizedDescription)"
            }
        } else {
            restorePatch(for: patch)
            enabledPatchIDs.remove(patch.id)
            statusBanner = "Restored \(patch.name)."
        }
    }

    private func applyPatchFile(_ fileURL: URL, for patch: RemotePatchItem) throws {
        // এখানে তোমার বিদ্যমান apply/inject/copy লজিক বসাও
        // patch.bundleId, patch.targetPath1, patch.targetPath2 ব্যবহার করতে পারবে
        _ = fileURL
        _ = patch
    }

    private func restorePatch(for patch: RemotePatchItem) {
        // এখানে তোমার বিদ্যমান restore লজিক বসাও
        _ = patch
    }
}
