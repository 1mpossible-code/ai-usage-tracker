import Foundation

protocol CodexAuthDiscovering: Sendable {
    func inspectEnvironment() -> CodexEnvironmentSnapshot
}

protocol CodexFileManaging: Sendable {
    var homeDirectoryForCurrentUser: URL { get }
    func fileExists(atPath path: String) -> Bool
    func isExecutableFile(atPath path: String) -> Bool
    func contents(atPath path: String) -> Data?
}

extension FileManager: CodexFileManaging {}

struct CodexAuthDiscovery: CodexAuthDiscovering, Sendable {
    private static let fallbackCLIPaths = [
        "/opt/homebrew/bin/codex",
        "/usr/local/bin/codex",
        "/usr/bin/codex"
    ]

    private let environment: [String: String]
    private let fileManager: any CodexFileManaging
    private let decoder: JSONDecoder

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileManager: any CodexFileManaging = FileManager.default,
        decoder: JSONDecoder = JSONDecoder()
    ) {
        self.environment = environment
        self.fileManager = fileManager
        self.decoder = decoder
    }

    func inspectEnvironment() -> CodexEnvironmentSnapshot {
        let cliURL = locateCLI()
        let authLocation = locateAuthFile()
        let authPayload = authLocation.flatMap(loadAuthPayload)
        let diagnostics = diagnosticLines(cliURL: cliURL, authLocation: authLocation, authPayload: authPayload)

        return CodexEnvironmentSnapshot(
            cliURL: cliURL,
            authFileURL: authLocation?.url,
            authSearchPaths: authSearchPaths(),
            authFileExists: authLocation != nil,
            authPayload: authPayload,
            diagnosticMessage: diagnostics.joined(separator: "\n"),
            accountLabel: authPayload?.accountLabel,
            authMode: authPayload?.authMode
        )
    }

    private func locateCLI() -> URL? {
        let pathCandidates = (environment["PATH"] ?? "")
            .split(separator: ":")
            .map { String($0) }

        for candidate in pathCandidates {
            let url = URL(fileURLWithPath: candidate).appendingPathComponent("codex")
            if fileManager.isExecutableFile(atPath: url.path) {
                return url
            }
        }

        for path in Self.fallbackCLIPaths where fileManager.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }

        return nil
    }

    private func authSearchPaths() -> [URL] {
        let home = fileManager.homeDirectoryForCurrentUser
        return [
            home.appendingPathComponent(".codex/auth.json"),
            home.appendingPathComponent(".config/codex/auth.json")
        ]
    }

    private func locateAuthFile() -> CodexAuthLocation? {
        for url in authSearchPaths() where fileManager.fileExists(atPath: url.path) {
            return CodexAuthLocation(url: url)
        }
        return nil
    }

    private func loadAuthPayload(from location: CodexAuthLocation) -> CodexAuthPayload? {
        guard let data = fileManager.contents(atPath: location.url.path) else {
            return nil
        }

        if let payload = try? decoder.decode(CodexAuthPayload.self, from: data) {
            return payload
        }

        return CodexAuthPayload.bestEffortDecode(from: data)
    }

    private func diagnosticLines(
        cliURL: URL?,
        authLocation: CodexAuthLocation?,
        authPayload: CodexAuthPayload?
    ) -> [String] {
        var lines: [String] = []

        if let cliURL {
            lines.append("Codex CLI found at \(cliURL.path).")
        } else {
            lines.append("Codex CLI not found. Install the `codex` command-line tool and ensure it is on PATH.")
        }

        if let authLocation {
            lines.append("Codex auth file found at \(authLocation.url.path).")
            if let authPayload {
                lines.append("Auth mode: \(authPayload.authMode ?? "unknown"). Last refresh: \(authPayload.lastRefresh ?? "unknown").")
            } else {
                lines.append("Auth file exists but could not be fully parsed. Re-run `codex login` if status checks fail.")
            }
        } else {
            let searched = authSearchPaths().map(\.path).joined(separator: ", ")
            lines.append("Codex auth file missing. Checked: \(searched). Run `codex login` to authenticate this Mac.")
        }

        return lines
    }
}

struct CodexEnvironmentSnapshot: Sendable {
    let cliURL: URL?
    let authFileURL: URL?
    let authSearchPaths: [URL]
    let authFileExists: Bool
    let authPayload: CodexAuthPayload?
    let diagnosticMessage: String
    let accountLabel: String?
    let authMode: String?

    var cliCommand: String {
        cliURL?.path ?? "codex"
    }

    var authStatus: ProviderStatus {
        if cliURL == nil {
            return .unavailable
        }
        if !authFileExists {
            return .requiresAuthentication
        }
        return .available
    }
}

private struct CodexAuthLocation: Sendable {
    let url: URL
}

struct CodexAuthPayload: Codable, Sendable {
    let authMode: String?
    let openAIAPIKey: String?
    let tokens: Tokens?
    let lastRefresh: String?

    enum CodingKeys: String, CodingKey {
        case authMode = "auth_mode"
        case openAIAPIKey = "OPENAI_API_KEY"
        case tokens
        case lastRefresh = "last_refresh"
    }

    struct Tokens: Codable, Sendable {
        let accountID: String?
        let email: String?

        enum CodingKeys: String, CodingKey {
            case accountID = "account_id"
            case email
        }
    }

    var accountLabel: String? {
        if let email = tokens?.email, !email.isEmpty {
            return email
        }
        if let authMode, let accountID = tokens?.accountID {
            return "Codex \(authMode.capitalized) · \(String(accountID.prefix(8)))"
        }
        if let authMode {
            return "Codex \(authMode.capitalized)"
        }
        return nil
    }

    static func bestEffortDecode(from data: Data) -> CodexAuthPayload? {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            !object.isEmpty
        else {
            return nil
        }

        let tokens = (object["tokens"] as? [String: Any]).map {
            Tokens(
                accountID: $0["account_id"] as? String,
                email: $0["email"] as? String
            )
        }

        return CodexAuthPayload(
            authMode: object["auth_mode"] as? String,
            openAIAPIKey: object["OPENAI_API_KEY"] as? String,
            tokens: tokens,
            lastRefresh: object["last_refresh"] as? String
        )
    }
}
