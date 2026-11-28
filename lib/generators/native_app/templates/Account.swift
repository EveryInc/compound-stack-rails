import Combine
import Foundation
import Security

/// Who is signed in. The app signs in as a browser does: the form of the web app,
/// with its CSRF token, answered with the session's cookie. The cookie is kept in
/// the Keychain and sent with every sync request, to this server and no other.
@MainActor
final class Account: ObservableObject {
    enum State { case signedOut, signedIn, leaving, left }

    @Published private(set) var state: State
    /// Who signed in last and has not signed out. Their notes are on this phone,
    /// so nobody else may sign in over them.
    @Published private(set) var email: String?

    let server: String
    let credentials: Credentials
    let database: URL
    /// Why the sign-in is asked for again.
    private(set) var problem: String?
    private let defaults = UserDefaults.standard

    init(server: String) {
        self.server = server
        credentials = Credentials(server: server)
        let folder = URL.applicationSupportDirectory.appending(path: "InstantRecord", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        database = folder.appending(path: "app.sqlite3")
        // The Keychain outlives an app that was deleted; what it knew does not.
        // And an address that was changed is another server, with other people.
        var known = defaults.string(forKey: "email")
        if known == nil || defaults.string(forKey: "signedInTo") != server {
            credentials.forget()
            known = nil
            defaults.removeObject(forKey: "email")
            Self.erase(database)
        }
        email = known
        state = credentials.signedIn ? .signedIn : .signedOut
    }

    /// nil when signed in, or why not.
    func signIn(email: String, password: String) async -> String? {
        let email = self.email ?? email
        let client = WebClient(server: server)
        do {
            guard let cookie = try await client.signIn(email: email, password: password) else {
                return "That did not work. Check your email and password, or try again in a few minutes."
            }
            // Signed out meanwhile: this session is nobody's.
            guard state == .signedOut else {
                try? await client.signOut(cookie: cookie)
                return nil
            }
            guard credentials.keep(cookie) else { return "This phone could not keep the sign-in." }
            defaults.set(email, forKey: "email")
            defaults.set(server, forKey: "signedInTo")
            self.email = email
            problem = nil
            state = .signedIn
            return nil
        } catch {
            return "The server could not be reached."
        }
    }

    /// The server no longer knows this session, or is for now not the server it was.
    /// What is on the phone stays, the cookie too: it is tried again when the app is
    /// opened. What waits is sent once the same person has signed in again.
    func sessionEnded(_ cookie: String) {
        // An answer that comes late says nothing about a newer session.
        guard state == .signedIn, credentials.cookie == cookie else { return }
        credentials.setAside()
        problem = "The server does not know your sign-in any more."
        state = .signedOut
    }

    /// Ends the session on the server, when it can be reached, and takes everything
    /// off the phone. The library has the database open and boots once in a
    /// process, so the next person signs in after the app was closed.
    func signOut() {
        guard state == .signedIn || state == .signedOut else { return }
        let cookie = credentials.stored
        credentials.forget()
        defaults.removeObject(forKey: "email")
        email = nil
        state = .leaving
        Self.erase(database)
        let client = WebClient(server: server)
        Task {
            if let cookie { try? await client.signOut(cookie: cookie) }
            state = .left
        }
    }

    private static func erase(_ database: URL) {
        for suffix in ["", "-wal", "-shm", "-journal"] {
            try? FileManager.default.removeItem(atPath: database.path + suffix)
        }
    }
}

/// The session's cookie. Read from the network's threads too.
final class Credentials: @unchecked Sendable {
    let server: URL?
    private let lock = NSLock()
    private var kept: String?

    init(server: String) {
        self.server = URL(string: server)
        kept = read()
    }

    /// What is in the Keychain, set aside or not.
    var stored: String? { read() }

    var cookie: String? { lock.withLock { kept } }
    var signedIn: Bool { cookie != nil }

    func keep(_ cookie: String) -> Bool {
        forget()
        var item = query
        item[kSecValueData as String] = Data(cookie.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { return false }
        lock.withLock { kept = cookie }
        return true
    }

    /// Not used until the app is opened again.
    func setAside() { lock.withLock { kept = nil } }

    func forget() {
        lock.withLock { kept = nil }
        SecItemDelete(query as CFDictionary)
    }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "app") + ".session"]
    }

    private func read() -> String? {
        var item = query
        item[kSecReturnData as String] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// The sync requests, with the session's cookie: to this server, and no further. A
/// redirect is not followed, because the cookie would go along.
final class SyncNetwork: @unchecked Sendable {
    private let credentials: Credentials
    private let session: URLSession

    init(credentials: Credentials) {
        self.credentials = credentials
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.httpShouldSetCookies = false
        session = URLSession(configuration: configuration, delegate: StayHere(), delegateQueue: nil)
    }

    /// The gem's exchange (Transport.swift): "METHOD URL\nbody" in, "status\nbody" out,
    /// or what it calls offline. Blocks the network's thread it is called on.
    func exchange(_ exchange: String, cookie: String) -> String {
        guard let request = request(exchange, cookie: cookie) else { return "0\n" }
        var answer = "0\n"
        let done = DispatchSemaphore(value: 0)
        session.dataTask(with: request) { data, response, _ in
            if let response = response as? HTTPURLResponse, let data {
                answer = "\(response.statusCode)\n" + String(decoding: data, as: UTF8.self)
            }
            done.signal()
        }.resume()
        done.wait()
        return answer
    }

    private func request(_ exchange: String, cookie: String) -> URLRequest? {
        let parts = exchange.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        let line = parts[0].split(separator: " ", maxSplits: 1)
        guard line.count == 2, let url = URL(string: String(line[1])), let server = credentials.server,
              url.scheme == server.scheme, url.host() == server.host(), url.port == server.port else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = String(line[0])
        request.httpShouldHandleCookies = false
        request.setValue("session_id=\(cookie)", forHTTPHeaderField: "Cookie")
        if request.httpMethod != "GET" {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data((parts.count > 1 ? String(parts[1]) : "").utf8)
        }
        return request
    }
}

/// The web app's own sign-in and sign-out.
struct WebClient {
    let server: String

    /// The session's cookie, or nil when the server said no.
    func signIn(email: String, password: String) async throws -> String? {
        let web = session()
        defer { web.finishTasksAndInvalidate() }
        let token = try await csrfToken(web)
        var request = try request("/session", method: "POST", token: token)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["email_address": email, "password": password])
        _ = try await web.data(for: request, delegate: StayHere())
        return cookies(web).first { $0.name == "session_id" }?.value
    }

    func signOut(cookie: String) async throws {
        let web = session()
        defer { web.finishTasksAndInvalidate() }
        guard let url = URL(string: server), let host = url.host(),
              let signedIn = HTTPCookie(properties: [.name: "session_id", .value: cookie, .domain: host, .path: "/"]) else { return }
        web.configuration.httpCookieStorage?.setCookie(signedIn)
        let request = try request("/session", method: "DELETE", token: try await csrfToken(web))
        _ = try await web.data(for: request, delegate: StayHere())
    }

    // Cookies of its own, gone with it.
    private func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        return URLSession(configuration: configuration)
    }

    private func cookies(_ web: URLSession) -> [HTTPCookie] {
        URL(string: server).flatMap { web.configuration.httpCookieStorage?.cookies(for: $0) } ?? []
    }

    // The web app hands its pages the token in a cookie (Inertia's XSRF-TOKEN).
    private func csrfToken(_ web: URLSession) async throws -> String {
        _ = try await web.data(for: try request("/session/new", method: "GET", token: nil), delegate: StayHere())
        guard let token = cookies(web).first(where: { $0.name == "XSRF-TOKEN" })?.value.removingPercentEncoding else { throw URLError(.badServerResponse) }
        return token
    }

    private func request(_ path: String, method: String, token: String?) throws -> URLRequest {
        guard let url = URL(string: server + path) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.httpMethod = method
        // The token comes with pages.
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        if let token { request.setValue(token, forHTTPHeaderField: "X-XSRF-TOKEN") }
        return request
    }
}

/// No redirect is followed: not one that would take the cookie along, and not the
/// one to a page that a sign-in answers with.
private final class StayHere: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
