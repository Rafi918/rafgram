// RafGram — trusted proxy pool with automatic failover.
// Import only: tg://proxy and https://t.me/proxy links the user pastes.
// No bundled public proxies. Secrets are stored on-device only, never
// logged, never synced, and shown masked. Health checks are injected by
// the upstream adapter (real MTProto req_pq handshake via
// ProxyServersStatuses), this file is pure logic + storage.

import Foundation
import Security

public enum RafGramProxyKind: String, Codable { case mtproto, socks5 }

public struct RafGramProxyEntry: Codable, Identifiable, Equatable {
    public var id: String { "\(kind.rawValue):\(server):\(port)" }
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
    public var addedAt: Date = Date()

    public init(kind: RafGramProxyKind = .mtproto, server: String, port: Int, secretHex: String,
                username: String? = nil, password: String? = nil, label: String = "",
                ewmaMs: Double? = nil, consecutiveFailures: Int = 0, lastOkAt: Date? = nil,
                addedAt: Date = Date()) {
        self.kind = kind; self.server = server; self.port = port; self.secretHex = secretHex
        self.username = username; self.password = password; self.label = label
        self.ewmaMs = ewmaMs; self.consecutiveFailures = consecutiveFailures
        self.lastOkAt = lastOkAt; self.addedAt = addedAt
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
        lastOkAt = try c.decodeIfPresent(Date.self, forKey: .lastOkAt)
        addedAt = try c.decodeIfPresent(Date.self, forKey: .addedAt) ?? Date()
    }
    private enum CodingKeys: String, CodingKey {
        case kind, server, port, secretHex, username, password, label, ewmaMs, consecutiveFailures, lastOkAt, addedAt
    }

    public var maskedLabel: String {
        "\(label.isEmpty ? server : label) · \(port)"
    }
    public var isCircuitOpen: Bool { consecutiveFailures >= 3 }
    public var score: Double {
        RafGramConnectionHealth.score(handshakeMs: ewmaMs, consecutiveFailures: consecutiveFailures)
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
        let isSocks = host == "socks" || comps.path.lowercased().contains("socks")
        // First value wins: a duplicated query key in a pasted link must
        // not crash the import (Dictionary(uniqueKeysWithValues:) traps).
        var items: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            if let value = item.value, items[item.name.lowercased()] == nil {
                items[item.name.lowercased()] = value
            }
        }
        guard let server = items["server"], !server.isEmpty,
              let portText = items["port"], let port = Int(portText), (1...65535).contains(port) else { return nil }
        if isSocks {
            return RafGramProxyEntry(kind: .socks5, server: server, port: port, secretHex: "",
                                     username: items["user"], password: items["pass"],
                                     label: items["label"] ?? "")
        }
        guard let secret = items["secret"], secret.count >= 16 else { return nil }
        return RafGramProxyEntry(server: server, port: port, secretHex: secret,
                                 label: items["label"] ?? "")
    }

    public static func parseMany(_ text: String) -> [RafGramProxyEntry] {
        text.split(whereSeparator: { $0.isWhitespace })
            .compactMap { parse(String($0)) }
    }
}

public final class RafGramProxyPool {
    public static let shared = RafGramProxyPool()
    private let key = "rafgram.proxyPool.v1"
    private let lock = NSRecursiveLock()

    /// Injected by upstream adapter: real MTProto handshake check.
    /// Completion receives latency ms, or nil when unreachable.
    public var healthCheck: ((RafGramProxyEntry, @escaping (Double?) -> Void) -> Void)?
    /// Injected by upstream adapter: activate entry (nil = direct).
    public var activate: ((RafGramProxyEntry?) -> Void)?
    /// Injected by upstream adapter: Direct-path handshake latency ms.
    public var probeDirect: ((@escaping (Double?) -> Void) -> Void)?
    /// Injected by upstream adapter: write the current entries into
    /// Telegram's native ProxySettings list.
    public var publishNative: (() -> Void)?
    /// Injected by upstream adapter: delete one entry from Telegram's
    /// native ProxySettings list, so a deletion here cannot resurrect
    /// from the native list on the next adopt.
    public var removeNative: ((RafGramProxyEntry) -> Void)?
    private var failbackWins = 0
    private var lastDirectProbe = Date.distantPast
    private var raceInProgress = false
    private var lastRaceAt = Date.distantPast
    private var lastDirectOkAt: Date?

    // Locked storage: health checks complete on background queues while
    // Settings reads on the main thread. Recursive lock because save()
    // is called with the lock already held.
    private var _entries: [RafGramProxyEntry] = []
    private var _activeId: String?
    private var _statusAr: String = "مباشر بدون بروكسي"
    public var entries: [RafGramProxyEntry] {
        get { lock.lock(); defer { lock.unlock() }; return _entries }
        set { lock.lock(); _entries = newValue; lock.unlock() }
    }
    public var activeId: String? {
        get { lock.lock(); defer { lock.unlock() }; return _activeId }
        set { lock.lock(); _activeId = newValue; lock.unlock() }
    }
    public var statusAr: String {
        get { lock.lock(); defer { lock.unlock() }; return _statusAr }
        set { lock.lock(); _statusAr = newValue; lock.unlock() }
    }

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
        var migratedPlaintext = false
        for i in decoded.indices {
            if let stored = secrets[decoded[i].id] {
                decoded[i].secretHex = stored.secretHex
                decoded[i].username = stored.username
                decoded[i].password = stored.password
            } else if !decoded[i].secretHex.isEmpty {
                migratedPlaintext = true // pre-Keychain build: move + scrub below
            }
        }
        var seenIds = Set<String>()
        entries = decoded.filter { seenIds.insert($0.id).inserted }
        if migratedPlaintext { save() }
    }

    private func save(includeSecrets: Bool = true) {
        if includeSecrets { saveSecrets() }
        // UserDefaults holds metadata only — never secrets or passwords.
        let scrubbed = entries.map { entry -> RafGramProxyEntry in
            var copy = entry; copy.secretHex = ""; copy.username = nil; copy.password = nil; return copy
        }
        if let data = try? JSONEncoder().encode(scrubbed) {
            RafGramDefaults.shared.set(data, forKey: key)
        }
    }

    /// Native ProxySettings is the source of truth. Health stats already
    /// measured for the same host:port are kept; servers removed from the
    /// native list leave this cache too.
    public func adoptNativeServers(_ servers: [RafGramProxyEntry], activeId: String?) {
        lock.lock()
        var merged: [RafGramProxyEntry] = []
        for server in servers {
            if let existing = entries.first(where: { $0.id == server.id }) {
                var kept = server
                kept.ewmaMs = existing.ewmaMs
                kept.consecutiveFailures = existing.consecutiveFailures
                kept.lastOkAt = existing.lastOkAt
                kept.addedAt = existing.addedAt
                merged.append(kept)
            } else {
                merged.append(server)
            }
        }
        entries = merged
        self.activeId = activeId
        // The native list is authoritative from now on: the legacy pool
        // cache must never be copied back in (that resurrected proxies
        // the user deleted from Telegram's own list).
        RafGramDefaults.shared.set(true, forKey: Self.nativeMigratedKey)
        save()
        lock.unlock()
    }

    private static let nativeMigratedKey = "rafgram.proxyNativeMigrated.v1"

    /// Entries to copy into the native list on first run only. After
    /// the first adopt this is empty forever.
    public var legacyEntriesForNativeMigration: [RafGramProxyEntry] {
        RafGramDefaults.shared.bool(forKey: Self.nativeMigratedKey) ? [] : entries
    }

    @discardableResult
    public func importLinks(_ text: String) -> Int {
        let parsed = RafGramProxyImport.parseMany(text)
        lock.lock()
        for entry in parsed where !entries.contains(where: { $0.id == entry.id }) {
            entries.append(entry)
        }
        save(); lock.unlock()
        publishNative?()
        return parsed.count
    }

    public func remove(id: String) {
        lock.lock()
        let removed = entries.first { $0.id == id }
        entries.removeAll { $0.id == id }
        if activeId == id { activeId = nil }
        save(); lock.unlock()
        if let removed { removeNative?(removed) }
    }

    public var ranked: [RafGramProxyEntry] {
        entries.sorted { $0.score < $1.score }
    }

    /// Check every entry with the injected MTProto handshake, then rank.
    public func checkAll(completion: @escaping () -> Void) {
        let snapshot = entries
        guard let healthCheck = healthCheck, !snapshot.isEmpty else { completion(); return }
        let group = DispatchGroup()
        for entry in snapshot {
            group.enter()
            healthCheck(entry) { [weak self] ms in
                self?.record(id: entry.id, latencyMs: ms)
                group.leave()
            }
        }
        group.notify(queue: .main, execute: completion)
    }

    public func record(id: String, latencyMs: Double?) {
        lock.lock()
        if let i = entries.firstIndex(where: { $0.id == id }) {
            if let ms = latencyMs {
                let old = entries[i].ewmaMs ?? ms
                entries[i].ewmaMs = old * 0.7 + ms * 0.3
                entries[i].consecutiveFailures = 0
                entries[i].lastOkAt = Date()
            } else {
                entries[i].consecutiveFailures += 1
                // A just-failed path must not win a race on its old
                // latency; score() ranks it behind every success.
                entries[i].ewmaMs = nil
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

    /// Pick the best healthy entry; fall back to direct when none works.
    public func failover(reasonAr: String) {
        lock.lock()
        let candidates = ranked.filter { !$0.isCircuitOpen && $0.id != activeId }
        let best = candidates.first
        if let best {
            activeId = best.id
            statusAr = "بدّلنا إلى \(best.maskedLabel) — \(reasonAr)"
        } else {
            activeId = nil
            statusAr = "رجعنا للمباشر — \(reasonAr)"
        }
        failbackWins = 0
        lock.unlock()
        activate?(best)
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    /// Direct-first failback: while a proxy is active, probe Direct at
    /// most every 5 minutes. Two consecutive Direct wins of >20% RTT
    /// return the client to Direct.
    public func considerDirectFailback() {
        guard RafGramStore.shared.isOn(.proxyWatchdog), activeId != nil else { return }
        lock.lock()
        let due = Date().timeIntervalSince(lastDirectProbe) >= 300
        if due { lastDirectProbe = Date() }
        let proxyMs = entries.first { $0.id == activeId }?.ewmaMs
        lock.unlock()
        guard due, let probeDirect else { return }
        probeDirect { [weak self] directMs in
            guard let self else { return }
            self.lock.lock()
            defer { self.lock.unlock() }
            guard let directMs, let proxyMs, proxyMs > 0 else {
                self.failbackWins = 0
                return
            }
            if directMs < proxyMs * 0.8 {
                self.failbackWins += 1
            } else {
                self.failbackWins = 0
            }
            if self.failbackWins >= 2 {
                self.activeId = nil
                self.statusAr = "رجعنا للمباشر — الاتصال المباشر أسرع"
                self.failbackWins = 0
                let activate = self.activate
                DispatchQueue.main.async {
                    activate?(nil)
                    RafGramNotify.post(.rafGramFlagsChanged)
                }
            }
        }
    }

    /// Race Direct against every saved proxy, only when the current
    /// path is actually unstable: a healthy direct path or a recently
    /// successful proxy is left alone, one race runs at a time, and
    /// unforced races are at most one per five minutes.
    public func raceIfNeeded(force: Bool = false, completion: (() -> Void)? = nil) {
        let finish: () -> Void = {
            if let completion { DispatchQueue.main.async(execute: completion) }
        }
        guard RafGramStore.shared.isOn(.proxyWatchdog) else { finish(); return }
        lock.lock()
        let snapshot = entries
        let current = snapshot.first { $0.id == activeId }
        let directHealthy = activeId == nil && lastDirectOkAt.map { Date().timeIntervalSince($0) < 600 } == true
        let proxyHealthy = current.map { !$0.isCircuitOpen && $0.lastOkAt.map { Date().timeIntervalSince($0) < 600 } == true } ?? false
        let coolingDown = Date().timeIntervalSince(lastRaceAt) < 300
        guard !snapshot.isEmpty, !raceInProgress,
              force || (!directHealthy && !proxyHealthy && !coolingDown) else {
            lock.unlock(); finish(); return
        }
        raceInProgress = true
        lastRaceAt = Date()
        lock.unlock()
        checkAll { [weak self] in
            guard let self else { finish(); return }
            let best = self.ranked.first { !$0.isCircuitOpen && $0.ewmaMs != nil }
            guard let probeDirect = self.probeDirect else {
                self.lock.lock(); self.raceInProgress = false; self.lock.unlock()
                if let best { self.activeId = best.id; self.activate?(best) }
                finish(); return
            }
            probeDirect { directMs in
                self.lock.lock()
                self.raceInProgress = false
                if directMs != nil { self.lastDirectOkAt = Date() }
                let bestMs = best?.ewmaMs
                var winner: RafGramProxyEntry?
                var switchPath = false
                if let directMs, bestMs == nil || directMs <= (bestMs ?? directMs) {
                    switchPath = self.activeId != nil
                    self.activeId = nil
                    self.statusAr = "مباشر بعد سباق الاتصال"
                } else if let best {
                    switchPath = self.activeId != best.id
                    self.activeId = best.id
                    self.statusAr = "متصل عبر \(best.maskedLabel) بعد سباق الاتصال"
                    winner = best
                }
                self.lock.unlock()
                if switchPath { self.activate?(winner) }
                finish()
            }
        }
    }

    public func activateBest() {
        checkAll { [weak self] in
            guard let self = self else { return }
            if let best = self.ranked.first(where: { !$0.isCircuitOpen && $0.ewmaMs != nil }) {
                self.activeId = best.id
                self.statusAr = "متصل عبر \(best.maskedLabel)"
                self.activate?(best)
            } else {
                self.activeId = nil
                self.statusAr = "مباشر بدون بروكسي"
                self.activate?(nil)
            }
        }
    }
}
