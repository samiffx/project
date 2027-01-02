    static func resolveAppContainerPath(
        bundleID: String,
        prepareAccess: ((String) -> Void)? = nil
    ) -> String? {
        guard (try? PatchPathValidator.canonicalBundleIdentifier(bundleID)) == bundleID else {
            return nil
        }

        let liveCurrentPath = currentAppContainerPath(bundleID: bundleID)
        if let liveCurrentPath, isMissingContainer(at: liveCurrentPath) {
            return nil
        }

        func readableIdentity(_ path: String) -> ContainerPathCache.Identity? {
            guard !isMissingContainer(at: path),
                  let identity = containerPathIdentity(path) else { return nil }
            let descriptor = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
            guard descriptor >= 0 else { return nil }
            defer { close(descriptor) }
            var opened = stat()
            guard fstat(descriptor, &opened) == 0,
                  UInt64(truncatingIfNeeded: opened.st_dev) == identity.device,
                  UInt64(opened.st_ino) == identity.inode else { return nil }
            return identity
        }

        func accessibleIdentity(_ path: String) -> ContainerPathCache.Identity? {
            if let identity = readableIdentity(path) { return identity }
            if let prepareAccess {
                prepareAccess(path)
                return readableIdentity(path)
            }
            let grant = grantContainerAccess(path)
            defer { if grant >= 0 { SandboxAccess.release(grant) } }
            return readableIdentity(path)
        }

        if let currentPath = liveCurrentPath,
           let cached = resolvedPathCache.path(for: bundleID, currentPath: currentPath, validate: { path, identity in
               !isMissingContainer(at: path) && accessibleIdentity(path) == identity
           }) {
            log("patch: validated current container cache hit \(bundleID)")
            return cached
        }

        func cacheAndReturn(_ path: String) -> String? {
            let canonical = ContainerDiscoveryMerger.canonicalPath(path)
            guard isApplicationContainerPath(canonical),
                  !isMissingContainer(at: canonical),
                  let identity = accessibleIdentity(canonical) else { return nil }
            resolvedPathCache.store(
                bundleID: bundleID,
                path: canonical,
                identity: identity,
                persist: true
            )
            return canonical
        }

        if let currentPath = liveCurrentPath {
            return cacheAndReturn(currentPath)
        }

        let steps: [ContainerPathLookup.Step] = [
            .init(source: "targeted LaunchServices", lookup: {
                guard let path = appDataContainerPathForBundleID(bundleID),
                      !isMissingContainer(at: path) else { return nil }
                return path
            }),
            .init(source: "compact catalog", lookup: {
                let matches = cachedLaunchServicesCatalog()?.entries.filter {
                    $0.kind == .application && $0.bundleID == bundleID
                } ?? []
                return matches.first { !isMissingContainer(at: $0.containerPath) }?.containerPath
            }),
            .init(source: "MHA-C2", lookup: {
                var error: NSString?
                guard let path = MCMActivateContainerPath(2, bundleID, false, &error),
                      !isMissingContainer(at: path) else { return nil }
                return path
            }),
            .init(source: "LaunchServices store", lookup: {
                guard let path = launchServicesSnapshot()?.containerPath(forBundleID: bundleID),
                      !isMissingContainer(at: path) else { return nil }
                return path
            }),
            .init(source: "container index", lookup: {
                guard let path = worse_query_identifier_paths()[bundleID],
                      !isMissingContainer(at: path) else { return nil }
                return path
            }),
            .init(source: "filesystem metadata", lookup: {
                resolveAppContainerPathByMetadataScan(bundleID: bundleID)
            })
        ]
        guard let match = ContainerPathLookup.resolve(steps, validate: cacheAndReturn) else { return nil }
        log("patch: \(match.source) resolved \(bundleID)")
        return match.path
    }
