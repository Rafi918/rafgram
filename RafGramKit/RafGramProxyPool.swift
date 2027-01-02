// RafGram — trusted proxy pool: merge, rank, auto-switch, direct failback.
// Import only: tg://proxy, tg://socks and https://t.me/proxy|socks links
// the user pastes (many at once, even inside surrounding text). Clean-room
// logic; no bundled public proxies, no promoted channel, no fake Premium.
// Secrets live in the Keychain only, never logged, never synced, shown
// masked. Health checks are injected by the upstream adapter (real
// MTProto handshake via ProxyServersStatuses); this file is logic+storage.

import Foundation
import Security

public enum RafGramProxyKind: String, Codable { case mtproto, socks5 }

public struct RafGramProxyEntry: Codable, Identifiable, Equatable {
    /// Storage identity. The credential fingerprint keeps two proxies on
    /// the same host:port with different secrets as separate entries,
    /// while the same link pasted twice collapses to one. FNV-1a proves
    /// equality only and never reveals the secret.
    public var id: String {
        // storedFingerprint survives secret scrubbing in UserDefaults,
        // so the id (and its Keychain key) is stable across launches.
        let fp = storedFingerprint ?? Self.fingerprint(secretHex + "|" + (username ?? "") + "|" + (password ?? ""))
        return "\(kind.rawValue):\(server.lowercased()):\(port):\(fp)"
    }
    public var storedFingerprint: String?
    /// Pre-fingerprint id, only for migrating older Keychain secrets.
    var legacyId: String { "\(kind.rawValue):\(server):\(port)" }
    static func fingerprint(_ value: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in value.utf8 { hash ^= UInt64(byte); hash = hash &* 0x100000001b3 }
        return String(hash, radix: 16)
    }
    public var kind: RafGramProxyKind = .mtproto
    public var server: String
    public var port: Int
    public var secretHex: String   // MTProto secret; Keychain only, never log
    public var username: String?   // SOCKS5 only; Keychain only
    public var password: String?   // SOCKS5 only; Keychain only
    public var label: String
    public var ewmaMs: Double?
    public var consecutiveFailures: Int = 0
    public var lastOkAt: Date?
    public var lastFailureAt: Date?
    public var addedAt: Date = Date()

    public init(kind: RafGramProxyKind = .mtproto, server: String, port: Int, secretHex: String,
                username: String? = nil, password: String? = nil, label: String = "",
                ewmaMs: Double? = nil, consecutiveFailures: Int = 0, lastOkAt: Date? = nil,
                lastFailureAt: Date? = nil, addedAt: Date = Date()) {
        self.kind = kind; self.server = server; self.port = port; self.secretHex = secretHex
        self.username = username; self.password = password; self.label = label
        self.ewmaMs = ewmaMs; self.consecutiveFailures = consecutiveFailures
        self.lastOkAt = lastOkAt; self.lastFailureAt = lastFailureAt; self.addedAt = addedAt
    }

    // Tolerant decode: entries saved before SOCKS5/Keychain lack new keys.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(RafGramProxyKind.self, forKey: .kind) ?? .mtproto
        server = try c.decode(String.self, forKey: .server)
        port = try c.decode(Int.self, forKey: .port)
        secretHex = try c.decodeIfPresent(String.self, forKey: .secretHex) ?? ""
        username = try c.decodeIfPresent(String.self, forKey: .username)
        password = try c.decodeIfPresent(String.self, forKey: .password)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        ewmaMs = try c.decodeIfPresent(Double.self, forKey: .ewmaMs)
        consecutiveFailures = try c.decodeIfPresent(Int.self, forKey: .consecutiveFailures) ?? 0
        storedFingerprint = try c.decodeIfPresent(String.self, forKey: .storedFingerprint)
        lastOkAt = try c.decodeIfPresent(Date.self, forKey: .lastOkAt)
        lastFailureAt = try c.decodeIfPresent(Date.self, forKey: .lastFailureAt)
        addedAt = try c.decodeIfPresent(Date.self, forKey: .addedAt) ?? Date()
    }
    private enum CodingKeys: String, CodingKey {
        case kind, server, port, secretHex, username, password, label, ewmaMs, consecutiveFailures, lastOkAt, lastFailureAt, addedAt, storedFingerprint
    }

    public var maskedLabel: String {
        "\(label.isEmpty ? server : label) · \(port)"
    }
    /// Circuit breaker with cooldown: 3 straight failures park the entry
    /// for 10 minutes, then it is a half-open probe candidate again
    /// instead of being excluded forever.
    public var isCircuitOpen: Bool {
        guard consecutiveFailures >= 3, let lastFailureAt else { return consecutiveFailures >= 3 }
        return Date().timeIntervalSince(lastFailureAt) < 600
    }
    public var score: Double {
        // Lower is better: latency + failure penalty; never-proven
        // entries rank behind proven ones of similar latency.
        (ewmaMs ?? 1500) + Double(consecutiveFailures) * 800 + (lastOkAt == nil ? 400 : 0)
    }
}

public enum RafGramProxyImport {
    /// Parses tg://proxy?server=&port=&secret= and
    /// https://t.me/proxy?server=&port=&secret= (also socks links).
    /// Returns nil for anything else. The secret is never printed.
    public static func parse(_ raw: String) -> RafGramProxyEntry? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let comps = URLComponents(string: trimmed),
              let host = comps.host?.lowercased(),
              host == "proxy" || host == "socks" || host == "t.me" || host == "telegram.me" else { return nil }
        let path = comps.path.lowercased()
        if host == "t.me" || host == "telegram.me" {
            guard path == "/proxy" || path == "/socks" else { return nil }
        }
        let isSocks = host == "socks" || path.contains("socks")
        // First value wins: a duplicated query key in a pasted link must
        // not crash the import (Dictionary(uniqueKeysWithValues:) traps).
        var items: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            if let value = item.value, items[item.name.lowercased()] == nil {
                items[item.name.lowercased()] = value
            }
        }
        guard var server = items["server"]?.trimmingCharacters(in: .whitespaces).lowercased(),
              !server.isEmpty, !server.contains(" "), !server.contains("/"),
              let portText = items["port"], let port = Int(portText), (1...65535).contains(port) else { return nil }
        while server.hasSuffix(".") { server.removeLast() }
        guard !server.isEmpty else { return nil }
        if isSocks {
            return RafGramProxyEntry(kind: .socks5, server: server, port: port, secretHex: "",
                                     username: items["user"], password: items["pass"],
                                     label: items["label"] ?? "")
        }
        // MTProto secrets are hex (plain, dd padding, ee fake-TLS);
        // reject the rest here instead of storing a dead entry.
        let secret = (items["secret"] ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        guard secret.count >= 32, secret.count % 2 == 0,
              secret.allSatisfy({ $0.isHexDigit }) else { return nil }
        return RafGramProxyEntry(server: server, port: port, secretHex: secret,
                                 label: items["label"] ?? "")
    }

    /// Extracts every proxy/socks link from arbitrary pasted text — a
    /// message with several links, commas, newlines or Arabic around
    /// them merges in one paste. Trailing sentence punctuation is cut.
    public static func extractLinks(_ text: String) -> [String] {
        let pattern = "(?:tg://(?:proxy|socks)|https?://(?:t\\.me|telegram\\.me)/(?:proxy|socks))\\?[^\\s<>\"')\\]]+"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let r = Range(match.range, in: text) else { return nil }
            var link = String(text[r])
            while let last = link.last, ".,;\u{60C}\u{61B}".contains(last) { link.removeLast() }
            return link
        }
    }

    public static func parseMany(_ text: String) -> [RafGramProxyEntry] {
        extractLinks(text).compactMap { parse($0) }
    }
}

/// Honest merge outcome: added / updated / duplicate / invalid counts
/// only — never link contents or secrets.
public struct RafGramProxyMergeReport: Equatable {
    public var added = 0
    public var updated = 0
    public var duplicates = 0
    public var invalid = 0
    public var overLimit = 0
    public var accepted: Int { added + updated }
    public var statusAr: String {
        var parts = ["أُضيف \(added)"]
        if updated > 0 { parts.append("حُدّث \(updated)") }
        if duplicates > 0 { parts.append("مكرر \(duplicates)") }
        if invalid > 0 { parts.append("غير صالح \(invalid)") }
        if overLimit > 0 { parts.append("تجاوز الحد \(overLimit)") }
        return parts.joined(separator: " · ")
    }
}

public final class RafGramProxyPool {
    public static let shared = RafGramProxyPool()
    /// Hard cap so a pasted dump cannot grow the pool without bound.
    public static let maximumEntries = 50
    private let key = "rafgram.proxyPool.v1"
    private let lock = NSLock()

    /// Injected by upstream adapter: real MTProto handshake check.
    /// Completion receives latency ms, or nil when unreachable.
    public var healthCheck: ((RafGramProxyEntry, @escaping (Double?) -> Void) -> Void)?
    /// Injected by upstream adapter: activate entry (nil = direct).
    public var activate: ((RafGramProxyEntry?) -> Void)?
    /// Injected by upstream adapter: Direct-path handshake latency ms.
    public var probeDirect: ((@escaping (Double?) -> Void) -> Void)?
    private var failbackWins = 0
    private var lastDirectProbe = Date.distantPast

    public private(set) var entries: [RafGramProxyEntry] = []
    public private(set) var activeId: String?
    public private(set) var statusAr: String = "مباشر بدون بروكسي"

    private init() { load() }

    private struct ProxySecrets: Codable { var secretHex: String; var username: String?; var password: String? }
    private let secretsTag = "me.devrafi.rafgram.proxySecrets.v1"

    private func loadSecrets() -> [String: ProxySecrets] {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: secretsTag,
                                    kSecReturnData as String: true]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let decoded = try? JSONDecoder().decode([String: ProxySecrets].self, from: data) else { return [:] }
        return decoded
    }

    private func saveSecrets() {
        let map = Dictionary(entries.map {
            ($0.id, ProxySecrets(secretHex: $0.secretHex, username: $0.username, password: $0.password))
        }, uniquingKeysWith: { _, last in last })
        guard let data = try? JSONEncoder().encode(map) else { return }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: secretsTag]
        let attrs: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if SecItemUpdate(query as CFDictionary, attrs as CFDictionary) == errSecItemNotFound {
            var add = query; add.merge(attrs) { _, new in new }
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    private func load() {
        guard let data = RafGramDefaults.shared.data(forKey: key),
              var decoded = try? JSONDecoder().decode([RafGramProxyEntry].self, from: data) else { return }
        let secrets = loadSecrets()
        var needsResave = false
        for i in decoded.indices {
            // Fingerprint id first, then legacy host:port id, so older
            // Keychain secrets restore and re-key on the resave below.
            if let stored = secrets[decoded[i].id] ?? secrets[decoded[i].legacyId] {
                decoded[i].secretHex = stored.secretHex
                decoded[i].username = stored.username
                decoded[i].password = stored.password
                if secrets[decoded[i].id] == nil { needsResave = true }
            } else if !decoded[i].secretHex.isEmpty {
                needsResave = true // pre-Keychain build: move + scrub below
            }
        }
        var seenIds = Set<String>()
        entries = decoded.filter { seenIds.insert($0.id).inserted }
        if entries.count != decoded.count { needsResave = true }
        if needsResave { save() }
    }

    private func save(includeSecrets: Bool = true) {
        if includeSecrets { saveSecrets() }
        // UserDefaults holds metadata only — never secrets or passwords.
        let scrubbed = entries.map { entry -> RafGramProxyEntry in
            var copy = entry
            copy.storedFingerprint = RafGramProxyEntry.fingerprint(
                entry.secretHex + "|" + (entry.username ?? "") + "|" + (entry.password ?? ""))
            copy.secretHex = ""; copy.username = nil; copy.password = nil; return copy
        }
        if let data = try? JSONEncoder().encode(scrubbed) {
            RafGramDefaults.shared.set(data, forKey: key)
        }
    }

    /// Merges every link in `text`: new identities added, an existing
    /// identity with a fresh label updated in place (health history
    /// kept), exact repeats counted duplicates, bad links invalid.
    /// A merge never replaces or drops existing entries.
    @discardableResult
    public func mergeLinks(_ text: String) -> RafGramProxyMergeReport {
        var report = RafGramProxyMergeReport()
        lock.lock()
        for link in RafGramProxyImport.extractLinks(text) {
            guard let entry = RafGramProxyImport.parse(link) else { report.invalid += 1; continue }
            if let i = entries.firstIndex(where: { $0.id == entry.id }) {
                if !entry.label.isEmpty && entry.label != entries[i].label {
                    entries[i].label = entry.label; report.updated += 1
                } else { report.duplicates += 1 }
            } else if entries.count >= Self.maximumEntries {
                report.overLimit += 1
            } else {
                entries.append(entry); report.added += 1
            }
        }
        if report.accepted > 0 { save() }
        lock.unlock()
        return report
    }

    /// Back-compat wrapper: links accepted by the merge.
    @discardableResult
    public func importLinks(_ text: String) -> Int { mergeLinks(text).accepted }

    public func remove(id: String) {
        lock.lock()
        let wasActive = activeId == id
        entries.removeAll { $0.id == id }; save(); lock.unlock()
        // Deleting the active proxy must not leave a stale activeId:
        // move to the best proven entry or Direct.
        if wasActive { failover(reasonAr: "حذفت البروكسي الفعّال") }
    }

    /// Deterministic rank: parked entries last, then score, then most
    /// recently proven, then oldest first.
    public var ranked: [RafGramProxyEntry] {
        lock.lock(); defer { lock.unlock() }
        return entries.sorted {
            if $0.isCircuitOpen != $1.isCircuitOpen { return !$0.isCircuitOpen }
            if $0.score != $1.score { return $0.score < $1.score }
            if $0.lastOkAt != $1.lastOkAt { return ($0.lastOkAt ?? .distantPast) > ($1.lastOkAt ?? .distantPast) }
            return $0.addedAt < $1.addedAt
        }
    }

    /// Check every entry with the injected MTProto handshake (at most 4
    /// in flight); per-entry latency for this round is reported so
    /// activation only picks a proxy proven in the same round.
    public func checkAll(completion: @escaping ([String: Double]) -> Void) {
        guard let healthCheck = healthCheck, !entries.isEmpty else { completion([:]); return }
        let snapshot = entries
        let group = DispatchGroup()
        let gate = DispatchSemaphore(value: 4)
        let resultsLock = NSLock()
        var results: [String: Double] = [:]
        for entry in snapshot {
            group.enter()
            DispatchQueue.global(qos: .utility).async {
                gate.wait()
                healthCheck(entry) { [weak self] ms in
                    self?.record(id: entry.id, latencyMs: ms)
                    if let ms { resultsLock.lock(); results[entry.id] = ms; resultsLock.unlock() }
                    gate.signal(); group.leave()
                }
            }
        }
        group.notify(queue: .main) { completion(results) }
    }

    public func checkAll(completion: @escaping () -> Void) {
        checkAll { _ in completion() }
    }

    public func record(id: String, latencyMs: Double?) {
        lock.lock()
        if let i = entries.firstIndex(where: { $0.id == id }) {
            if let ms = latencyMs {
                let old = entries[i].ewmaMs ?? ms
                entries[i].ewmaMs = old * 0.7 + ms * 0.3
                entries[i].consecutiveFailures = 0
                entries[i].lastOkAt = Date()
                entries[i].lastFailureAt = nil
            } else {
                entries[i].consecutiveFailures += 1
                entries[i].lastFailureAt = Date()
            }
            // Stats only: never rewrite Keychain secrets per check
            // result, and coalesce metadata writes off the main thread.
            scheduleStatsSave()
        }
        lock.unlock()
    }

    private var statsSaveWork: DispatchWorkItem?
    private func scheduleStatsSave() {
        statsSaveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.lock.lock(); self.save(includeSecrets: false); self.lock.unlock()
        }
        statsSaveWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1, execute: work)
    }

    private func applyActive(_ entry: RafGramProxyEntry?, status: String) {
        lock.lock(); activeId = entry?.id; statusAr = status; failbackWins = 0; lock.unlock()
        activate?(entry)
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    /// Explicit Direct: the user (or a failed round) chooses no proxy.
    public func activateDirect(reasonAr: String = "اخترت المباشر") {
        applyActive(nil, status: "رجعنا للمباشر — \(reasonAr)")
    }

    /// Manual pick: activate only if this entry passes a fresh check;
    /// a failed pick changes nothing and says so.
    public func activateChecked(id: String, completion: @escaping (Bool) -> Void) {
        guard let entry = entries.first(where: { $0.id == id }) else { completion(false); return }
        guard let healthCheck else {
            statusAr = "فحص البروكسي غير موصول بعد — بقينا على الحالي"
            completion(false); return
        }
        healthCheck(entry) { [weak self] ms in
            guard let self else { completion(false); return }
            self.record(id: entry.id, latencyMs: ms)
            DispatchQueue.main.async {
                if ms != nil {
                    self.applyActive(entry, status: "متصل عبر \(entry.maskedLabel)")
                    completion(true)
                } else {
                    self.statusAr = "\(entry.maskedLabel) ما ردّ — بقينا على الحالي"
                    RafGramNotify.post(.rafGramFlagsChanged)
                    completion(false)
                }
            }
        }
    }

    /// Auto-switch: best proven entry wins; unproven entries get one
    /// check round first. Nothing proven means Direct failback — never
    /// a dead proxy, never stuck on "Updating…".
    public func failover(reasonAr: String) {
        let candidates = ranked.filter { !$0.isCircuitOpen && $0.id != activeId }
        if let best = candidates.first(where: { $0.lastOkAt != nil }) {
            applyActive(best, status: "بدّلنا إلى \(best.maskedLabel) — \(reasonAr)")
        } else if candidates.isEmpty {
            applyActive(nil, status: "رجعنا للمباشر — \(reasonAr)")
        } else {
            checkAll { [weak self] results in
                guard let self else { return }
                if let best = self.ranked.first(where: { results[$0.id] != nil && $0.id != self.activeId }) {
                    self.applyActive(best, status: "بدّلنا إلى \(best.maskedLabel) — \(reasonAr)")
                } else {
                    self.applyActive(nil, status: "رجعنا للمباشر — \(reasonAr)")
                }
            }
        }
    }

    /// Direct-first failback: while a proxy is active, probe Direct at
    /// most every 5 minutes. Two consecutive Direct wins of >20% RTT
    /// return the client to Direct. An active entry whose circuit has
    /// opened is failed over immediately instead.
    public func considerDirectFailback() {
        guard RafGramStore.shared.isOn(.proxyWatchdog), activeId != nil else { return }
        lock.lock()
        let active = entries.first { $0.id == activeId }
        let due = Date().timeIntervalSince(lastDirectProbe) >= 300
        if due { lastDirectProbe = Date() }
        let proxyMs = active?.ewmaMs
        lock.unlock()
        if active?.isCircuitOpen == true { failover(reasonAr: "البروكسي الحالي تعب"); return }
        guard due, let probeDirect else { return }
        probeDirect { [weak self] directMs in
            guard let self else { return }
            self.lock.lock()
            guard let directMs, let proxyMs, proxyMs > 0 else {
                self.failbackWins = 0; self.lock.unlock(); return
            }
            self.failbackWins = directMs < proxyMs * 0.8 ? self.failbackWins + 1 : 0
            let wins = self.failbackWins
            self.lock.unlock()
            if wins >= 2 {
                DispatchQueue.main.async {
                    self.applyActive(nil, status: "رجعنا للمباشر — الاتصال المباشر أسرع")
                }
            }
        }
    }

    /// Check the whole merged pool and activate the fastest entry that
    /// proved itself in this round; if none did, return to Direct.
    public func activateBest() {
        guard healthCheck != nil else {
            statusAr = "فحص البروكسي غير موصول بعد — مباشر بدون بروكسي"
            RafGramNotify.post(.rafGramFlagsChanged)
            return
        }
        checkAll { [weak self] results in
            guard let self else { return }
            if let best = self.ranked.first(where: { results[$0.id] != nil }) {
                self.applyActive(best, status: "متصل عبر \(best.maskedLabel)")
            } else {
                self.applyActive(nil, status: "ما ردّ أي بروكسي — رجعنا للمباشر")
            }
        }
    }
}
