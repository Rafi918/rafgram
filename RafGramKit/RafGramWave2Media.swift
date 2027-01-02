// RafGram Wave 2 — view-once / restricted / deleted media retention policy.
//
// The upstream hooks live in patches/0009-viewonce-deleted-media.patch
// (TelegramCore: RafGramWave2Hooks). This file is the policy + vault side:
// size caps, dedupe, concurrency slots and the encrypted-vault write, so the
// Settings screen can bind the same UserDefaults keys later without touching
// the hooks. Every feature stays behind its existing RafGramFeature switch
// (saveViewOnce / saveRestricted / keepDeleted), all default OFF, and secret
// chats are excluded by the hooks before anything reaches this file.
//
// Honest limits:
// - Vault media is sealed as one AES-GCM blob in memory (RafGramStore), so
//   per-item caps are also a memory guard; there is no streaming seal yet.
// - Vault usage is tracked in a registry of captures made through here.
//   Entries archived by older paths (text-only deleted/edited) carry no
//   media bytes, but a wiped registry underestimates usage until new
//   captures land. The cap fails closed: over-cap captures are skipped,
//   nothing already archived is silently deleted to make room.
// - A capture that was skipped (over cap, fetch failure, feature off) is
//   not retried automatically; the in-chat copy kept by the hooks is the
//   fallback, and it can still be lost with the local database.

import Foundation

public enum RafGramWave2Kind: String, CaseIterable {
    case viewOnce
    case restricted
    case deleted

    public var feature: RafGramFeature {
        switch self {
        case .viewOnce: return .saveViewOnce
        case .restricted: return .saveRestricted
        case .deleted: return .keepDeleted
        }
    }

    /// ArchiveEntry.kind string stored in the vault.
    public var archiveKind: String { rawValue }

    public var titleAr: String {
        switch self {
        case .viewOnce: return "المرة الواحدة"
        case .restricted: return "المحتوى المقيد"
        case .deleted: return "المحذوف"
        }
    }
}

public struct RafGramWave2Policy: Equatable {
    /// Per-item caps. A known size above the cap is never fetched; an
    /// unknown size (photos) is fetched and re-checked against the cap
    /// before sealing, so an oversized download is dropped, not stored.
    public var maxViewOnceBytes: Int64
    public var maxRestrictedBytes: Int64
    public var maxDeletedBytes: Int64
    /// Total vault media budget across all kinds, per account.
    public var maxVaultBytes: Int64
    /// Simultaneous proactive fetches; extra arrivals are skipped, not
    /// queued, so a burst cannot turn into a background download storm.
    public var maxConcurrentCaptures: Int
    /// Proactively retain ordinary incoming media so a later deletion
    /// still has a vault copy. OFF by default (device report 2027-01-02:
    /// severe heaviness): with keepDeleted default-on this downloaded
    /// and AES-sealed a second copy of nearly every incoming photo/video,
    /// competing with the UI for network and CPU. Deleted text and
    /// already-downloaded media are still kept; pre-fetching is opt-in
    /// only until proven light on device. View-once/restricted retention is governed by
    /// their own switches and is not affected by this flag.
    public var proactiveDeletedMedia: Bool

    public init(maxViewOnceBytes: Int64 = 64 * 1024 * 1024,
                maxRestrictedBytes: Int64 = 64 * 1024 * 1024,
                maxDeletedBytes: Int64 = 32 * 1024 * 1024,
                maxVaultBytes: Int64 = 512 * 1024 * 1024,
                maxConcurrentCaptures: Int = 1,
                proactiveDeletedMedia: Bool = false) {
        self.maxViewOnceBytes = maxViewOnceBytes
        self.maxRestrictedBytes = maxRestrictedBytes
        self.maxDeletedBytes = maxDeletedBytes
        self.maxVaultBytes = maxVaultBytes
        self.maxConcurrentCaptures = maxConcurrentCaptures
        self.proactiveDeletedMedia = proactiveDeletedMedia
    }

    public func maxItemBytes(for kind: RafGramWave2Kind) -> Int64 {
        switch kind {
        case .viewOnce: return maxViewOnceBytes
        case .restricted: return maxRestrictedBytes
        case .deleted: return maxDeletedBytes
        }
    }

    // Settings binds these keys (megabytes, whole numbers) later; absent
    // keys mean the defaults above. Values are clamped so a stray write
    // cannot disable the memory guard entirely.
    public static let maxViewOnceMBKey = "rafgram.wave2.maxViewOnceMB"
    public static let maxRestrictedMBKey = "rafgram.wave2.maxRestrictedMB"
    public static let maxDeletedMBKey = "rafgram.wave2.maxDeletedMB"
    public static let maxVaultMBKey = "rafgram.wave2.maxVaultMB"
    public static let proactiveDeletedMediaKey = "rafgram.wave2.proactiveDeletedMedia"

    private static var cachedPolicy: RafGramWave2Policy?
    private static var cachedPolicyAt = Date.distantPast
    private static let policyLock = NSLock()

    public static var current: RafGramWave2Policy {
        policyLock.lock()
        if let cachedPolicy {
            policyLock.unlock(); return cachedPolicy
        }
        policyLock.unlock()
        let defaults = RafGramDefaults.shared
        func megabytes(_ key: String, fallback: Int64, range: ClosedRange<Int64>) -> Int64 {
            guard defaults.object(forKey: key) != nil else { return fallback }
            let mb = Int64(defaults.integer(forKey: key))
            return min(max(mb, range.lowerBound), range.upperBound) * 1024 * 1024
        }
        var policy = RafGramWave2Policy()
        policy.maxViewOnceBytes = megabytes(maxViewOnceMBKey, fallback: policy.maxViewOnceBytes, range: 1...256)
        policy.maxRestrictedBytes = megabytes(maxRestrictedMBKey, fallback: policy.maxRestrictedBytes, range: 1...256)
        policy.maxDeletedBytes = megabytes(maxDeletedMBKey, fallback: policy.maxDeletedBytes, range: 1...128)
        policy.maxVaultBytes = megabytes(maxVaultMBKey, fallback: policy.maxVaultBytes, range: 16...4096)
        if defaults.object(forKey: proactiveDeletedMediaKey) != nil {
            policy.proactiveDeletedMedia = defaults.bool(forKey: proactiveDeletedMediaKey)
        }
        policyLock.lock(); cachedPolicy = policy; cachedPolicyAt = Date(); policyLock.unlock()
        return policy
    }
}

public enum RafGramWave2Decision: Equatable {
    case retain
    case skip(reason: String)
}

public enum RafGramWave2Media {
    /// Badge shown next to the timestamp of a message kept in place after
    /// a remote deletion (see the timestamp-status hook in patch 0009).
    public static let deletedBadgeAr = "محذوفة"

    private static let lock = NSLock()
    private static var inFlight: Set<String> = []
    /// Registry cache: reading + converting the whole UserDefaults
    /// dictionary (up to 4000 entries) on every capture decision was
    /// O(n) work per incoming media message.
    private static var registryCache: [String: [String: Int64]] = [:]
    private static let registrySaveQueue = DispatchQueue(label: "me.devrafi.rafgram.registry", qos: .utility)

    private static func captureId(peerId: Int64, messageId: Int32, kind: RafGramWave2Kind) -> String {
        "\(peerId):\(messageId):\(kind.rawValue)"
    }

    private static func flightId(peerId: Int64, messageId: Int32, kind: RafGramWave2Kind, accountKey: String) -> String {
        "\(accountKey)|\(captureId(peerId: peerId, messageId: messageId, kind: kind))"
    }

    // MARK: - Registry (dedupe + vault byte accounting, per account)

    private static func registryKey(accountKey: String) -> String {
        "rafgram.wave2.captured.\(accountKey)"
    }

    /// Caller must hold `lock` (all call sites do).
    private static func registry(accountKey: String) -> [String: Int64] {
        if let cached = registryCache[accountKey] { return cached }
        let raw = RafGramDefaults.shared.dictionary(forKey: registryKey(accountKey: accountKey)) ?? [:]
        var result: [String: Int64] = [:]
        for (key, value) in raw {
            if let number = value as? NSNumber { result[key] = number.int64Value }
        }
        registryCache[accountKey] = result
        return result
    }

    private static func saveRegistry(_ registry: [String: Int64], accountKey: String) {
        // Bound the registry; dropping the oldest accounting entries only
        // weakens dedupe for very old messages, never deletes vault data.
        var registry = registry
        if registry.count > 4000 {
            for key in Array(registry.keys).prefix(registry.count - 4000) {
                registry.removeValue(forKey: key)
            }
        }
        registryCache[accountKey] = registry
        vaultBytesCache[accountKey] = nil
        let snapshot = registry.mapValues { NSNumber(value: $0) }
        let key = registryKey(accountKey: accountKey)
        registrySaveQueue.async { RafGramDefaults.shared.set(snapshot, forKey: key) }
    }

    private static var vaultBytesCache: [String: Int64] = [:]
    public static func vaultBytesUsed(accountKey: String = RafGramStore.shared.accountKey) -> Int64 {
        lock.lock(); defer { lock.unlock() }
        if let cached = vaultBytesCache[accountKey] { return cached }
        let total = registry(accountKey: accountKey).values.reduce(0, +)
        vaultBytesCache[accountKey] = total
        return total
    }

    public static func hasCaptured(peerId: Int64, messageId: Int32, kind: RafGramWave2Kind,
                                   accountKey: String = RafGramStore.shared.accountKey) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return registry(accountKey: accountKey)[captureId(peerId: peerId, messageId: messageId, kind: kind)] != nil
    }

    /// Forget every capture record for an account (vault wipe): without
    /// this, dedupe and the vault budget keep counting deleted files.
    public static func clearRegistry(accountKey: String) {
        lock.lock()
        registryCache[accountKey] = [:]
        vaultBytesCache[accountKey] = 0
        RafGramDefaults.shared.removeObject(forKey: registryKey(accountKey: accountKey))
        inFlight = inFlight.filter { !$0.hasPrefix("\(accountKey)|") }
        lock.unlock()
    }

    // MARK: - Policy decision (pure; hooks call this before any fetch)

    /// `atDeletion` is a capture triggered by the deletion itself (the
    /// message is going away now): the proactive-media switch only gates
    /// pre-fetching ordinary media on arrival, it must never block the
    /// at-deletion rescue copy.
    public static func decision(kind: RafGramWave2Kind, knownBytes: Int64?,
                                isSecretChat: Bool,
                                atDeletion: Bool = false,
                                accountKey: String = RafGramStore.shared.accountKey,
                                policy: RafGramWave2Policy = .current) -> RafGramWave2Decision {
        if isSecretChat { return .skip(reason: "secret-chat") }
        if !RafGramStore.shared.isOn(kind.feature, accountKey: accountKey) { return .skip(reason: "feature-off") }
        if kind == .deleted && !atDeletion && !policy.proactiveDeletedMedia {
            return .skip(reason: "proactive-deleted-off")
        }
        if let knownBytes {
            if knownBytes <= 0 { return .skip(reason: "empty") }
            if knownBytes > policy.maxItemBytes(for: kind) { return .skip(reason: "over-item-cap") }
            if vaultBytesUsed(accountKey: accountKey) + knownBytes > policy.maxVaultBytes {
                return .skip(reason: "over-vault-cap")
            }
        }
        return .retain
    }

    /// Claims a capture slot. Returns false when the same message/kind is
    /// already captured or in flight, or when the concurrency cap is full
    /// (skip, never queue). Every true must be paired with endCapture.
    public static func beginCapture(peerId: Int64, messageId: Int32, kind: RafGramWave2Kind,
                                    accountKey: String = RafGramStore.shared.accountKey,
                                    policy: RafGramWave2Policy = .current) -> Bool {
        let id = captureId(peerId: peerId, messageId: messageId, kind: kind)
        let flight = flightId(peerId: peerId, messageId: messageId, kind: kind, accountKey: accountKey)
        lock.lock(); defer { lock.unlock() }
        if registry(accountKey: accountKey)[id] != nil || inFlight.contains(flight) { return false }
        if inFlight.count >= max(1, policy.maxConcurrentCaptures) { return false }
        inFlight.insert(flight)
        return true
    }

    public static func endCapture(peerId: Int64, messageId: Int32, kind: RafGramWave2Kind,
                                  accountKey: String = RafGramStore.shared.accountKey) {
        lock.lock()
        inFlight.remove(flightId(peerId: peerId, messageId: messageId, kind: kind, accountKey: accountKey))
        lock.unlock()
    }

    // MARK: - Vault write

    /// Seals fetched media into the encrypted vault and records the entry.
    /// Re-checks the caps against the real byte count, so an unknown-size
    /// download that turns out oversized is dropped here. The caller owns
    /// the begin/endCapture pairing; this only writes on success.
    @discardableResult
    public static func capture(peerId: Int64, messageId: Int32, kind: RafGramWave2Kind,
                               text: String, data: Data, fileExtension: String,
                               accountKey: String = RafGramStore.shared.accountKey,
                               policy: RafGramWave2Policy = .current) -> Bool {
        let bytes = Int64(data.count)
        guard bytes > 0, bytes <= policy.maxItemBytes(for: kind) else { return false }
        lock.lock()
        let overVault = registry(accountKey: accountKey).values.reduce(0, +) + bytes > policy.maxVaultBytes
        lock.unlock()
        guard !overVault else { return false }

        let ext = sanitizedExtension(fileExtension)
        let name = "\(peerId)_\(messageId)_\(kind.rawValue).\(ext).media"
        guard let mediaFileName = RafGramStore.shared.archiveMedia(data, name: name, accountKey: accountKey) else {
            return false
        }
        RafGramStore.shared.archive(.init(peerId: peerId, messageId: messageId,
                                          kind: kind.archiveKind, text: text,
                                          mediaFileName: mediaFileName),
                                    accountKey: accountKey)
        lock.lock()
        var registry = self.registry(accountKey: accountKey)
        registry[captureId(peerId: peerId, messageId: messageId, kind: kind)] = bytes
        saveRegistry(registry, accountKey: accountKey)
        lock.unlock()
        return true
    }

    /// Whitelisted extension only; anything else becomes "bin" so a hostile
    /// file name can never shape the vault path.
    public static func sanitizedExtension(_ raw: String) -> String {
        let cleaned = raw.lowercased().filter { $0.isLetter || $0.isNumber }
        let allowed: Set<String> = ["jpg", "jpeg", "png", "gif", "webp", "heic",
                                    "mp4", "mov", "m4v", "webm", "mkv",
                                    "mp3", "m4a", "ogg", "opus", "wav", "flac",
                                    "pdf", "zip", "tgs"]
        return allowed.contains(cleaned) ? cleaned : "bin"
    }

    public static func fileExtension(mimeType: String?, fileName: String?) -> String {
        if let fileName, let dot = fileName.lastIndex(of: ".") {
            let ext = String(fileName[fileName.index(after: dot)...])
            if sanitizedExtension(ext) != "bin" { return sanitizedExtension(ext) }
        }
        switch mimeType?.lowercased() {
        case "image/jpeg": return "jpg"
        case "image/png": return "png"
        case "image/gif": return "gif"
        case "image/webp": return "webp"
        case "video/mp4": return "mp4"
        case "video/quicktime": return "mov"
        case "video/webm": return "webm"
        case "audio/mpeg": return "mp3"
        case "audio/mp4", "audio/x-m4a": return "m4a"
        case "audio/ogg": return "ogg"
        case "application/pdf": return "pdf"
        default: return "bin"
        }
    }
}
