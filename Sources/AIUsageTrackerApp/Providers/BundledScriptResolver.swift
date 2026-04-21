import Foundation

struct BundledScriptResolver {
    struct Resolution {
        let executableURL: URL
        let workingDirectoryURL: URL?
    }

    enum ResolverError: LocalizedError {
        case scriptNotFound(String)
        case extractionFailed(String)

        var errorDescription: String? {
            switch self {
            case let .scriptNotFound(message), let .extractionFailed(message):
                return message
            }
        }
    }

    private let fileManager: FileManager
    private let environment: [String: String]
    private let bundle: Bundle
    private let repoRootURL: URL

    init(
        fileManager: FileManager = .default,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        bundle: Bundle = .main,
        repoRootURL: URL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Providers
            .deletingLastPathComponent() // AIUsageTrackerApp
            .deletingLastPathComponent() // Sources
    ) {
        self.fileManager = fileManager
        self.environment = environment
        self.bundle = bundle
        self.repoRootURL = repoRootURL
    }

    func resolveShellScript(
        envOverride: String,
        scriptRelativePath: String,
        bundledTreeRoot: String,
        executableRelativePaths: Set<String> = []
    ) throws -> Resolution {
        let normalizedScriptRelativePath = normalize(relativePath: scriptRelativePath)
        let normalizedTreeRoot = normalize(relativePath: bundledTreeRoot)
        let execPaths = Set(executableRelativePaths.map(normalize(relativePath:)))

        if let explicitPath = environment[envOverride], !explicitPath.isEmpty {
            let explicitURL = URL(fileURLWithPath: explicitPath)
            guard fileManager.fileExists(atPath: explicitURL.path) else {
                throw ResolverError.scriptNotFound(
                    "Unable to find script at \(explicitPath) from \(envOverride)."
                )
            }

            if !fileManager.isExecutableFile(atPath: explicitURL.path) {
                try ensureExecutable(at: explicitURL)
            }

            return Resolution(executableURL: explicitURL, workingDirectoryURL: explicitURL.deletingLastPathComponent())
        }

        if let devURL = resolveFromDevelopmentPaths(
            scriptRelativePath: normalizedScriptRelativePath,
            bundledTreeRoot: normalizedTreeRoot
        ) {
            if !fileManager.isExecutableFile(atPath: devURL.path) {
                try ensureExecutable(at: devURL)
            }
            return Resolution(executableURL: devURL, workingDirectoryURL: devURL.deletingLastPathComponent())
        }

        if let bundledRoot = resolveBundledRoot(named: normalizedTreeRoot) {
            return try stageBundledTree(
                bundledRoot: bundledRoot,
                bundledTreeRoot: normalizedTreeRoot,
                scriptRelativePath: normalizedScriptRelativePath,
                executableRelativePaths: execPaths
            )
        }

        throw ResolverError.scriptNotFound(
            "Unable to find \(normalizedScriptRelativePath). Set \(envOverride), run from the project root, or use the bundled app resources."
        )
    }

    private func resolveFromDevelopmentPaths(scriptRelativePath: String, bundledTreeRoot: String) -> URL? {
        var candidates: [URL] = [
            URL(fileURLWithPath: fileManager.currentDirectoryPath).appendingPathComponent(scriptRelativePath),
            repoRootURL.appendingPathComponent(scriptRelativePath),
        ]

        var treeURL = repoRootURL
            .appendingPathComponent("Sources", isDirectory: true)
            .appendingPathComponent("AIUsageTrackerApp", isDirectory: true)
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent(bundledTreeRoot, isDirectory: true)
        for part in scriptRelativePath.split(separator: "/") where !part.isEmpty {
            treeURL = treeURL.appendingPathComponent(String(part))
        }
        candidates.append(treeURL)

        return candidates.first(where: { fileManager.fileExists(atPath: $0.path) })
    }

    private func resolveBundledRoot(named bundledTreeRoot: String) -> URL? {
        for base in resourceDirectoryCandidates() {
            let candidates = [
                base.appendingPathComponent(bundledTreeRoot, isDirectory: true),
                base.appendingPathComponent("Resources", isDirectory: true)
                    .appendingPathComponent(bundledTreeRoot, isDirectory: true),
            ]

            for candidate in candidates where fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    /// SwiftPM places resources in a sibling `PackageName_TargetName.bundle`. Installed `.app` copies
    /// that bundle under `Contents/Resources/`. Search those roots so `RuntimeSupport/` resolves.
    private func resourceDirectoryCandidates() -> [URL] {
        var results: [URL] = []
        func appendUnique(_ url: URL?) {
            guard let url, fileManager.fileExists(atPath: url.path) else { return }
            if !results.contains(where: { $0.path == url.path }) {
                results.append(url)
            }
        }

        appendUnique(bundle.resourceURL)
        appendUnique(Bundle.main.resourceURL)
        appendUnique(Bundle.main.bundleURL.appendingPathComponent("Contents/Resources", isDirectory: true))

        if let resources = Bundle.main.resourceURL {
            appendUnique(resources)
            if let subs = try? fileManager.contentsOfDirectory(
                at: resources,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) {
                for sub in subs where sub.pathExtension == "bundle" {
                    appendUnique(sub.appendingPathComponent("Contents/Resources", isDirectory: true))
                }
            }
        }

        let executableParent = Bundle.main.bundleURL.deletingLastPathComponent()
        if let subs = try? fileManager.contentsOfDirectory(
            at: executableParent,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) {
            for sub in subs where sub.pathExtension == "bundle" {
                appendUnique(sub.appendingPathComponent("Contents/Resources", isDirectory: true))
            }
        }

        return results
    }

    private func stageBundledTree(
        bundledRoot: URL,
        bundledTreeRoot: String,
        scriptRelativePath: String,
        executableRelativePaths: Set<String>
    ) throws -> Resolution {
        let cacheBaseURL = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let stagingRoot = cacheBaseURL
            .appendingPathComponent("AIUsageTracker", isDirectory: true)
            .appendingPathComponent("BundledScripts", isDirectory: true)
            .appendingPathComponent(bundledTreeRoot, isDirectory: true)

        if fileManager.fileExists(atPath: stagingRoot.path) {
            try fileManager.removeItem(at: stagingRoot)
        }
        try fileManager.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
        try copyDirectoryContents(from: bundledRoot, to: stagingRoot)

        let allExecutables = executableRelativePaths.union([scriptRelativePath])
        for path in allExecutables {
            let executableURL = stagingRoot.appendingPathComponent(path)
            if fileManager.fileExists(atPath: executableURL.path) {
                try ensureExecutable(at: executableURL)
            }
        }

        let stagedScriptURL = stagingRoot.appendingPathComponent(scriptRelativePath)
        guard fileManager.fileExists(atPath: stagedScriptURL.path) else {
            throw ResolverError.extractionFailed(
                "Bundled script \(scriptRelativePath) was not staged from \(bundledTreeRoot)."
            )
        }

        return Resolution(executableURL: stagedScriptURL, workingDirectoryURL: stagedScriptURL.deletingLastPathComponent())
    }

    private func copyDirectoryContents(from sourceRoot: URL, to destinationRoot: URL) throws {
        guard let enumerator = fileManager.enumerator(
            at: sourceRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            throw ResolverError.extractionFailed("Failed to enumerate bundled resources at \(sourceRoot.path).")
        }

        for case let sourceURL as URL in enumerator {
            let relativePath = sourceURL.path.replacingOccurrences(of: sourceRoot.path + "/", with: "")
            let destinationURL = destinationRoot.appendingPathComponent(relativePath)
            let values = try sourceURL.resourceValues(forKeys: [.isDirectoryKey])

            if values.isDirectory == true {
                try fileManager.createDirectory(at: destinationURL, withIntermediateDirectories: true)
            } else {
                try fileManager.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                if fileManager.fileExists(atPath: destinationURL.path) {
                    try fileManager.removeItem(at: destinationURL)
                }
                try fileManager.copyItem(at: sourceURL, to: destinationURL)
            }
        }
    }

    private func ensureExecutable(at url: URL) throws {
        let current = (try? fileManager.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.uint16Value ?? 0o644
        let newPermissions = NSNumber(value: Int(current | 0o755))
        try fileManager.setAttributes([.posixPermissions: newPermissions], ofItemAtPath: url.path)
    }

    private func normalize(relativePath: String) -> String {
        relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}
