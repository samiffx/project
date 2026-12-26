class AppState: ObservableObject {
    @Published var exploitStatus: ExploitStatus = .notStarted
    @Published var unsupportedMessage: String?
    @Published var kernelExploitRunning = false

    private var autoRunAttempted = false

    var kernelExploitApplicable: Bool {
        KernelExploit.isApplicable(
            major: AppInfo.versionTuple.major,
            minor: AppInfo.versionTuple.minor,
            patch: AppInfo.versionTuple.patch,
            build: AppInfo.osBuild
        )
    }

    var isSupported: Bool { unsupportedMessage == nil }

    func detectSupport() {
        let v = AppInfo.versionTuple
        let supported = ExploitSupportPolicy.isSupported(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild
        )
#if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--simulate-access") {
            exploitStatus = .success(method: "Simulator preview")
        }
#endif

        unsupportedMessage = supported ? nil : "iOS \(AppInfo.osVersion) (\(AppInfo.osBuild))"
        if let unsupportedMessage {
            exploitStatus = .unsupported(unsupportedMessage)
            return
        }

        if KernelExploit.isLegacyContainerMode {
            if !exploitStatus.isSuccess {
                exploitStatus = .success(method: "MHA container mode")
                log("app: iOS \(AppInfo.osVersion) running in MHA/TrollStore container mode (kernel exploit skipped)")
            }
            return
        }

        if SandboxAccess.needsAirLift {
            exploitStatus = .notStarted
            return
        }

        let backend = SandboxAccess.backend
        if backend == .badQuery || backend == .worseQuery {
            runQueryAccessSetup(backend: backend, forceFresh: false)
            return
        }

        let applicable = KernelExploit.isApplicable(
            major: v.major,
            minor: v.minor,
            patch: v.patch,
            build: AppInfo.osBuild
        )
        guard applicable else { return }

        refreshKernelExploitStatus()
        maybeAutoRunKernelExploit()
    }

    private func maybeAutoRunKernelExploit() {
        guard !kernelExploitRunning,
              !exploitStatus.isSuccess,
              !exploitStatus.isFailed,
              !autoRunAttempted else { return }
        autoRunAttempted = true
        log("app: starting kernel exploit automatically")
        runKernelExploitIfNeeded()
    }

    private func refreshKernelExploitStatus() {
        guard !kernelExploitRunning else { return }

        if KernelExploit.requiresSandboxEscape {
            if KernelExploit.hasSandboxAccess() {
                if !exploitStatus.isSuccess {
                    exploitStatus = .success(method: SandboxAccess.backend.displayName)
                    log("app: existing \(SandboxAccess.backend.displayName) access is still active")
                }
            } else if exploitStatus.isSuccess {
                exploitStatus = .notStarted
                log("app: sandbox access is no longer active")
            }
        }
    }

    func runKernelExploitIfNeeded() {
        guard !SandboxAccess.needsAirLift else { return }
        let selectedBackend = SandboxAccess.backend
        if selectedBackend == .badQuery || selectedBackend == .worseQuery {
            runQueryAccessSetup(backend: selectedBackend, forceFresh: true)
            return
        }
        refreshKernelExploitStatus()
        guard !kernelExploitRunning,
              !exploitStatus.isSuccess,
              !exploitStatus.isFailed else { return }
        kernelExploitRunning = true
        exploitStatus = .notStarted
        let backend = SandboxAccess.backend
        log("app: running \(backend.displayName) access setup on background...")
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = KernelExploit.run()
            DispatchQueue.main.async {
                self.kernelExploitRunning = false
                if ok {
                    self.exploitStatus = .success(method: backend.displayName)
                    if backend == .kernel {
                        log("app: kernel access active")
                    } else {
                        log("app: \(backend.displayName) access active")
                    }
                } else {
                    self.exploitStatus = .failed(method: backend.displayName, code: -1)
                    if backend == .worseQuery && !SandboxAccess.hasAppGroup {
                        log("app: worse_query needs an App Group; re-sign with a tool that provides one")
                    } else {
                        log("app: \(backend.displayName) setup failed — relaunch the app before retrying")
                    }
                }
            }
        }
    }

    private func runQueryAccessSetup(backend: SandboxBackend, forceFresh: Bool) {
        guard !kernelExploitRunning, isSupported, kernelExploitApplicable,
              SandboxAccess.backend == backend else { return }
        kernelExploitRunning = true
        if forceFresh || SandboxAccess.lastProbeResult == nil {
            exploitStatus = .notStarted
        }
        log("app: verifying \(backend.displayName) access on background fresh=\(forceFresh)")
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = forceFresh ? KernelExploit.run() : SandboxAccess.probeCached()
            DispatchQueue.main.async {
                self.kernelExploitRunning = false
                guard self.isSupported, self.kernelExploitApplicable,
                      SandboxAccess.backend == backend else { return }
                if ok && SandboxAccess.lastProbeResult != true {
                    self.exploitStatus = .notStarted
                    return
                }
                if ok {
                    self.exploitStatus = .success(method: backend.displayName)
                    log("app: \(backend.displayName) access verified")
                } else {
                    self.exploitStatus = .failed(method: backend.displayName, code: -1)
                    log("app: \(backend.displayName) access verification failed; manual retry is available")
                }
            }
        }
    }
}
