import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// Home-network IPv4 helpers for the TV remote.
public enum LocalNetworkAddress {
    /// True for 10/8, 172.16/12, 192.168/16 and link-local 169.254/16 dotted-quad addresses.
    public static func isPrivate(_ host: String) -> Bool {
        guard let octets = octets(host) else { return false }
        switch (octets[0], octets[1]) {
        case (10, _), (192, 168), (169, 254): return true
        case (172, 16...31): return true
        default: return false
        }
    }

    static func octets(_ host: String) -> [Int]? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        let values = parts.compactMap { Int($0) }
        guard values.count == 4, values.allSatisfy({ (0...255).contains($0) }) else { return nil }
        return values
    }

    /// This device's Wi-Fi (or Ethernet) IPv4 address on a private network, e.g. "192.168.1.23".
    public static func currentAddress() -> String? {
        #if canImport(Darwin)
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }
        var found: [String: String] = [:]
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            guard let addr = entry.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: entry.ifa_name)
            var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &buffer, socklen_t(buffer.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let ip = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if isPrivate(ip) && !ip.hasPrefix("169.254.") { found[name] = ip }
        }
        return found["en0"] ?? found["en1"] ?? found.values.sorted().first
        #else
        return nil
        #endif
    }
}

/// Finds a Samsung TV on the phone's /24 by asking every address for the TV's info page (`:8001/api/v2/`).
/// Plain HTTP probes need only the Local Network permission, not the multicast entitlement SSDP would.
public enum SamsungTVFinder {
    public struct Found: Hashable, Sendable {
        public var host: String
        public var name: String
    }

    public static func scan() async -> [Found] {
        guard let mine = LocalNetworkAddress.currentAddress(), let octets = LocalNetworkAddress.octets(mine) else { return [] }
        let prefix = octets.prefix(3).map(String.init).joined(separator: ".")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 1.5
        config.httpMaximumConnectionsPerHost = 1
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        return await withTaskGroup(of: Found?.self) { group in
            for last in 1...254 where last != octets[3] {
                let host = "\(prefix).\(last)"
                group.addTask { await probe(host, session: session) }
            }
            var results: [Found] = []
            for await found in group { if let found { results.append(found) } }
            return results.sorted { $0.host.localizedStandardCompare($1.host) == .orderedAscending }
        }
    }

    static func probe(_ host: String, session: URLSession) async -> Found? {
        guard let url = URL(string: "http://\(host):8001/api/v2/"),
              let (data, _) = try? await session.data(from: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let device = object["device"] as? [String: Any],
              (device["type"] as? String)?.lowercased().contains("tv") ?? true else { return nil }
        let name = (device["name"] as? String) ?? (object["name"] as? String) ?? "Samsung TV"
        return Found(host: host, name: name.replacingOccurrences(of: "[TV] ", with: ""))
    }
}
