import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.appLanguage) private var language
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appTheme) private var theme
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var themeManager: AppThemeManager
    @EnvironmentObject private var patchDraftCoordinator: PatchDraftCoordinator
    @EnvironmentObject private var patchStore: PatchProjectStore
    @EnvironmentObject private var repositoryStore: PackageRepositoryStore
    @State private var tabNavigation: AppTabNavigationState
    @State private var activatedTabs: Set<Int>
    @State private var showSettings = false
    @State private var showLogs = false
    @StateObject private var scanCoordinator = ScanCoordinator()

    init() {
#if targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        let initialTab: Int
        if arguments.contains("--simulate-new-tab")
            || arguments.contains("--simulate-sources-tab")
            || arguments.contains("--simulate-installed-tab")
            || arguments.contains("--simulate-patch-tab")
            || arguments.contains("--simulate-features-tab") {
            initialTab = 0
        } else if arguments.contains("--simulate-files-tab") {
            initialTab = 4
        } else if arguments.contains("--simulate-search-tab") {
            initialTab = 5
        } else if arguments.contains("--simulate-cleaner-tab") {
            initialTab = 6
        } else if arguments.contains("--simulate-wallpaper-tab") {
            initialTab = 7
        } else {
            initialTab = 0
        }
        _tabNavigation = State(initialValue: AppTabNavigationState(selectedTab: initialTab))
        _activatedTabs = State(initialValue: [initialTab])
        _showSettings = State(
            initialValue: arguments.contains("--simulate-settings")
        )
#else
        _tabNavigation = State(initialValue: AppTabNavigationState())
        _activatedTabs = State(initialValue: [AppSection.home.rawValue])
#endif
    }

    private var isDeviceAccessAllowed: Bool {
#if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--simulate-access") {
            return true
        }
#endif
        let v = AppInfo.versionTuple
        let policySupported = ExploitSupportPolicy.isSupported(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild
        )
        return (appState.isSupported && policySupported) || AirLiftService.usesAirLiftHomeMode
    }

    var body: some View {
        Group {
            if isDeviceAccessAllowed {
                GeometryReader { geometry in
                    Group {
                        if usesSidebar(in: geometry.size) {
                            regularLayout(sidebarWidth: sidebarWidth(in: geometry.size))
                        } else {
                            compactLayout
                        }
                    }
                }
            } else {
                UnsupportedDeviceGateView(onOpenLogs: openLogs)
            }
        }
        .background { LiquidGlassBackdrop() }
        .tint(theme.accent)
        .onChange(of: patchDraftCoordinator.request?.id) { requestID in
            if requestID != nil && isDeviceAccessAllowed { focusSharedDocument() }
        }
        .onChange(of: patchDraftCoordinator.importRequest?.id) { requestID in
            if requestID != nil && isDeviceAccessAllowed { focusSharedDocument() }
        }
        .onChange(of: patchDraftCoordinator.sharedNavigationID) { _ in
            if isDeviceAccessAllowed { focusSharedDocument() }
        }
        .onChange(of: patchDraftCoordinator.sharedReceiptID) { _ in
            showSettings = false
            showLogs = false
            scanCoordinator.hide()
        }
        .onChange(of: tabNavigation.selectedTab) { newValue in
            activatedTabs.insert(newValue)
        }
        .onAppear {
            guard isDeviceAccessAllowed else { return }
            tabNavigation.reconcileSelection(with: featureVisibility)
            activatedTabs.insert(selectedVisibleSection.rawValue)
            if patchDraftCoordinator.sharedDestination != nil { focusSharedDocument() }
#if !targetEnvironment(simulator)
            if SandboxAccess.needsWorseQuery, SandboxAccess.appGroup == nil {
                AppNoticeCenter.shared.show(
                    kind: .warning,
                    title: language.text("appgroup.title"),
                    message: language.text("appgroup.message"),
                    duration: 7.5
                )
            }
#endif
        }
        .environmentObject(scanCoordinator)
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(themeManager)
                .environment(\.appTheme, themeManager.palette)
        }
        .sheet(isPresented: $showLogs) {
            LogView()
                .environment(\.appTheme, themeManager.palette)
        }
        .sheet(isPresented: $scanCoordinator.isPresented) {
            ScanProgressSheet()
                .environmentObject(scanCoordinator)
                .environment(\.appLanguage, language)
                .environment(\.appTheme, themeManager.palette)
        }
        .patchStorePresentation(patchStore)
        .repositoryStorePresentation(repositoryStore, patchStore: patchStore)
    }

    @ViewBuilder
    private var compactLayout: some View {
        if #available(iOS 26.0, *) {
            compactTabs
                .tabBarMinimizeBehavior(reduceMotion ? .never : .onScrollDown)
        } else {
            compactTabs
        }
    }

    private var compactTabs: some View {
        TabView(selection: Binding(
            get: { selectedVisibleSection.rawValue },
            set: { value in
                guard let section = AppSection(rawValue: value) else { return }
                selectSection(section)
            }
        )) {
            ForEach(featureVisibility.visibleSections) { section in
                Group {
                    if activatedTabs.contains(section.rawValue) {
                        sectionContent(section)
                    } else {
                        Color.clear
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if section == selectedVisibleSection { scanBannerOverlay }
                }
                .tabItem {
                    CompactTabLabel(
                        title: language.text(section.titleKey),
                        systemImage: section.systemImage
                    )
                }
                .tag(section.rawValue)
            }
        }
    }

    // Keep each visited section alive on iPad as well as iPhone. Recreating
    // the detail on every sidebar tap restarted scans while old workers were
    // still running and discarded the user's navigation state.
    private var sectionStack: some View {
        ZStack {
            ForEach(featureVisibility.visibleSections) { section in
                if activatedTabs.contains(section.rawValue) {
                    let isSelected = section == selectedVisibleSection
                    sectionContent(section)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .opacity(isSelected ? 1 : 0)
                        .allowsHitTesting(isSelected)
                        .accessibilityHidden(!isSelected)
                        .zIndex(isSelected ? 1 : 0)
                }
            }
        }
    }

    @ViewBuilder
    private func regularLayout(sidebarWidth: CGFloat) -> some View {
        if #available(iOS 16.0, *) {
            NavigationSplitView {
                sidebarList
                    .navigationTitle("5013")
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationSplitViewColumnWidth(min: 240, ideal: sidebarWidth, max: 340)
            } detail: {
                sectionDetail
            }
            .navigationSplitViewStyle(.balanced)
        } else {
            HStack(spacing: 0) {
                sidebarList
                    .frame(width: sidebarWidth)

                Divider()

                sectionDetail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var sectionDetail: some View {
        sectionStack
            .safeAreaInset(edge: .bottom, spacing: 0) {
                scanBannerOverlay
            }
    }

    private func usesSidebar(in size: CGSize) -> Bool {
        // A regular size class alone also occurs on some landscape phones.
        // Keep the detail usable in Stage Manager and iPad split-screen windows.
        horizontalSizeClass == .regular
            && UIDevice.current.userInterfaceIdiom == .pad
            && size.width >= 760
    }

    private func sidebarWidth(in size: CGSize) -> CGFloat {
        let preferredWidth: CGFloat = dynamicTypeSize.isAccessibilitySize ? 320 : 280
        return min(preferredWidth, max(240, size.width * 0.32))
    }

    private var sidebarHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            AppLogo(size: 48)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("5013")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.primary)
                Text(language.text("home.hero.suite"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func sidebarRow(_ section: AppSection) -> some View {
        let isSelected = section == selectedVisibleSection
        return Button {
            selectSection(section)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: section.systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isSelected ? theme.accent : Color.secondary)
                    .frame(minWidth: 28)
                    .accessibilityHidden(true)

                Text(language.text(section.titleKey))
                    .font(.body.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(theme.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? theme.accentSoft : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? theme.accent.opacity(0.35) : Color.clear,
                        lineWidth: 0.85
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var scanBannerOverlay: some View {
        if scanCoordinator.isRunning && !scanCoordinator.isPresented {
            ScanRunningBanner()
                .environmentObject(scanCoordinator)
                .environment(\.appLanguage, language)
        }
    }

    private var sidebarList: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    sidebarHeader

                    VStack(alignment: .leading, spacing: 10) {
                        Text(language.text("home.quick_jump"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .accessibilityAddTraits(.isHeader)

                        VStack(spacing: 4) {
                            ForEach(featureVisibility.visibleSections) { section in
                                sidebarRow(section)
                            }
                        }
                    }

                    Spacer(minLength: 12)

                    VStack(alignment: .leading, spacing: 6) {
                        Divider()
                            .padding(.bottom, 6)

                        sidebarUtility(
                            title: language.text("settings.title"),
                            systemImage: "gearshape",
                            action: openSettings
                        )
                        sidebarUtility(
                            title: language.text("home.card.logs"),
                            systemImage: "apple.terminal",
                            action: openLogs
                        )
                        Text(language.text("common.version", AppInfo.appVersion))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 14)
                            .padding(.top, 8)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .topLeading)
            }
        }
        .background { LiquidGlassBackdrop() }
    }

    private func sidebarUtility(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 28)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func selectSection(_ section: AppSection) {
        activatedTabs.insert(section.rawValue)
        tabNavigation.select(section.rawValue)
    }

    private func focusSharedDocument() {
        // Installed is a feature-hub destination, not a visible tab. Keep the
        // navigation request independent of the short-lived import work item.
        showSettings = false
        showLogs = false
        scanCoordinator.hide()
        selectSection(.home)
    }

    @ViewBuilder
    private func sectionContent(_ section: AppSection) -> some View {
        if AirLiftService.usesAirLiftHomeMode && ![AppSection.home, .new, .sources, .search].contains(section) {
            AirLiftView()
        } else {
        switch section {
        case .home:
            FeatureHubView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .new:
            RepositoryNewView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .sources:
            RepositorySourcesView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .installed:
            PatchProjectsView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .files:
            AppDataBrowserView(
                tabSession: filesTabSession,
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .search:
            RepositorySearchView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        case .cleaner:
            CleanerView(onOpenSettings: openSettings)
        case .backup:
            BackupTabView()
        case .wallpapers:
            WallpaperLabView(
                onOpenSettings: openSettings,
                onOpenLogs: openLogs
            )
        }
        }
    }

    private var filesTabSession: Binding<FilesTabSession> {
        Binding(
            get: { tabNavigation.filesTabs },
            set: { tabNavigation.setFilesTabs($0) }
        )
    }

    private var featureVisibility: FeatureVisibility {
        FeatureVisibility(
            selectedSections: [.home, .files, .search, .cleaner, .wallpapers],
            wallpapersSupported: WallpaperFeatureSupportPolicy.isSupported(
                major: AppInfo.versionTuple.major
            ),
            developerModeEnabled: true
        )
    }

    private var selectedVisibleSection: AppSection {
        let selected = AppSection(rawValue: tabNavigation.selectedTab)
        return selected.flatMap {
            featureVisibility.isVisible($0) ? $0 : nil
        } ?? .home
    }

    private func openSettings() {
        showSettings = true
    }

    private func openLogs() {
        showLogs = true
    }
}

private struct CompactTabLabel: View {
    let title: String
    let systemImage: String

    @ViewBuilder
    var body: some View {
        if let image = UIImage(
            systemName: systemImage,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
        )?.withRenderingMode(.alwaysTemplate) {
            Image(uiImage: image)
        } else {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .medium))
        }
        Text(title)
    }
}

private struct UnsupportedDeviceGateView: View {
    @Environment(\.appLanguage) private var language
    @Environment(\.appTheme) private var theme
    let onOpenLogs: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(theme.telemetryRed.opacity(0.14))
                            .frame(width: 78, height: 78)
                        Circle()
                            .strokeBorder(theme.telemetryRed.opacity(0.32), lineWidth: 1)
                            .frame(width: 78, height: 78)
                        Image(systemName: "xmark.shield.fill")
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundStyle(theme.telemetryRed)
                    }

                    Text(language.text("dashboard.unsupported_device"))
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)

                    Text("\(AppInfo.displayMachineName) · iOS \(AppInfo.osVersion) (\(AppInfo.osBuild))")
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(theme.telemetryRed)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(theme.telemetryRed.opacity(0.12), in: Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(theme.telemetryRed.opacity(0.28), lineWidth: 0.75)
                        )

                    Text(language.text("dashboard.unsupported_footer", AppInfo.osVersion, AppInfo.osBuild))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(22)
                .frame(maxWidth: .infinity)
                .glassSurface(cornerRadius: 26, tint: theme.telemetryRed)

                VStack(alignment: .leading, spacing: 10) {
                    Text(language.text("onboarding.versions_title"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    supportedRangeRow("iOS 15", ExploitSupportPolicy.verifiedIOS15Range)
                    supportedRangeRow("iOS 16", ExploitSupportPolicy.verifiedIOS16Range)
                    supportedRangeRow("iOS 17", ExploitSupportPolicy.verifiedIOS17Range)
                    supportedRangeRow("iOS 18", ExploitSupportPolicy.verifiedIOS18Range)
                    supportedRangeRow(
                        "iOS 26",
                        "\(ExploitSupportPolicy.verifiedIOS26BadQueryRange) · \(ExploitSupportPolicy.verifiedIOS26WorseQueryRange) · \(ExploitSupportPolicy.verifiedIOS26AirLiftFallbackRange)"
                    )
                    supportedRangeRow("iOS 27", ExploitSupportPolicy.verifiedIOS27Range)
                    supportedRangeRow("iOS 27.3", ExploitSupportPolicy.verifiedIOS27BuildGatedRange)
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .titaniumCard(cornerRadius: 22)

                Button(action: onOpenLogs) {
                    Label(language.text("tab.logs"), systemImage: "doc.text.magnifyingglass")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
                .tint(theme.accent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }

    private func supportedRangeRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
                .frame(width: 58, alignment: .leading)
            Text(value)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
