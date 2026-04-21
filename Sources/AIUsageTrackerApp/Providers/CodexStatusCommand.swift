import Foundation

protocol CodexCommandRunning: Sendable {
    func runQuotaSnapshot(using environment: CodexEnvironmentSnapshot) async throws -> CodexQuotaCommandOutput
    func runStatus(using environment: CodexEnvironmentSnapshot) async throws -> CodexStatusCommandOutput
}

struct CodexStatusCommandRunner: CodexCommandRunning {
    func runQuotaSnapshot(using environment: CodexEnvironmentSnapshot) async throws -> CodexQuotaCommandOutput {
        let codexPath = environment.cliURL?.path ?? "/opt/homebrew/bin/codex"
        let result = try await runAppServerRPC(codexPath: codexPath)
        return try CodexQuotaCommandOutput(stdout: result.stdout, stderr: result.stderr)
    }

    func runStatus(using environment: CodexEnvironmentSnapshot) async throws -> CodexStatusCommandOutput {
        let command = environment.cliURL?.path ?? "/opt/homebrew/bin/codex"

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [command, "login", "status"]

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        try process.run()
        process.waitUntilExit()

        let stdout = String(data: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let stderr = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

        guard process.terminationStatus == 0 else {
            throw CodexProviderError.commandFailed(stderr.isEmpty ? stdout : stderr)
        }

        return CodexStatusCommandOutput(stdout: stdout, stderr: stderr)
    }

    private func runAppServerRPC(codexPath: String) async throws -> CodexProcessResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let result = try Self.executeRPCSync(codexPath: codexPath)
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func executeRPCSync(codexPath: String) throws -> CodexProcessResult {
        let resolver = BundledScriptResolver()
        let resolution = try resolver.resolveShellScript(
            envOverride: "CODEX_QUOTA_SCRIPT",
            scriptRelativePath: "codex_quota.sh",
            bundledTreeRoot: "RuntimeSupport",
            executableRelativePaths: ["codex_quota.sh"]
        )

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [resolution.executableURL.path, codexPath]
        process.currentDirectoryURL = resolution.workingDirectoryURL

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        
        try process.run()
        process.waitUntilExit()
        
        let stdout = String(data: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let stderr = String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        
        return CodexProcessResult(exitCode: process.terminationStatus, stdout: stdout, stderr: stderr)
    }
}

struct CodexStatusCommandOutput: Sendable {
    let stdout: String
    let stderr: String
}

struct CodexQuotaCommandOutput: Sendable {
    let accountJSON: String
    let rateLimitsJSON: String
    let stderr: String

    init(stdout: String, stderr: String) throws {
        let lines = stdout.split(whereSeparator: \.isNewline)
        var parsedMessages: [(id: Int?, result: String?, raw: String)] = []
        
        for line in lines {
            let lineStr = String(line)
            guard let data = lineStr.data(using: .utf8) else {
                continue
            }
            if let msg = try? JSONDecoder().decode(CodexRPCMessage.self, from: data) {
                parsedMessages.append((id: msg.id, result: msg.result, raw: lineStr))
            }
        }
        
        let account = parsedMessages.first(where: { $0.id == 1 })
        let rateLimits = parsedMessages.first(where: { $0.id == 2 })
        
        guard let accountResult = account?.result else {
            let debugInfo = "Lines: \(lines.count), parsed: \(parsedMessages.count), ids: \(parsedMessages.map { $0.id ?? -1 }), account raw: \(account?.raw.prefix(200) ?? "nil")"
            throw CodexProviderError.commandFailed("No account result. \(debugInfo). stdout: \(stdout.prefix(500))")
        }
        
        guard let rateLimitsResult = rateLimits?.result else {
            let debugInfo = "Lines: \(lines.count), parsed: \(parsedMessages.count), ids: \(parsedMessages.map { $0.id ?? -1 }), rateLimits raw: \(rateLimits?.raw.prefix(200) ?? "nil")"
            throw CodexProviderError.commandFailed("No rateLimits result. \(debugInfo). stdout: \(stdout.prefix(500))")
        }

        self.accountJSON = accountResult
        self.rateLimitsJSON = rateLimitsResult
        self.stderr = stderr
    }
}

private struct CodexRPCMessage: Decodable {
    let id: Int?
    let result: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(Int.self, forKey: .id)

        if let resultObject = try container.decodeIfPresent(CodexJSONValue.self, forKey: .result) {
            result = resultObject.jsonString
        } else {
            result = nil
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case result
    }
}

private enum CodexJSONValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: CodexJSONValue])
    case array([CodexJSONValue])
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([String: CodexJSONValue].self) {
            self = .object(value)
        } else if let value = try? container.decode([CodexJSONValue].self) {
            self = .array(value)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSON value")
        }
    }

    var jsonString: String? {
        guard let object = foundationObject,
              JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let string = String(data: data, encoding: .utf8) else {
            return nil
        }

        return string
    }

    private var foundationObject: Any? {
        switch self {
        case let .string(value):
            return value
        case let .number(value):
            return value
        case let .bool(value):
            return value
        case let .object(value):
            return value.mapValues { $0.foundationObject as Any }
        case let .array(value):
            return value.compactMap { $0.foundationObject }
        case .null:
            return NSNull()
        }
    }
}

struct CodexProcessResult: Sendable {
    let exitCode: Int32
    let stdout: String
    let stderr: String
}

enum CodexProviderError: LocalizedError {
    case commandFailed(String)

    var errorDescription: String? {
        switch self {
        case let .commandFailed(message):
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "Codex status command failed." : trimmed
        }
    }
}
