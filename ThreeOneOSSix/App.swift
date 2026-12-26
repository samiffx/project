import SwiftUI
import UIKit

@main
struct ThreeOneOSSixApp: App {
    @UIApplicationDelegateAdaptor(ThreeOneOSSixAppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()
    @StateObject private var incomingURLRouter = IncomingURLRouter.shared
    @StateObject private var patchDraftCoordinator = PatchDraftCoordinator()
    @StateObject private var fileOperationCoordinator = FileOperationCoordinator()
    @StateObject private var patchStore = PatchProjectStore()
    @StateObject private var repositoryStore = PackageRepositoryStore()
    @StateObject private var migrationTaskCenter = MigrationTaskCenter()
    @StateObject private var themeManager = AppThemeManager()
    @AppStorage(AppLanguage.storageKey) private var languageCode = AppLanguage.english.rawValue
    @State private var showOnboarding = false
    @State private var showAttribution = false
    @State private var showSharedDuplicate = false
    @State private var sharedDuplicateName = ""
    @State private var sharedDuplicateChoice: Int?
    @State private var updateOffer: AppUpdateChecker.Offer?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        setupLogCapture()
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let appBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        log("app: 5013 \(appVersion) (\(appBuild)) launching — iOS \(AppInfo.osVersion) (\(AppInfo.osBuild)) \(AppInfo.machineName)")
        LegacyStorageMigration.migrateIfNeeded()
        SandboxAccess.prepare()
        TempSpaceRegistry.purgeExpired()
        OnboardingStore.markCompleted()
    }

    private var language: AppLanguage {
        AppLanguage(rawValue: languageCode) ?? .english
    }

    private func checkForUpdate() {
        // Update popup disabled
    }

    private func checkForUpdateThrottled() {
        // Update popup disabled
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()
                    .environmentObject(appState)
                    .environmentObject(patchDraftCoordinator)
                    .environmentObject(fileOperationCoordinator)
                    .environmentObject(patchStore)
                    .environmentObject(repositoryStore)
                    .environmentObject(migrationTaskCenter)
                    .environmentObject(themeManager)
                    .environment(\.appTheme, themeManager.palette)
                    .environment(\.appLanguage, language)
                    .environment(\.locale, language.locale)
            }
            .tint(themeManager.palette.accent)
            .safeAreaInset(edge: .top) {
                if let request = incomingURLRouter.currentRequest {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(language.text("shared.receiving"))
                        Text(request.url.isFileURL ? request.url.lastPathComponent : language.text("patch.title"))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .font(.caption)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(.thinMaterial)
                }
            }
            .task(id: patchDraftCoordinator.importRequest?.id) {
                await consumeExternalImport()
            }
            .task(id: incomingURLRouter.currentRequest?.id) {
                await consumeIncomingURL()
            }
            .displayIdentityAttribution(isPresented: $showAttribution, enabled: true)
            .sheet(isPresented: $showAttribution) {
                DisplayAttributionSheet()
                    .environment(\.appTheme, themeManager.palette)
                    .environment(\.appLanguage, language)
            }
            .onAppear {
                AppNoticeCenter.shared.bind(themeManager: themeManager)
                appState.detectSupport()
                migrationTaskCenter.refreshPendingResumes()
                Self.sweepSystemInbox()
            }
            .onChange(of: scenePhase) { phase in
                guard phase == .active else { return }
                AppNoticeCenter.shared.bind(themeManager: themeManager)
                Self.sweepSystemInbox(logEmpty: false)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    Self.sweepSystemInbox(logEmpty: false)
                }
                appState.detectSupport()
            }
            .alert(language.text("shared.duplicate_title"), isPresented: $showSharedDuplicate) {
                Button(language.text("shared.replace"), role: .destructive) { sharedDuplicateChoice = 1 }
                Button(language.text("shared.keep_both")) { sharedDuplicateChoice = 2 }
                Button(language.text("common.cancel"), role: .cancel) { sharedDuplicateChoice = 0 }
            } message: {
                Text(language.text("shared.duplicate_message", sharedDuplicateName))
            }
            .onOpenURL { url in
                log("app: SwiftUI onOpenURL isFile=\(url.isFileURL) extension=\(url.pathExtension)")
                incomingURLRouter.enqueue(url)
            }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                ThreeOneOSSixSceneDelegate.forwardUserActivity(activity)
            }
            .onChange(of: incomingURLRouter.overflowID) { _ in
                AppNoticeCenter.shared.show(kind: .warning, title: language.text("shared.failed"), message: language.text("shared.queue_full"))
            }
        }
    }

    @MainActor
    private static func sweepSystemInbox(logEmpty: Bool = false) {
        let pending = ExternalDocumentInbox.pendingSystemInboxFiles()
        if !pending.isEmpty {
            for url in pending {
                log("app: sweeping system inbox file=\(url.lastPathComponent) parent=\(url.deletingLastPathComponent().lastPathComponent)")
                IncomingURLRouter.shared.enqueue(url)
            }
        } else if logEmpty {
            log("app: inbox sweep empty (\(ExternalDocumentInbox.inboxDiagnosticSummary()))")
        }
    }

    private func consumeIncomingURL() async {
        guard let request = incomingURLRouter.currentRequest else { return }
        let v = AppInfo.versionTuple
        let deviceAllowed = ExploitSupportPolicy.isSupported(
            major: v.major, minor: v.minor, patch: v.patch, build: AppInfo.osBuild
        ) || AirLiftService.usesAirLiftHomeMode
        if !deviceAllowed {
            AppNoticeCenter.shared.show(
                kind: .warning,
                title: language.text("dashboard.unsupported_device"),
                message: language.text("dashboard.unsupported_message", AppInfo.osVersion)
            )
            incomingURLRouter.finish(request.id)
            return
        }
        do {
            showAttribution = false
            patchDraftCoordinator.prepareForSharedReceipt()
            let url = try await request.preparedURL()
            try Task.checkCancellation()
            let kind: ExternalDocumentKind
            if url.isFileURL { kind = await Task.detached { ExternalDocumentKind.classify(url) }.value }
            else { kind = .patch }
            log("app: processing shared document kind=\(kind.rawValue)")
            switch kind {
            case .patch:
                try await presentSharedDestination(.patches)
                try Task.checkCancellation()
                patchStore.importPackage(from: PatchImportRoute.resolve(url))
                while patchStore.isBusy { try await Task.sleep(nanoseconds: 100_000_000) }
            case .wallpaper:
                _ = try await Task.detached { try WallpaperPackageStore.importPackage(from: url) }.value
                try await presentSharedDestination(.patches)
                showSharedImportSuccess(request.url)
            case .configuration:
                _ = try await Task.detached { try MigrationConfigBackupService.importPackage(at: url) }.value
                migrationTaskCenter.refreshStoredSets()
                try await presentSharedDestination(.configurations)
                showSharedImportSuccess(request.url)
            case .saveBackup:
                _ = try await Task.detached { try AppSaveBackupService.importArchive(at: url) }.value
                try await presentSharedDestination(.backups)
                showSharedImportSuccess(request.url)
            case .fullBackup:
                _ = try await Task.detached { try FullBackupService.importArchive(at: url) }.value
                try await presentSharedDestination(.backups)
                showSharedImportSuccess(request.url)
            case .pairing:
                while AirLiftService.shared.isBusy { try await Task.sleep(nanoseconds: 100_000_000) }
                AirLiftService.shared.importPairing(at: url)
                try await presentSharedDestination(.pairing)
                while AirLiftService.shared.isBusy { try await Task.sleep(nanoseconds: 100_000_000) }
                if AirLiftService.shared.errorMessage == nil {
                    showSharedImportSuccess(request.url)
                }
            case .file:
                let existing = try await Task.detached {
                    try ExternalDocumentInbox.receivedFile(named: url.lastPathComponent)
                }.value
                var replaceExisting = false
                if let existing {
                    while hasBlockingPresentation { try await Task.sleep(nanoseconds: 100_000_000) }
                    try Task.checkCancellation()
                    sharedDuplicateName = existing.lastPathComponent
                    sharedDuplicateChoice = nil
                    showSharedDuplicate = true
                    defer { showSharedDuplicate = false }
                    while sharedDuplicateChoice == nil {
                        try await Task.sleep(nanoseconds: 100_000_000)
                    }
                    try Task.checkCancellation()
                    if sharedDuplicateChoice == 0 {
                        incomingURLRouter.finish(request.id)
                        return
                    }
                    replaceExisting = sharedDuplicateChoice == 1
                }
                let shouldReplace = replaceExisting
                let directory = try await Task.detached {
                    if shouldReplace, let existing {
                        return try ExternalDocumentInbox.replaceReceivedFile(url, existing: existing)
                    }
                    return try ExternalDocumentInbox.keepForBrowsing(url)
                }.value
                try await presentSharedDestination(.files(directory))
                showSharedImportSuccess(request.url)
            }
        } catch is CancellationError {
            return
        } catch {
            log("app: shared document import failed — \(error.localizedDescription)")
            AppNoticeCenter.shared.show(kind: .error, title: language.text("shared.failed"), message: language.errorText(error))
        }
        incomingURLRouter.finish(request.id)
    }

    private func showSharedImportSuccess(_ source: URL) {
        AppNoticeCenter.shared.show(kind: .success, title: language.text("shared.imported"), message: source.lastPathComponent)
    }

    private func presentSharedDestination(_ destination: PatchDraftCoordinator.SharedDestination) async throws {
        patchDraftCoordinator.prepareForSharedReceipt()
        while patchStore.isBusy || patchStore.passwordRequest != nil || hasBlockingPresentation {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        try Task.checkCancellation()
        patchDraftCoordinator.showSharedDestination(destination)
    }

    private var hasBlockingPresentation: Bool {
        
