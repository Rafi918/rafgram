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

/// DNS-over-HTTPS lookup used only by the diagnostics screen.
/// It does not replace Telegram's own resolver.
public enum RafGramDoH {
    public static let endpoint = "https://cloudflare-dns.com/dns-query"

    public static func resolveA(_ host: String, completion: @escaping (String?) -> Void) {
        var components = URLComponents(string: endpoint)
        components?.queryItems = [
            URLQueryItem(name: "name", value: host),
            URLQueryItem(name: "type", value: "A"),
        ]
        guard let url = components?.url else {
            completion(nil)
            return
        }
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.setValue("application/dns-json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let answers = json["Answer"] as? [[String: Any]] else {
                completion(nil)
                return
            }
            let address = answers.compactMap { $0["data"] as? String }.first { $0.contains(".") }
            completion(address)
        }.resume()
    }
}
