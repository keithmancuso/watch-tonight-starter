import Foundation
import Observation

/// Talks to Alex's Samsung Frame over the home Wi-Fi, the way Samsung's own phone remote does: a WebSocket to the
/// TV's remote-control channel (`wss://<tv>:8002/api/v2/channels/samsung.remote.control`). The first connection
/// makes the TV ask "Allow Watch Tonight?"; the TV then hands back a token, kept here so it never asks again.
///
/// The TV's certificate is self-signed, so it is trusted only for private (home network) addresses.
@MainActor @Observable
public final class SamsungTVRemote {
    public enum State: Equatable, Sendable {
        case idle
        case connecting
        /// The TV is showing its Allow prompt.
        case awaitingApproval
        case connected
        case failed(String)
    }

    public static let defaultHost = "192.168.1.50"
    /// What the TV's Allow prompt and its device list call this phone.
    static let clientName = "Watch Tonight"

    public private(set) var state: State = .idle
    /// The TV's own name ("Samsung Frame 65"), from its info endpoint.
    public private(set) var tvName: String?
    public var host: String {
        didSet {
            guard host != oldValue else { return }
            defaults.set(host, forKey: Key.host)
            token = nil
            disconnect()
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    /// True once the TV has allowed this phone (it gave us a token). Gates "Play on TV" in show menus.
    public private(set) var isPaired: Bool
    @ObservationIgnored private var token: String? {
        get { defaults.string(forKey: Key.token) }
        set {
            defaults.set(newValue, forKey: Key.token)
            setPaired(newValue != nil)
        }
    }
    @ObservationIgnored private var session: URLSession?
    @ObservationIgnored private var socket: URLSessionWebSocketTask?
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var connectWaiters: [CheckedContinuation<Bool, Never>] = []
    @ObservationIgnored private var launchWaiter: CheckedContinuation<Bool?, Never>?
    @ObservationIgnored private var generation = 0

    private enum Key {
        static let host = "tvRemote.host"
        static let token = "tvRemote.token"
        static let paired = "tvRemote.paired"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        host = defaults.string(forKey: Key.host).flatMap { $0.isEmpty ? nil : $0 } ?? Self.defaultHost
        isPaired = defaults.bool(forKey: Key.paired)
    }

    public var isConnected: Bool { state == .connected }

    // MARK: Connection

    /// Connects if needed. Resolves true once the TV accepts this phone (which can take a while the first time,
    /// while the Allow prompt is up).
    @discardableResult
    public func connect() async -> Bool {
        switch state {
        case .connected: return true
        case .connecting, .awaitingApproval: return await withCheckedContinuation { connectWaiters.append($0) }
        case .idle, .failed: break
        }
        guard LocalNetworkAddress.isPrivate(host), let url = socketURL() else {
            state = .failed("\(host) isn't an address on your home network.")
            return false
        }
        generation += 1
        let gen = generation
        state = token == nil ? .awaitingApproval : .connecting
        let session = URLSession(configuration: Self.configuration, delegate: LocalTrustDelegate(), delegateQueue: nil)
        let socket = session.webSocketTask(with: url)
        self.session = session
        self.socket = socket
        socket.resume()
        listen(socket, generation: gen)
        Task { [weak self] in await self?.loadTVName() }

        // The Allow prompt stays up for about 30 seconds on Samsung TVs.
        let timeout: Duration = token == nil ? .seconds(35) : .seconds(8)
        Task { [weak self] in
            try? await Task.sleep(for: timeout)
            guard let self, self.generation == gen, self.state != .connected else { return }
            self.fail("The TV didn't answer. Check that it's on and that this phone is on the home Wi-Fi.", generation: gen)
        }
        return await withCheckedContinuation { connectWaiters.append($0) }
    }

    public func disconnect() {
        generation += 1
        listener?.cancel()
        listener = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        session?.invalidateAndCancel()
        session = nil
        if case .failed = state {} else { state = .idle }
        resumeWaiters(false)
        launchWaiter?.resume(returning: nil)
        launchWaiter = nil
    }

    /// Forgets the TV's token, so the next connection asks for permission again.
    public func forgetPairing() {
        token = nil
        disconnect()
        state = .idle
    }

    // MARK: Buttons

    /// One press of a remote button. Connects first if needed; retries once on a dropped connection.
    @discardableResult
    public func press(_ key: SamsungTVKey) async -> Bool {
        await send(key: key, command: "Click")
    }

    /// Press-and-hold: `Press` now, `release(_:)` when the finger lifts (long-press OK, held arrows, seek).
    @discardableResult
    public func hold(_ key: SamsungTVKey) async -> Bool { await send(key: key, command: "Press") }

    @discardableResult
    public func release(_ key: SamsungTVKey) async -> Bool { await send(key: key, command: "Release") }

    private func send(key: SamsungTVKey, command: String) async -> Bool {
        let message: [String: Any] = [
            "method": "ms.remote.control",
            "params": ["Cmd": command, "DataOfCmd": key.rawValue, "Option": "false", "TypeOfRemote": "SendRemoteKey"],
        ]
        return await sendWithRetry(message)
    }

    // MARK: Apps

    /// Opens a show on the TV in its streaming app: the show itself where the app takes a deep link, otherwise the
    /// app's home screen. Resolves the app name that opened, or nil.
    public func open(_ show: Show) async -> String? {
        await open(SamsungTVApps.launches(for: show))
    }

    public func open(_ launches: [SamsungTVApps.Launch]) async -> String? {
        for launch in launches {
            if await self.launch(launch) { return launch.appName }
        }
        return nil
    }

    /// Starts an app. A bare launch goes over the TV's REST API (`POST :8001/api/v2/applications/<id>`, checked on
    /// the Frame 2026-12-29: opens store apps with no prompt). A deep link goes over the WebSocket as
    /// `ed.apps.launch`, which the TV answers with an `ed.apps.launch` event (200 = started).
    func launch(_ launch: SamsungTVApps.Launch) async -> Bool {
        if launch.metaTag == nil { return await restLaunch(launch.appID) }
        var data: [String: Any] = ["appId": launch.appID, "action_type": launch.metaTag == nil ? "NATIVE_LAUNCH" : "DEEP_LINK"]
        if let tag = launch.metaTag { data["metaTag"] = tag }
        let message: [String: Any] = [
            "method": "ms.channel.emit",
            "params": ["event": "ed.apps.launch", "to": "host", "data": data],
        ]
        guard await sendWithRetry(message) else { return false }
        launchWaiter?.resume(returning: nil)
        let answer: Bool? = await withCheckedContinuation { continuation in
            launchWaiter = continuation
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(3))
                guard let self, let waiter = self.launchWaiter else { return }
                self.launchWaiter = nil
                waiter.resume(returning: nil)
            }
        }
        // No answer within 3 s usually still means it opened; an explicit error means try the next form.
        return answer ?? true
    }

    /// The REST API can go quiet for a few seconds after a Home press, so a failure is retried once.
    private func restLaunch(_ appID: String) async -> Bool {
        guard LocalNetworkAddress.isPrivate(host),
              let url = URL(string: "http://\(host):8001/api/v2/applications/\(appID)") else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let session = URLSession(configuration: Self.configuration)
        defer { session.finishTasksAndInvalidate() }
        for attempt in 0..<2 {
            if let (_, response) = try? await session.data(for: request),
               let code = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(code) {
                return true
            }
            if attempt == 0 { try? await Task.sleep(for: .seconds(3)) }
        }
        return false
    }

    // MARK: Internals

    private func sendWithRetry(_ message: [String: Any]) async -> Bool {
        for attempt in 0..<2 {
            guard await connect(), let socket else { return false }
            guard let data = try? JSONSerialization.data(withJSONObject: message),
                  let text = String(data: data, encoding: .utf8) else { return false }
            do {
                try await socket.send(.string(text))
                return true
            } catch {
                if attempt == 0 { disconnect(); state = .idle }
            }
        }
        return false
    }

    private func socketURL() -> URL? {
        var components = URLComponents()
        components.scheme = "wss"
        components.host = host
        components.port = 8002
        components.path = "/api/v2/channels/samsung.remote.control"
        var items = [URLQueryItem(name: "name", value: Data(Self.clientName.utf8).base64EncodedString())]
        if let token { items.append(URLQueryItem(name: "token", value: token)) }
        components.queryItems = items
        return components.url
    }

    private func listen(_ socket: URLSessionWebSocketTask, generation gen: Int) {
        listener = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await socket.receive()
                    guard let self, self.generation == gen else { return }
                    switch message {
                    case .string(let text): self.handle(Data(text.utf8), generation: gen)
                    case .data(let data): self.handle(data, generation: gen)
                    @unknown default: break
                    }
                } catch {
                    guard let self, self.generation == gen else { return }
                    let wasConnected = self.state == .connected
                    self.fail(wasConnected ? "Lost the connection to the TV." : Self.describe(error), generation: gen)
                    return
                }
            }
        }
    }

    private func handle(_ data: Data, generation gen: Int) {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let event = object["event"] as? String else { return }
        switch event {
        case "ms.channel.connect":
            if let data = object["data"] as? [String: Any], let newToken = data["token"] as? String, !newToken.isEmpty {
                token = newToken
            }
            state = .connected
            setPaired(true)
            resumeWaiters(true)
        case "ms.channel.unauthorized":
            token = nil
            fail("The TV didn't allow this phone. Try again and choose Allow on the TV.", generation: gen)
        case "ms.channel.timeOut":
            fail("The TV's Allow prompt timed out. Try again.", generation: gen)
        case "ms.error":
            launchWaiter?.resume(returning: false)
            launchWaiter = nil
        case "ed.apps.launch":
            let code = (object["data"] as? Int) ?? Int((object["data"] as? String) ?? "")
            launchWaiter?.resume(returning: code.map { $0 == 200 } ?? true)
            launchWaiter = nil
        default:
            break
        }
    }

    private func fail(_ message: String, generation gen: Int) {
        guard generation == gen else { return }
        disconnect()
        state = .failed(message)
    }

    private func setPaired(_ value: Bool) {
        isPaired = value
        defaults.set(value, forKey: Key.paired)
    }

    private func resumeWaiters(_ value: Bool) {
        let waiters = connectWaiters
        connectWaiters = []
        waiters.forEach { $0.resume(returning: value) }
    }

    private func loadTVName() async {
        guard let url = URL(string: "http://\(host):8001/api/v2/") else { return }
        let session = URLSession(configuration: Self.configuration)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, _) = try? await session.data(from: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let device = object["device"] as? [String: Any] else { return }
        tvName = (device["name"] as? String).map { $0.replacingOccurrences(of: "[TV] ", with: "") }
    }

    private static var configuration: URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.waitsForConnectivity = false
        return config
    }

    private static func describe(_ error: Error) -> String {
        let code = (error as? URLError)?.code
        switch code {
        case .cannotConnectToHost, .timedOut, .networkConnectionLost, .cannotFindHost:
            return "Couldn't reach the TV. Check that it's on and that this phone is on the home Wi-Fi."
        case .notConnectedToInternet:
            return "This phone isn't on Wi-Fi."
        default:
            return "Couldn't connect to the TV (\(error.localizedDescription))."
        }
    }
}

/// Accepts the TV's self-signed certificate, and only for private network addresses.
final class LocalTrustDelegate: NSObject, URLSessionDelegate, Sendable {
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge)
        async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              LocalNetworkAddress.isPrivate(space.host),
              let trust = space.serverTrust else { return (.performDefaultHandling, nil) }
        return (.useCredential, URLCredential(trust: trust))
    }
}
