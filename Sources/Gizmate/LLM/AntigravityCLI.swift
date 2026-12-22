import Foundation

/// Gemini on a Google AI Pro/Ultra plan, through the person's own `agy`
/// (Antigravity CLI) over ACP: JSON-RPC 2.0 on stdio,
/// one process kept for the app's life. The login is agy's own, in the
/// system keychain, so someone who already uses agy is already signed in.
/// Text only, and slow on Google's side: about a minute for a short answer
/// when this was written.
enum AntigravityCLI {
    static var executable: URL? { CLITools.path("agy") }
    static let installCommand = "curl -fsSL https://antigravity.google/cli/install.sh | bash"

    static func status() async -> CLIStatus.State {
        guard executable != nil else { return .notInstalled }
        do {
            _ = try await connection.newSession()
            return .signedIn
        } catch {
            return .signedOut
        }
    }

    /// agy opens the browser on its own localhost redirect.
    static func signIn() async throws {
        _ = try await connection.call("authenticate", ["methodId": "oauth-personal"], timeout: 300)
    }

    /// Signs agy out on this Mac, the terminal's included.
    static func signOut() async {
        _ = try? await connection.call("logout", [:])
    }

    /// `agy models`: `id<TAB>name` lines. The effort is part of the id.
    static func models() async -> [CloudModelDiscovery.DiscoveredModel] {
        guard let executable else { return [] }
        var env = CLITools.environment
        env["AGY_CLI_DISABLE_AUTO_UPDATE"] = "true"
        let (_, output) = await CLIProcess.run(executable, ["models"], environment: env, timeout: 30)
        return output.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            guard parts.count == 2, parts[0].range(of: #"^[\w.-]+$"#, options: .regularExpression) != nil else { return nil }
            return .init(id: parts[0], displayName: parts[1])
        }
    }
}

extension AntigravityCLI {
    /// The one `agy acp` process. agy reads its system prompt from a file, so
    /// every call runs as one agent and carries the gizmo's own instructions at
    /// the top of its message (a per-call prompt would make calls wait in line).
    static let connection = ACPConnection(name: "Antigravity", directory: GizmatePaths.root.appending(path: "antigravity")) {
        guard let executable else { throw CLIError("Antigravity is not installed. Install it on the Providers page.") }
        let gemini = GizmatePaths.root.appending(path: "antigravity/.gemini")
        let file = gemini.appending(path: "config/agents/gizmate/agent.md")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try """
        ---
        name: gizmate
        mainAgent: true
        tools: [command_status]
        ---
        \(ACPConnection.agentPrompt)
        """.write(to: file, atomically: true, encoding: .utf8)
        var env = CLITools.environment
        env["AGY_CLI_DISABLE_AUTO_UPDATE"] = "true"
        return CLIProcess(executable, ["acp", "--gemini-dir", gemini.path, "--agent", "gizmate"],
                          environment: env, directory: gemini.deletingLastPathComponent())
    }
}

struct AntigravityClient: LLMBackend {
    let model: String

    func complete(systemPrompt: String, userPrompt: String, images: [ImageInput], thinkingLevel: ThinkingLevel,
                  onPartial: @escaping (String) -> Void) async throws -> String {
        guard images.isEmpty else { throw CLIError("Antigravity cannot look at pictures.") }
        return try await AntigravityCLI.connection.complete(model: model, system: systemPrompt, user: userPrompt, images: [], onPartial: onPartial)
    }
}

/// A value several queues read and write.
final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value { lock.withLock { stored } }
    func mutate<T>(_ body: (inout Value) -> T) -> T { lock.withLock { body(&stored) } }
}
