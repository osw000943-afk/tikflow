import Foundation

/// Counter bridge between the Packet Tunnel provider and the host app.
///
/// Values come only from the real SOCKS worker stats; nothing here is
/// synthesized. The group identifier is taken from the saved provider
/// configuration, with the TikFlow App Group as the host-owned fallback.
public enum SharedTrafficStats {
    public static let suiteName = "group.com.tikflow.app"
    public static let bytesInKey = "tikflow.stats.bytesIn"
    public static let bytesOutKey = "tikflow.stats.bytesOut"
    public static let updatedAtKey = "tikflow.stats.updatedAt"

    public struct Snapshot: Equatable, Sendable {
        public let bytesIn: Int
        public let bytesOut: Int
        public let updatedAt: Double

        public init(bytesIn: Int, bytesOut: Int, updatedAt: Double) {
            self.bytesIn = bytesIn
            self.bytesOut = bytesOut
            self.updatedAt = updatedAt
        }
    }

    public static func write(bytesIn: Int, bytesOut: Int, to groupIdentifier: String?) {
        guard let defaults = UserDefaults(suiteName: groupIdentifier ?? suiteName) else { return }
        defaults.set(bytesIn, forKey: bytesInKey)
        defaults.set(bytesOut, forKey: bytesOutKey)
        defaults.set(Date().timeIntervalSince1970, forKey: updatedAtKey)
    }

    public static func read(from groupIdentifier: String?) -> Snapshot? {
        guard let defaults = UserDefaults(suiteName: groupIdentifier ?? suiteName) else { return nil }
        let updatedAt = defaults.double(forKey: updatedAtKey)
        guard updatedAt > 0 else { return nil }
        return Snapshot(
            bytesIn: defaults.integer(forKey: bytesInKey),
            bytesOut: defaults.integer(forKey: bytesOutKey),
            updatedAt: updatedAt
        )
    }
}
