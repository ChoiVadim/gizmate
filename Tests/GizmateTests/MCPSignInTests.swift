import CryptoKit
import XCTest
@testable import Gizmate

/// The browser sign-in to treg and Composio, short of the browser: the page it opens, the login it
/// keeps, and Cancel. `MCPSignInLiveTests` asks the two services themselves.
final class MCPSignInTests: XCTestCase {
    private let endpoints = MCPSignIn.Endpoints(authorization_endpoint: "https://a.dev/authorize", token_endpoint: "https://a.dev/token",
                                                registration_endpoint: "https://a.dev/register", scopes_supported: ["treg:call", "treg:read"])

    func testTheSignInPageCarriesPKCEAndTheRedirect() throws {
        // RFC 7636's own example pair.
        let url = try MCPSignIn.authorizeURL(endpoints, client: "c 1", redirect: "http://127.0.0.1:5/", resource: "https://a.dev/mcp",
                                             state: "s", verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        let query = Dictionary(uniqueKeysWithValues: URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value!) })
        XCTAssertEqual(query["code_challenge"], "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        XCTAssertEqual(query["redirect_uri"], "http://127.0.0.1:5/")
        XCTAssertEqual(query["scope"], "treg:call treg:read")
        XCTAssertEqual(query["client_id"], "c 1")
    }

    func testALoginIsABearerThatKnowsWhenItEnds() throws {
        let now = Date()
        let login = MCPLogin(client: "c", tokenURL: "https://a.dev/token", refresh: "old")
        let made = try MCPSignIn.connection(["access_token": "t", "expires_in": 30], url: "https://a.dev/mcp", login: login, now: now)
        XCTAssertEqual(made.header?.value, "Bearer t")
        XCTAssertEqual(made.login?.refresh, "old", "a service that does not rotate keeps the refresh token")
        XCTAssertEqual(made.login?.isExpiring, true)
        XCTAssertEqual(MCPPreset.key(in: made), "", "a browser login is never shown as a key")
        let kept = try JSONDecoder().decode(MCPConnection.self, from: JSONEncoder().encode(made))
        XCTAssertEqual(kept, made)
        // A connection saved before logins existed.
        XCTAssertNil(try JSONDecoder().decode(MCPConnection.self, from: Data(#"{"url":"https://a.dev","auth":"k"}"#.utf8)).login)
        XCTAssertThrowsError(try MCPSignIn.connection([:], url: "https://a.dev/mcp", login: login))
    }

    func testCancelEndsTheWaitForTheBrowser() async {
        let wait = Task { try await LoopbackRedirect.catchOne(timeout: 30) { _ in } }
        try? await Task.sleep(for: .milliseconds(200))
        wait.cancel()
        do { _ = try await wait.value; XCTFail("expected a cancellation") } catch { XCTAssertTrue(error is CancellationError, "\(error)") }
    }

    func testARefusalIsNotASuccessInTheBrowser() async throws {
        _ = try await LoopbackRedirect.catchOne(timeout: 10) { redirect in
            let (body, _) = try await URLSession.shared.data(from: URL(string: redirect + "?error=access_denied")!)
            XCTAssertTrue(String(decoding: body, as: UTF8.self).contains("Not signed in"))
        }
    }
}

/// The whole way against a service that answers as treg and Composio do: sign in, call a tool, a token that
/// runs out, one that is refused early, and a login that is taken back.
final class MCPSignInFlowTests: XCTestCase {
    @MainActor
    func testSignInThenRenewThenSignedOut() async throws {
        URLProtocol.registerClass(FakeService.self)
        let name = "fake-\(UUID().uuidString.prefix(8))"
        defer {
            URLProtocol.unregisterClass(FakeService.self)
            var all = MCPConnection.all(); all[name] = nil; try? MCPConnection.save(all)
        }
        FakeService.reset()
        let made = try await MCPSignIn.run("https://fake.test/mcp") { page in
            let query = Dictionary(uniqueKeysWithValues: URLComponents(url: page, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value!) })
            FakeService.challenge = query["code_challenge"]!
            Task { _ = try await URLSession.shared.data(from: URL(string: query["redirect_uri"]! + "?code=good&state=" + query["state"]!)!) }
        }
        XCTAssertEqual(made.auth, "Bearer t1")
        let outcome = await MCPComponent.check(made, as: name, probe: "balance")
        guard case .valid = outcome else { return XCTFail("\(outcome)") }

        // Expired: renewed before the call, once, however many calls come together.
        var old = made
        old.login?.expires = Date()
        var all = MCPConnection.all(); all[name] = old; try MCPConnection.save(all)
        async let a = MCPComponent.callTool(name, "balance", [:], asker: nil)
        async let b = MCPComponent.callTool(name, "balance", [:], asker: nil)
        _ = try await (a, b)
        XCTAssertEqual(FakeService.renewals, 1)
        XCTAssertEqual(MCPConnection.all()[name]?.auth, "Bearer t2")
        XCTAssertEqual(MCPConnection.all()[name]?.login?.refresh, "r2")

        // Refused before its date: renewed and the call goes again.
        FakeService.good = "t3"
        _ = try await MCPComponent.callTool(name, "balance", [:], asker: nil)
        XCTAssertEqual(FakeService.renewals, 2)

        // Taken back at the service: said in words, and the connection asks for a new sign-in.
        FakeService.good = "none"
        do { _ = try await MCPComponent.callTool(name, "balance", [:], asker: nil); XCTFail("expected a refusal") }
        catch { XCTAssertTrue(error.localizedDescription.contains("signed you out"), error.localizedDescription) }
        XCTAssertNil(MCPConnection.all()[name]?.auth)
        XCTAssertNotNil(MCPConnection.all()[name])
    }

    private final class FakeService: URLProtocol {
        nonisolated(unsafe) static var challenge = "", good = "", renewals = 0
        static func reset() { challenge = ""; good = "t1"; renewals = 0 }

        override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "fake.test" }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() {}
        override func startLoading() {
            let (status, body) = answer()
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: body))
            client?.urlProtocolDidFinishLoading(self)
        }

        private func answer() -> (Int, [String: Any]) {
            let sent = body()
            switch request.url!.path {
            case "/.well-known/oauth-authorization-server":
                return (200, ["authorization_endpoint": "https://fake.test/authorize", "token_endpoint": "https://fake.test/token",
                              "registration_endpoint": "https://fake.test/register", "scopes_supported": ["call"]])
            case "/register":
                return (201, ["client_id": "c1"])
            case "/token":
                let form = Dictionary(uniqueKeysWithValues: (URLComponents(string: "?" + sent)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
                if form["grant_type"] == "authorization_code" {
                    let made = Data(SHA256.hash(data: Data(form["code_verifier"]!.utf8))).base64EncodedString()
                        .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
                    guard form["code"] == "good", form["client_id"] == "c1", made == Self.challenge else { return (400, ["error": "invalid_grant"]) }
                    return (200, ["access_token": "t1", "refresh_token": "r1", "expires_in": 3600])
                }
                // Rotates: an old refresh token used again is refused.
                guard Self.good != "none", form["refresh_token"] == "r\(Self.renewals + 1)" else { return (400, ["error": "invalid_grant"]) }
                Self.renewals += 1
                Self.good = "t\(Self.renewals + 1)"
                return (200, ["access_token": Self.good, "refresh_token": "r\(Self.renewals + 1)", "expires_in": 3600])
            default:
                guard request.value(forHTTPHeaderField: "Authorization") == "Bearer \(Self.good)" else { return (401, ["error": "unauthorized"]) }
                let call = (try? JSONSerialization.jsonObject(with: Data(sent.utf8))) as? [String: Any]
                return (200, ["jsonrpc": "2.0", "id": call?["id"] ?? 0, "result": ["tools": [], "content": [["type": "text", "text": "{}"]]]])
            }
        }

        private func body() -> String {
            guard let stream = request.httpBodyStream else { return String(decoding: request.httpBody ?? Data(), as: UTF8.self) }
            stream.open(); defer { stream.close() }
            var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { data.append(contentsOf: buffer[..<count]) }
            return String(decoding: data, as: UTF8.self)
        }
    }
}

/// `LIVE=1`: treg and Composio name their endpoints, register Gizmate and give it a sign-in page.
final class MCPSignInLiveTests: XCTestCase {
    @MainActor
    func testBothServicesOpenASignInPage() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["GIZMATE_LIVE_CLI"] == "1")
        for preset in MCPPreset.all {
            let opened = expectation(description: preset.name)
            var page: URL?
            let run = Task { try await MCPSignIn.run(preset.url) { page = $0; opened.fulfill() } }
            await fulfillment(of: [opened], timeout: 30)
            run.cancel()
            let (_, response) = try await URLSession.shared.data(from: try XCTUnwrap(page))
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, preset.name)
        }
    }
}
