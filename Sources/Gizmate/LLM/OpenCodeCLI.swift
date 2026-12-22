import Foundation

/// OpenCode's free models through the person's own `opencode`, over ACP.
/// There is no account:
/// an installed CLI is a connected one. The config, database and agent are
/// Gizmate's own, so the person's opencode setup (plugins, skills, a project's
/// opencode.json) changes nothing here.
enum OpenCodeCLI {
    static var executable: URL? { CLITools.path("opencode") }
    /// OpenCode 1 on purpose: 2 is a rewrite around a shared background service, without the
    /// `models --verbose` read below, and with it Gizmate lists no free model (2026-12-22).
    /// ponytail: a person who already has OpenCode 2 still gets no list; port when 1.x stops serving the free models.
    static let installCommand = "curl -fsSL https://opencode.ai/install | bash -s -- --version 1.19.6"
    private static var home: URL { GizmatePaths.root.appending(path: "opencode") }

    /// The free models whose providers keep nothing for training, by OpenCode's
    /// privacy notes (opencode.ai/docs/zen, read on 2026-12-11). The
    /// others train on what they read, and a selection can be anything, so a new
    /// free model waits here until its notes are read. subq-savant is in beta.
    static let untrained: Set<String> = ["deepseek-v4.1-flash-free", "hy4-flash-free", "mimo-v2.6-flash-free", "muse-ember-1.1-free"]

    static func status() async -> CLIStatus.State { executable == nil ? .notInstalled : .signedIn }

    /// nil when the listing failed (offline, a timeout), so the last good list stays.
    static func models() async -> [CloudModelDiscovery.DiscoveredModel]? {
        guard let executable, (try? writeConfig()) != nil else { return nil }
        let (status, output) = await CLIProcess.run(executable, ["models", "opencode", "--verbose", "--pure"], environment: environment, timeout: 30)
        return status == 0 ? parse(output) : nil
    }

    /// `opencode models --verbose` prints each model's id on a line of its own, then its JSON.
    static func parse(_ output: String) -> [CloudModelDiscovery.DiscoveredModel] {
        output.components(separatedBy: .newlines)
            .reduce(into: [String]()) { chunks, line in
                if line.range(of: #"^opencode/\S+$"#, options: .regularExpression) != nil { chunks.append("") }
                else if !chunks.isEmpty { chunks[chunks.count - 1] += line + "\n" }
            }
            .compactMap { chunk in
                guard let json = (try? JSONSerialization.jsonObject(with: Data(chunk.utf8))) as? [String: Any],
                      let id = json["id"] as? String, untrained.contains(id),
                      json["providerID"] as? String == "opencode",
                      (json["status"] as? String ?? "active") == "active",
                      let cost = json["cost"] as? [String: Any],
                      (cost["input"] as? Double) == 0, (cost["output"] as? Double) == 0
                else { return nil }
                return .init(id: id, displayName: json["name"] as? String)
            }
    }

    private static var environment: [String: String] {
        var env = CLITools.environment
        env["OPENCODE_CONFIG"] = home.appending(path: "opencode.json").path
        env["OPENCODE_DB"] = home.appending(path: "opencode.db").path
        for flag in ["OPENCODE_PURE", "OPENCODE_DISABLE_CLAUDE_CODE", "OPENCODE_DISABLE_EXTERNAL_SKILLS",
                     "OPENCODE_DISABLE_PROJECT_CONFIG", "OPENCODE_DISABLE_AUTOUPDATE", "OPENCODE_DISABLE_TERMINAL_TITLE"] {
            env[flag] = "1"
        }
        return env
    }

    static let connection = ACPConnection(name: "OpenCode", directory: home) {
        guard let executable else { throw CLIError("OpenCode is not installed. Install it on the Providers page.") }
        try writeConfig()
        // Its errors on stderr are how a refused prompt is heard (`ACPConnection.logged`).
        return CLIProcess(executable, ["acp", "--print-logs", "--log-level", "ERROR"], environment: environment, directory: home)
    }

    /// Zen refuses its free models to a request without OpenCode's own tools
    /// (measured 2026-12-10), so they stay listed, each asking
    /// first, and `ACPConnection` refuses every ask.
    private static func writeConfig() throws {
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        var permission = ["*": "deny"]
        for tool in ["bash", "read", "write", "edit", "apply_patch", "glob", "grep", "list", "webfetch", "websearch"] {
            permission[tool] = "ask"
        }
        let config: [String: Any] = [
            "$schema": "https://opencode.ai/config.json",
            "autoupdate": false,
            "share": "disabled",
            "default_agent": "gizmate",
            "permission": permission,
            "agent": ["gizmate": ["mode": "primary", "description": "Gizmate's tools", "prompt": ACPConnection.agentPrompt]],
        ]
        try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys])
            .write(to: home.appending(path: "opencode.json"), options: .atomic)
    }
}

/// One `llm` call on an OpenCode free model. `model` is OpenCode's own id, `opencode/<name>`.
struct OpenCodeClient: LLMBackend {
    let model: String

    func complete(systemPrompt: String, userPrompt: String, images: [ImageInput], thinkingLevel: ThinkingLevel,
                  onPartial: @escaping (String) -> Void) async throws -> String {
        try await OpenCodeCLI.connection.complete(model: model, system: systemPrompt, user: userPrompt, images: images, onPartial: onPartial)
    }
}
