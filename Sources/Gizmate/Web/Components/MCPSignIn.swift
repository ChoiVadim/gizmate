import AppKit
import CryptoKit
import SwiftUI

/// What renews a connection's login: its token lives an hour or so.
struct MCPLogin: Codable, Equatable {
    var client: String
    var tokenURL: String
    var refresh: String?
    var expires: Date?

    var isExpiring: Bool { refresh != nil && (expires.map { $0.timeIntervalSinceNow < 60 } ?? false) }
}

/// Signing in to an MCP server in the browser, as the protocol has it: the server names its OAuth
/// endpoints, Gizmate registers itself, and the person signs in and allows it. No key to find or paste.
@MainActor
enum MCPSignIn {
    struct Endpoints: Decodable {
        let authorization_endpoint: String
        let token_endpoint: String
        let registration_endpoint: String
        let scopes_supported: [String]?
    }

    /// Signs in to the server at `url`; `open` gets the page to show the person.
    static func run(_ url: String, open: @escaping @MainActor (URL) -> Void) async throws -> MCPConnection {
        guard var wellKnown = URLComponents(string: url) else { throw WebGizmo.Problem("\(url) is not a URL") }
        wellKnown.path = "/.well-known/oauth-authorization-server"
        let endpoints = try JSONDecoder().decode(Endpoints.self, from: try await data(URLRequest(url: wellKnown.url!, timeoutInterval: 20)))
        for endpoint in [endpoints.authorization_endpoint, endpoints.token_endpoint, endpoints.registration_endpoint]
        where URL(string: endpoint)?.scheme != "https" { throw WebGizmo.Problem("\(endpoint) is not a safe sign-in address") }

        let verifier = random(), state = random()
        let client = Box("")
        let back = try await LoopbackRedirect.catchOne(timeout: 600) { redirect in
            // ponytail: a new registration each sign-in, since the redirect's port is new each time.
            var register = URLRequest(url: URL(string: endpoints.registration_endpoint)!, timeoutInterval: 20)
            register.httpMethod = "POST"
            register.setValue("application/json", forHTTPHeaderField: "Content-Type")
            register.httpBody = try JSONSerialization.data(withJSONObject: [
                "client_name": "Gizmate", "redirect_uris": [redirect], "response_types": ["code"],
                "grant_types": ["authorization_code", "refresh_token"], "token_endpoint_auth_method": "none",
            ] as [String: Any])
            guard let id = try await object(register)["client_id"] as? String else { throw WebGizmo.Problem("The service did not let Gizmate sign in") }
            await MainActor.run { client.value = id }
            let page = try authorizeURL(endpoints, client: id, redirect: redirect, resource: url, state: state, verifier: verifier)
            await open(page)
        }
        let answer = Dictionary((URLComponents(string: back.url)?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 })
        if let error = answer["error"] {
            throw WebGizmo.Problem(error == "access_denied" ? "Gizmate was not allowed in. Try again and choose Allow." : answer["error_description"] ?? error)
        }
        guard answer["state"] == state, let code = answer["code"], !code.isEmpty else {
            throw WebGizmo.Problem("The browser came back without a sign-in. Try again.")
        }
        let token = try await object(form(endpoints.token_endpoint, [
            "grant_type": "authorization_code", "code": code, "redirect_uri": back.redirect,
            "client_id": client.value, "code_verifier": verifier, "resource": url,
        ]))
        return try connection(token, url: url, login: MCPLogin(client: client.value, tokenURL: endpoints.token_endpoint))
    }

    nonisolated static func authorizeURL(_ endpoints: Endpoints, client: String, redirect: String, resource: String,
                                         state: String, verifier: String) throws -> URL {
        guard var page = URLComponents(string: endpoints.authorization_endpoint) else { throw WebGizmo.Problem("no sign-in page") }
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        page.percentEncodedQuery = encoded([
            "response_type": "code", "client_id": client, "redirect_uri": redirect, "state": state, "resource": resource,
            "code_challenge": challenge, "code_challenge_method": "S256", "scope": (endpoints.scopes_supported ?? []).joined(separator: " "),
        ])
        guard let url = page.url else { throw WebGizmo.Problem("no sign-in page") }
        return url
    }

    private static var renewing: [String: Task<MCPConnection, Error>] = [:]

    /// A new token for a stored login. Calls at the same moment share one renewal: a service that
    /// rotates its refresh token takes the second use of an old one for a theft.
    static func renew(_ name: String) async throws -> MCPConnection {
        if let running = renewing[name] { return try await running.value }
        let task = Task { () throws -> MCPConnection in
            guard let old = MCPConnection.all()[name], let login = old.login, let refresh = login.refresh else { throw signedOut(name) }
            var request = form(login.tokenURL, ["grant_type": "refresh_token", "refresh_token": refresh, "client_id": login.client, "resource": old.url])
            request.timeoutInterval = 30
            let token: [String: Any]
            do { token = try await object(request) } catch let refused as Refused {
                // Only a real "no" ends the login; a service that is down is tried again next time.
                if (400..<500).contains(refused.status), refused.status != 429 { throw signedOut(name) }
                throw refused
            }
            let new = try connection(token, url: old.url, login: login)
            var all = MCPConnection.all()
            guard all[name]?.login == login else { return all[name] ?? new }
            all[name] = new
            try MCPConnection.save(all)
            return new
        }
        renewing[name] = task
        defer { renewing[name] = nil }
        return try await task.value
    }

    /// The login is over: the connection stays without it, so the next press asks the person to sign in.
    private static func signedOut(_ name: String) -> Error {
        var all = MCPConnection.all()
        if all[name]?.login != nil {
            all[name]?.auth = nil
            all[name]?.login = nil
            try? MCPConnection.save(all)
            SettingsFile.shared.scheduleWrite()
        }
        return WebGizmo.Problem("\(MCPPreset.named(name)?.title ?? name) signed you out. Sign in again in Settings › Providers.")
    }

    nonisolated static func connection(_ token: [String: Any], url: String, login: MCPLogin, now: Date = Date()) throws -> MCPConnection {
        guard let access = token["access_token"] as? String, !access.isEmpty else { throw WebGizmo.Problem("The service sent no login. Try again.") }
        var login = login
        login.refresh = token["refresh_token"] as? String ?? login.refresh
        login.expires = (token["expires_in"] as? NSNumber).map { now + $0.doubleValue }
        return MCPConnection(url: url, auth: "Bearer \(access)", login: login)
    }

    // MARK: Requests

    struct Refused: LocalizedError {
        let status: Int
        let text: String
        var errorDescription: String? { text }
    }

    private final class Box { var value: String; init(_ value: String) { self.value = value } }

    private nonisolated static func random() -> String {
        (SymmetricKey(size: .bits256)).withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() }
    }

    nonisolated static func encoded(_ fields: [String: String]) -> String {
        let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return fields.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: plain) ?? "")" }.joined(separator: "&")
    }

    private nonisolated static func form(_ url: String, _ fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: URL(string: url)!, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Data(encoded(fields).utf8)
        return request
    }

    private nonisolated static func data(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let said = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            throw Refused(status: status, text: said?["error_description"] as? String ?? "\(request.url?.host ?? "The service") answered with an error (\(status)). Try again in a moment.")
        }
        return data
    }

    private nonisolated static func object(_ request: URLRequest) async throws -> [String: Any] {
        let body = try await data(request)   // apart from the try? below, which would hide a refusal
        guard let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
            throw WebGizmo.Problem("\(request.url?.host ?? "The service") answered in a way Gizmate does not read")
        }
        return json
    }
}

// MARK: - The window

/// The step-by-step sign-in to treg or Composio, floating over the browser: what to press on the page
/// now, ticked off as it happens. It finishes by itself.
@MainActor
final class MCPConnectWindow {
    enum Outcome { case connected, cancelled, key }

    private let preset: MCPPreset
    private let model: MCPConnectModel
    private var panel: NSPanel?
    private var finish: ((Outcome) -> Void)?
    private var signIn: Task<Void, Never>?

    init(preset: MCPPreset) {
        self.preset = preset
        model = MCPConnectModel(preset: preset)
    }

    func run() async -> Outcome {
        model.start = { [weak self] in self?.start() }
        model.reopen = { [weak self] in self?.model.page.map { _ = NSWorkspace.shared.open($0) } }
        model.end = { [weak self] outcome in self?.finish?(outcome) }
        let outcome = await withCheckedContinuation { (continuation: CheckedContinuation<Outcome, Never>) in
            var resumed = false
            finish = { outcome in
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: outcome)
            }
            let hosting = NSHostingView(rootView: MCPConnectView(model: model))
            panel = SignInHUD.makePanel(hosting: hosting, title: "Connect \(preset.title)")
            model.resize = { [weak self, weak hosting] in
                guard let panel = self?.panel, let hosting else { return }
                let size = hosting.fittingSize, top = panel.frame.maxY
                panel.setContentSize(size)
                panel.setFrameTopLeftPoint(NSPoint(x: panel.frame.minX, y: top))
            }
        }
        signIn?.cancel()
        finish = nil
        panel?.orderOut(nil)
        panel = nil
        return outcome
    }

    private func start() {
        signIn?.cancel()
        model.show(.browser)
        // Out of the way: a sign-in form sits in the middle of its page.
        if let panel, let area = (panel.screen ?? NSScreen.main)?.visibleFrame {
            let spot = NSRect(x: area.maxX - panel.frame.width - 16, y: area.maxY - panel.frame.height - 16, width: panel.frame.width, height: panel.frame.height)
            panel.setFrame(spot, display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
        signIn = Task { [preset, model] in
            do {
                let connection = try await MCPSignIn.run(preset.url) { page in
                    model.page = page
                    NSWorkspace.shared.open(page)
                }
                try Task.checkCancellation()
                model.show(.checking)
                switch await MCPComponent.check(connection, as: preset.name, probe: preset.probe) {
                case .invalid(let reason): return model.show(.failed(reason))
                case .networkUnreachable(let detail): return model.show(.failed(detail))
                case .valid: break
                }
                try Task.checkCancellation()
                MCPConnection.set(preset.name, connection)
                let balance = preset.name == "treg" ? await MCPComponent.tregBalance() : nil
                model.show(.done(balance: balance))
                // An empty balance stays up with the way to fill it; anything else is read in a moment.
                if balance.map({ $0 > 0 }) ?? true {
                    try await Task.sleep(for: .seconds(1.6))
                    finish?(.connected)
                }
            } catch {
                guard !Task.isCancelled, !(error is CancellationError) else { return }
                model.show(.failed((error as? LocalizedError)?.errorDescription ?? "\(error)"))
            }
        }
    }
}

@MainActor
final class MCPConnectModel: ObservableObject {
    enum Phase: Equatable {
        case ready, browser, checking
        case done(balance: Double?)
        case failed(String)
    }

    let preset: MCPPreset
    @Published private(set) var phase = Phase.ready
    var page: URL?
    var start: () -> Void = {}
    var reopen: () -> Void = {}
    var end: (MCPConnectWindow.Outcome) -> Void = { _ in }
    var resize: () -> Void = {}

    init(preset: MCPPreset) { self.preset = preset }

    func show(_ phase: Phase) {
        self.phase = phase
        DispatchQueue.main.async { self.resize() }
    }

    /// Steps behind the person, and the one they are on.
    var stepsDone: Int {
        switch phase {
        case .ready, .failed: 0
        case .browser: 1
        case .checking, .done: preset.steps.count
        }
    }
}

struct MCPConnectView: View {
    @ObservedObject var model: MCPConnectModel

    private var preset: MCPPreset { model.preset }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Connect \(preset.title)").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                Text(preset.about).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.66))
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 11) {
                ForEach(Array(preset.steps.enumerated()), id: \.offset) { index, text in step(index, text) }
            }
            if let note { Text(note).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true) }
            buttons
        }
        .padding(18)
        .frame(width: 380, alignment: .leading)
        // It floats over a browser, mostly a white page, which shows through the panel's glass.
        .background(Color.black.opacity(0.5))
    }

    private func step(_ index: Int, _ text: String) -> some View {
        let done = index < model.stepsDone, now = index == model.stepsDone
        return HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle().fill(now ? FlowTheme.accent : Color.white.opacity(0.12))
                if done {
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                } else {
                    Text("\(index + 1)").font(.system(size: 11, weight: .semibold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            Text(text).font(.system(size: 12.5))
                .foregroundStyle(Color.white.opacity(now ? 0.95 : 0.6))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(index + 1)\(done ? ", done" : ""): \(text)")
    }

    private var note: String? {
        switch model.phase {
        case .ready, .browser: nil
        case .checking: "Checking the connection…"
        case .done(let balance?) where balance > 0: String(format: "Connected. Your treg balance is $%.2f.", balance)
        case .done(.some): "Connected. Your treg balance is empty, and most calls cost a cent or less. Add a few dollars to use it."
        case .done(nil): "Connected."
        case .failed(let why): why
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack(spacing: 8) {
            switch model.phase {
            case .ready:
                Button("Use a Key Instead") { model.end(.key) }.buttonStyle(.plain).foregroundStyle(FlowTheme.accentBright).font(.system(size: 12))
                Spacer()
                Button("Cancel") { model.end(.cancelled) }.keyboardShortcut(.cancelAction)
                Button("Sign In") { model.start() }.buttonStyle(AccentButton()).keyboardShortcut(.defaultAction)
            case .browser:
                ProgressView().controlSize(.small)
                Text("Waiting…").font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.6))
                Spacer()
                Button("Open Again") { model.reopen() }
                Button("Cancel") { model.end(.cancelled) }.keyboardShortcut(.cancelAction)
            case .checking:
                ProgressView().controlSize(.small)
                Spacer()
                Button("Cancel") { model.end(.cancelled) }.keyboardShortcut(.cancelAction)
            case .done(let balance?) where balance <= 0:
                Spacer()
                Button("Later") { model.end(.connected) }.keyboardShortcut(.cancelAction)
                Button("Add Funds…") { NSWorkspace.shared.open(preset.helpURL); model.end(.connected) }
                    .buttonStyle(AccentButton()).keyboardShortcut(.defaultAction)
            case .done:
                Spacer()
                Button("Done") { model.end(.connected) }.buttonStyle(AccentButton()).keyboardShortcut(.defaultAction)
            case .failed:
                Button("Use a Key Instead") { model.end(.key) }.buttonStyle(.plain).foregroundStyle(FlowTheme.accentBright).font(.system(size: 12))
                Spacer()
                Button("Cancel") { model.end(.cancelled) }.keyboardShortcut(.cancelAction)
                Button("Try Again") { model.start() }.buttonStyle(AccentButton()).keyboardShortcut(.defaultAction)
            }
        }
    }
}

/// The one button to press, in the accent even while the browser is the active app: AppKit's own greys out there.
private struct AccentButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
            .padding(.horizontal, 12).frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(FlowTheme.accent.opacity(configuration.isPressed ? 0.8 : 1)))
            .contentShape(Rectangle())
    }
}
