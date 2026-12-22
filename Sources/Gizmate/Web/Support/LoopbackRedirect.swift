import Foundation
import Network

/// The redirect half of an OAuth sign-in for a desktop app: a one-time address on
/// 127.0.0.1 the service sends the browser back to, holding `?code=`. Google, GitHub,
/// Microsoft and Spotify all take a loopback redirect_uri on any port for desktop apps.
enum LoopbackRedirect {
    /// Listens on a free loopback port, hands `open` that address (`http://127.0.0.1:<port>/`),
    /// and returns the first request's whole URL, browsers' favicon requests aside.
    static func catchOne(timeout: TimeInterval = 300, open: @escaping @Sendable (String) async throws -> Void) async throws -> (url: String, redirect: String) {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters)
        let queue = DispatchQueue(label: "gizmate.loopback-redirect")
        let answer = Answer()
        defer { listener.cancel() }
        return try await withTaskCancellationHandler { try await withCheckedThrowingContinuation { continuation in
            answer.wait(continuation)
            let finish: @Sendable (Result<(url: String, redirect: String), Error>) -> Void = { answer.finish($0) }
            let redirect = { "http://127.0.0.1:\(listener.port?.rawValue ?? 0)/" }
            listener.newConnectionHandler = { connection in
                connection.start(queue: queue)
                connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
                    // "GET /?code=…&state=… HTTP/1.1"
                    let line = data.flatMap { String(data: $0, encoding: .utf8) }?.split(separator: "\r\n").first ?? ""
                    let parts = line.split(separator: " ")
                    let path = parts.count > 1 ? String(parts[1]) : "/"
                    let page = path.hasPrefix("/favicon") ? "" : Self.page(path)
                    let reply = "HTTP/1.1 \(page.isEmpty ? "404 Not Found" : "200 OK")\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(page.utf8.count)\r\nConnection: close\r\n\r\n\(page)"
                    connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
                    if !page.isEmpty { finish(.success((url: redirect().dropLast() + path, redirect: redirect()))) }
                }
            }
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    queue.asyncAfter(deadline: .now() + timeout) {
                        finish(.failure(WebGizmo.Problem("sign-in: nobody came back within \(Int(timeout / 60)) minutes")))
                    }
                    Task { do { try await open(redirect()) } catch { finish(.failure(error)) } }
                case .failed(let error):
                    finish(.failure(error))
                default:
                    break
                }
            }
            listener.start(queue: queue)
        } } onCancel: { answer.finish(.failure(CancellationError())) }
    }

    /// What the browser shows when it comes back. A refusal must not read as a success.
    private static func page(_ path: String) -> String {
        let refused = URLComponents(string: path)?.queryItems?.contains { $0.name == "error" } == true
        let (title, text) = refused ? ("Not signed in", "Go back to Gizmate to try again.") : ("Signed in", "You can close this tab and go back to Gizmate.")
        return """
        <!doctype html><meta charset=utf-8><meta name=color-scheme content="light dark"><title>\(title)</title>
        <body style="font: 15px -apple-system; height: 90vh; display: grid; place-content: center; text-align: center">
        <h2 style="margin: 0 0 6px">\(title)</h2>\(text)</body>
        """
    }

    /// The first result wins: a redirect, a timeout, or the person's Cancel, which can come before anyone waits.
    private final class Answer: @unchecked Sendable {
        typealias Value = (url: String, redirect: String)
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Value, Error>?
        private var result: Result<Value, Error>?

        func wait(_ continuation: CheckedContinuation<Value, Error>) {
            let early = lock.withLock { () -> Result<Value, Error>? in
                if result == nil { self.continuation = continuation }
                return result
            }
            if let early { continuation.resume(with: early) }
        }

        func finish(_ value: Result<Value, Error>) {
            let waiting = lock.withLock { () -> CheckedContinuation<Value, Error>? in
                guard result == nil else { return nil }
                result = value
                defer { continuation = nil }
                return continuation
            }
            waiting?.resume(with: value)
        }
    }
}
