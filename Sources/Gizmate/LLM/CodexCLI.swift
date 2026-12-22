import Foundation

/// The login of the person's own `codex`, so a Mac where Codex already works needs no second sign-in.
/// Codex keeps it: it hands over an access token, kept in memory only, and renews it itself. Renewing it
/// here would end the terminal's session, since a refresh token works once.
enum CodexCLI {
    /// Set by Sign Out on Providers: the terminal's `codex` stays signed in, and Gizmate leaves its login alone.
    static let declinedKey = "codexCLILoginDeclined"
    private static let lock = NSLock()
    private nonisolated(unsafe) static var lent: CodexCredentials?
    private nonisolated(unsafe) static var checked = false

    static var executable: URL? { CLITools.path("codex") }
    static var declined: Bool {
        get { UserDefaults.standard.bool(forKey: declinedKey) }
        set { UserDefaults.standard.set(newValue, forKey: declinedKey) }
    }

    static var credentials: CodexCredentials? { declined ? nil : lock.withLock { lent } }
    /// Installed and not asked yet: neither signed in nor out.
    static var isChecking: Bool { !declined && !lock.withLock({ checked }) && executable != nil }

    /// Asks Codex for its login, a third of a second. nil when it is not installed or not signed in to ChatGPT.
    @discardableResult
    static func borrow() async -> CodexCredentials? {
        guard !declined else { return nil }
        var found = await login(renew: false)
        if let token = found, token.isExpiring(within: 120) { found = await login(renew: true) }
        keep(found)
        return found
    }

    /// The token was refused: a new one, made by Codex.
    static func renew() async -> CodexCredentials? {
        let found = await login(renew: true)
        keep(found)
        return found
    }

    private static func keep(_ found: CodexCredentials?) { lock.withLock { lent = found; checked = true } }

    private static func login(renew: Bool) async -> CodexCredentials? {
        guard let executable else { return nil }
        let process = CLIProcess(executable, ["app-server"])
        let token: String? = await withCheckedContinuation { continuation in
            let once = Once()
            process.onLine = { line in
                guard let json = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], let id = json["id"] as? Int else { return }
                if id == 1 {
                    process.send(["method": "initialized"])
                    process.send(["id": 2, "method": "getAuthStatus", "params": ["includeToken": true, "refreshToken": renew]])
                } else if id == 2 {
                    once.run { continuation.resume(returning: Self.token(in: json)) }
                }
            }
            process.onExit = { _, _ in once.run { continuation.resume(returning: nil) } }
            do { try process.start() } catch { return once.run { continuation.resume(returning: nil) } }
            process.send(["id": 1, "method": "initialize", "params": ["clientInfo": ["name": "gizmate", "title": "Gizmate", "version": "1"]]])
            DispatchQueue.global().asyncAfter(deadline: .now() + 15) { once.run { continuation.resume(returning: nil) } }
        }
        process.terminate()
        return token.flatMap(credentials(from:))
    }

    /// Only a ChatGPT plan: an API key in Codex bills per use, and nobody chose that for Gizmate.
    static func token(in answer: [String: Any]) -> String? {
        guard let result = answer["result"] as? [String: Any],
              (result["authMethod"] as? String)?.lowercased().hasPrefix("chatgpt") == true else { return nil }
        return result["authToken"] as? String
    }

    static func credentials(from token: String) -> CodexCredentials? {
        let claims = CodexJWT.decode(token)
        guard let expiry = claims.expiresAt else { return nil }
        return CodexCredentials(accessToken: token, refreshToken: "", expiresAt: expiry, accountId: claims.accountId, planType: claims.planType)
    }
}
