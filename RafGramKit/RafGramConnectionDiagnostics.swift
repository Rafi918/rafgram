// RafGram — connection diagnostics model (foundation skeleton).
// The Settings screen renders this in plain Arabic; no speed promises,
// only measured handshake results per path and per DC.

import Foundation

public enum RafGramPathKind: String, Codable {
    case direct
    case mtprotoProxy
    case socks5Proxy
    case homeRelay
}

public struct RafGramPathHealth: Codable, Equatable {
    public var kind: RafGramPathKind
    public var label: String
    public var lastHandshakeMs: Int?
    public var lastSuccessAt: Date?
    public var consecutiveFailures: Int = 0
    public var perDcSuccess: [Int: Bool] = [:]

    public init(kind: RafGramPathKind, label: String) {
        self.kind = kind
        self.label = label
    }

    /// Circuit-breaker: stop racing a path that keeps failing.
    public var isCircuitOpen: Bool { consecutiveFailures >= 3 }
}

public struct RafGramConnectionSnapshot: Codable, Equatable {
    public var activePathLabel: String?
    public var activeDc: Int?
    public var lastFailoverReason: String?
    public var lastFailoverAt: Date?
    public var paths: [RafGramPathHealth] = []

    public init() {}
}
