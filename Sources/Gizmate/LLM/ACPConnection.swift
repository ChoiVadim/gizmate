import Foundation

/// One ACP agent kept for the app's life (`agy acp`, `opencode acp`): JSON-RPC 2.0
/// on stdio, requests by id, `session/update` notifications to whoever owns the
/// session, and every request from the agent (permissions, files) refused, since
/// a gizmo's call has no tools.
final class ACPConnection: @unchecked Sendable {
    /// What every call's agent is told: the tool's own instructions come at the
    /// top of each message, wrapped in <instructions>.
    static let agentPrompt = """
    You are the model behind a Mac app's tools. Each message starts with <instructions> written by the tool:
    they are your system prompt for that message. Follow them exactly and reply with only what they ask for.
    """

    let name: String
    /// The folder every session starts in.
    let directory: URL
    private let launch: () throws -> CLIProcess

    init(name: String, directory: URL, launch: @escaping () throws -> CLIProcess) {
        self.name = name
        self.directory = directory
        self.launch = launch
    }

    private let lock = NSLock()
    private var process: CLIProcess?
    /// The one start in flight, so calls that arrive together share a process.
    private var starting: Task<CLIProcess, Error>?
    private var nextID = 0
    private var pending: [Int: CheckedContinuation<[String: Any], Error>] = [:]
    private var listeners: [String: ([String: Any]) -> Void] = [:]
    /// Each session's prompt waiting for its answer, by request id.
    private var prompts: [String: Int] = [:]

    private func connection() async throws -> CLIProcess {
        let task = lock.withLock { () -> Task<CLIProcess, Error> in
            if let starting { return starting }
            let task = Task { try await self.start() }
            starting = task
            return task
        }
        let process = try await task.value
        guard process.isRunning else {
            // Through `closed`, so whatever waits on that process fails now, not at its timeout.
            closed(process, "\(name) stopped. Try again.")
            throw CLIError("\(name) stopped. Try again.")
        }
        return process
    }

    /// Launches the agent and initializes it. The process is recorded before it
    /// starts, so an exit at once is heard; a failed start clears only its own.
    private func start() async throws -> CLIProcess {
        let process: CLIProcess
        do {
            process = try launch()
        } catch {
            // Not installed yet, say: the next call starts afresh rather than reading this failure forever.
            lock.withLock { starting = nil }
            throw error
        }
        process.onLine = { [weak self] line in self?.receive(line) }
        process.onError = { [weak self] line in self?.logged(line) }
        process.onExit = { [weak self, weak process] status, errors in
            self?.closed(process, "\(self?.name ?? "The agent") stopped (exit \(status))\(errors.isEmpty ? "" : ": \(errors)")")
        }
        lock.withLock { self.process = process }
        do {
            try process.start()
            _ = try await call("initialize", [
                "protocolVersion": 1,
                "clientCapabilities": ["fs": ["readTextFile": false, "writeTextFile": false], "terminal": false],
                "clientInfo": ["name": "gizmate", "version": "1"],
            ], connecting: process)
            return process
        } catch {
            closed(process, error.localizedDescription)
            process.terminate()
            throw error
        }
    }

    func call(_ method: String, _ params: [String: Any], timeout: TimeInterval = 60, connecting: CLIProcess? = nil,
              session: String? = nil) async throws -> [String: Any] {
        let process: CLIProcess
        if let connecting { process = connecting } else { process = try await connection() }
        let id = lock.withLock {
            nextID += 1
            if let session { prompts[session] = nextID }
            return nextID
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak self] in
            self?.finish(id, .failure(CLIError("\(self?.name ?? "The agent") did not answer \(method) in \(Int(timeout)) seconds.")))
        }
        // Stopped (Ask's Stop): the waiting call ends now, and the agent stops its turn.
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.withLock { pending[id] = continuation }
                if Task.isCancelled { return finish(id, .failure(CancellationError())) }
                process.send(["jsonrpc": "2.0", "id": id, "method": method, "params": params])
            }
        } onCancel: { [weak self] in
            if let session { process.send(["jsonrpc": "2.0", "method": "session/cancel", "params": ["sessionId": session]]) }
            self?.finish(id, .failure(CancellationError()))
        }
    }

    func newSession() async throws -> String {
        let result = try await call("session/new", ["cwd": directory.path, "mcpServers": []], timeout: 30)
        guard let id = result["sessionId"] as? String else { throw CLIError("\(name) started no session.") }
        return id
    }

    /// One turn in a fresh session: the tool's instructions on top of its
    /// message, pictures as image blocks, the answer streamed as it comes.
    func complete(model: String, system: String, user: String, images: [ImageInput],
                  onPartial: @escaping (String) -> Void) async throws -> String {
        let session = try await newSession()
        defer {
            listen(session, nil)
            lock.withLock { _ = prompts.removeValue(forKey: session) }
        }
        _ = try await call("session/set_model", ["sessionId": session, "modelId": model], timeout: 30)
        let text = Locked("")
        listen(session) { update in
            guard update["sessionUpdate"] as? String == "agent_message_chunk",
                  let piece = (update["content"] as? [String: Any])?["text"] as? String else { return }
            onPartial(text.mutate { $0 += piece; return $0 })
        }
        let prompt: [[String: Any]] = images.map { ["type": "image", "data": $0.base64String, "mimeType": $0.mediaType] }
            + [["type": "text", "text": "<instructions>\n\(system)\n</instructions>\n\n\(user)"]]
        let result = try await call("session/prompt", ["sessionId": session, "prompt": prompt], timeout: 300, session: session)
        if result["stopReason"] as? String == "refusal" {
            throw CLIError("\(name) refused, or the plan's limit is reached.")
        }
        return text.value
    }

    func listen(_ session: String, _ handler: (([String: Any]) -> Void)?) {
        lock.withLock { listeners[session] = handler }
    }

    /// opencode does not fail a prompt its model refused: it logs
    /// `message="stream error" session.id=… error.error="…"`, retries and stays
    /// silent. The logged error fails the waiting prompt, so a refused free
    /// model (a used-up free quota, measured 2026-12-21) is a failure in seconds
    /// rather than a five-minute wait, and the session is told to stop.
    private func logged(_ line: String) {
        guard line.contains("message=\"stream error\""),
              let session = line.firstMatch(of: #/session\.id=(\S+)/#)?.1,
              let error = line.firstMatch(of: #/error\.error="((?:[^"\\]|\\.)*)"/#)?.1,
              let id = lock.withLock({ prompts.removeValue(forKey: String(session)) }) else { return }
        lock.withLock { process }?.send(["jsonrpc": "2.0", "method": "session/cancel", "params": ["sessionId": String(session)]])
        let message = error.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "AI_APICallError: ", with: "")
        finish(id, .failure(CLIError("\(name): \(message)")))
    }

    private func finish(_ id: Int, _ result: Result<[String: Any], Error>) {
        guard let continuation = lock.withLock({ pending.removeValue(forKey: id) }) else { return }
        continuation.resume(with: result)
    }

    private func receive(_ line: String) {
        guard let message = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any] else { return }
        if let method = message["method"] as? String {
            if let id = message["id"] {
                // A permission is answered in the protocol's own words; anything else is not offered.
                let reply: [String: Any] = method == "session/request_permission"
                    ? ["jsonrpc": "2.0", "id": id, "result": ["outcome": ["outcome": "cancelled"]]]
                    : ["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Gizmate gives this call no tools."]]
                lock.withLock { process }?.send(reply)
            } else if method == "session/update", let params = message["params"] as? [String: Any],
                      let session = params["sessionId"] as? String {
                lock.withLock { listeners[session] }?(params["update"] as? [String: Any] ?? [:])
            }
            return
        }
        guard let id = message["id"] as? Int else { return }
        if let error = message["error"] as? [String: Any] {
            finish(id, .failure(CLIError("\(name): \(error["message"] as? String ?? "error \(error["code"] ?? "")")")))
        } else {
            finish(id, .success(message["result"] as? [String: Any] ?? [:]))
        }
    }

    /// The process ended: what waited on it fails, and the next call starts another.
    /// An old process ending after a new one started changes nothing.
    private func closed(_ ended: CLIProcess?, _ reason: String) {
        let waiting = lock.withLock { () -> [CheckedContinuation<[String: Any], Error>] in
            guard ended == nil || ended === process else { return [] }
            let all = Array(pending.values)
            pending = [:]
            process = nil
            starting = nil
            return all
        }
        waiting.forEach { $0.resume(throwing: CLIError(reason)) }
    }
}
