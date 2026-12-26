import Foundation
import Combine

@MainActor
final class AppState: ObservableObject {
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

    private nonisolated static func executeKernelExploitOffMain() -> Bool {
        KernelExploit.run()
    }

    private nonisolated static func executeQueryProbeOffMain(forceFresh: Bool) -> (Bool, Bool?) {
        let ok = forceFresh ? KernelExploit.run() : SandboxAccess.probeCached()
        return (ok, SandboxAccess.lastProbeResult)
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
        let backend = selectedBackend
        let backendName = backend.displayName
        let hasAppGroup = SandboxAccess.hasAppGroup
        log("app: running \(backendName) access setup on background...")

        Task { [weak self] in
            let ok = await Task.detached(priority: .userInitiated) {
                Self.executeKernelExploitOffMain()
            }.value

            guard let self else { return }
            self.kernelExploitRunning = false
            if ok {
                self.exploitStatus = .success(method: backendName)
                if backend == .kernel {
                    log("app: kernel access active")
                } else {
                    log("app: \(backendName) access active")
                }
            } else {
                self.exploitStatus = .failed(method: backendName, code: -1)
                if backend == .worseQuery && !hasAppGroup {
                    log("app: worse_query needs an App Group; re-sign with a tool that provides one")
                } else {
                    log("app: \(backendName) setup failed — relaunch the app before retrying")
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
        let backendName = backend.displayName
        log("app: verifying \(backendName) access on background fresh=\(forceFresh)")

        Task { [weak self] in
            let (ok, lastProbe) = await Task.detached(priority: .userInitiated) {
                Self.executeQueryProbeOffMain(forceFresh: forceFresh)
            }.value

            guard let self else { return }
            self.kernelExploitRunning = false
            guard self.isSupported, self.kernelExploitApplicable,
                  SandboxAccess.backend == backend else { return }

            if ok && lastProbe != true {
                self.exploitStatus = .notStarted
                return
            }
            if ok {
                self.exploitStatus = .success(method: backendName)
                log("app: \(backendName) access verified")
            } else {
                self.exploitStatus = .failed(method: backendName, code: -1)
                log("app: \(backendName) access verification failed; manual retry is available")
            }
        }
    }
}
