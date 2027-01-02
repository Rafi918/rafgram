import Foundation

/// Mutable flag for the connection-status callback.
public final class RafGramNetworkWaitFlag {
    public var sawWaiting = false
    public init() {}
}

/// Handshake score. Lower is better. A failed path ranks behind every
/// successful one, and three failures open the circuit.
public enum RafGramConnectionHealth {
    public static func score(handshakeMs: Double?, consecutiveFailures: Int) -> Double {
        if consecutiveFailures >= 3 { return 1_000_000 }
        guard let handshakeMs else { return 100_000 + Double(consecutiveFailures) * 1_000 }
        return handshakeMs + Double(consecutiveFailures) * 250
    }

    public static func label(score: Double) -> String {
        if score >= 1_000_000 { return "متوقف بعد فشل متكرر" }
        if score >= 100_000 { return "لم ينجح بعد" }
        return String(format: "%.0f", score)
    }
}
