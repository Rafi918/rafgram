// RafGram wave 3 — content & control engines.
// Pure local logic (Foundation + CryptoKit only): keyword filters,
// streamer masking, decoy PIN, chat categories, bookmarks, forward
// sanitising, export redaction, bulk-action rate limiting.
// Upstream hooks consume these decisions; nothing here sends anything.

import Foundation
import CryptoKit

public enum RafGramWave3 {
    // MARK: Arabic normalisation (shared by filters/search)
    private static let normalizeMap: [Character: Character] = [
        "أ": "ا", "إ": "ا", "آ": "ا", "ة": "ه", "ى": "ي", "ؤ": "و", "ئ": "ي",
    ]

    public static func normalizeAr(_ s: String) -> String {
        var t = s.lowercased()
        t = String(t.map { Self.normalizeMap[$0] ?? $0 })
        t = t.unicodeScalars.filter { !(0x064B...0x0652).contains($0.value) && $0.value != 0x0640 }
            .map(String.init).joined()
        return t.split(separator: " ").joined(separator: " ")
    }

    // MARK: Keyword filters
    public struct KeywordRule: Codable, Equatable {
        public var phrase: String
        public var hideMessage: Bool   // true: hide locally; false: silence only
        public init(phrase: String, hideMessage: Bool) { self.phrase = phrase; self.hideMessage = hideMessage }
    }
    public enum FilterDecision: Equatable { case allow, silence, hide }

    /// Normalised rule phrases, cached: decide() runs per incoming
    /// message and must not re-normalise every phrase every time.
    private static var normalizedPhraseCache: [String: String] = [:]
    private static let normalizedPhraseLock = NSLock()

    private static func normalizedPhrase(_ phrase: String) -> String {
        normalizedPhraseLock.lock()
        if let cached = normalizedPhraseCache[phrase] {
            normalizedPhraseLock.unlock()
            return cached
        }
        normalizedPhraseLock.unlock()
        let normalized = normalizeAr(phrase)
        normalizedPhraseLock.lock()
        if normalizedPhraseCache.count >= 512 { normalizedPhraseCache.removeAll() }
        normalizedPhraseCache[phrase] = normalized
        normalizedPhraseLock.unlock()
        return normalized
    }

    public static func decide(text: String, rules: [KeywordRule]) -> FilterDecision {
        // Gate first: no rules (the common case) must cost nothing —
        // not even normalising the message text.
        guard rules.contains(where: { !$0.phrase.isEmpty }) else { return .allow }
        let hay = normalizeAr(text)
        var result: FilterDecision = .allow
        for rule in rules where !rule.phrase.isEmpty {
            if hay.contains(normalizedPhrase(rule.phrase)) {
                if rule.hideMessage { return .hide }
                result = .silence
            }
        }
        return result
    }

    private static func defaultsKey(_ name: String, accountKey: String) -> String {
        "rafgram.w3.\(name).\(accountKey)"
    }
    private static var keywordCache: [String: [KeywordRule]] = [:]
    private static let keywordLock = NSLock()

    public static func keywordRules(accountKey: String) -> [KeywordRule] {
        keywordLock.lock()
        if let cached = keywordCache[accountKey] {
            keywordLock.unlock()
            return cached
        }
        keywordLock.unlock()
        let rules: [KeywordRule]
        if let data = RafGramDefaults.shared.data(forKey: defaultsKey("keywords", accountKey: accountKey)),
           let decoded = try? JSONDecoder().decode([KeywordRule].self, from: data) {
            rules = decoded
        } else {
            rules = []
        }
        keywordLock.lock(); keywordCache[accountKey] = rules; keywordLock.unlock()
        return rules
    }
    public static func setKeywordRules(_ rules: [KeywordRule], accountKey: String) {
        let capped = Array(rules.prefix(200))
        keywordLock.lock(); keywordCache[accountKey] = capped; keywordLock.unlock()
        if let data = try? JSONEncoder().encode(capped) {
            RafGramDefaults.shared.set(data, forKey: defaultsKey("keywords", accountKey: accountKey))
        }
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    // MARK: Streamer mode masking
    public static func maskedPhone(_ phone: String) -> String {
        let digits = phone.filter(\.isNumber)
        guard digits.count > 4 else { return "•••" }
        return "+\(digits.prefix(3)) ••• ••• \(digits.suffix(2))"
    }
    public static func maskedUsername(_ name: String) -> String {
        guard let first = name.first else { return "•••" }
        return "@\(first)•••"
    }
    public static func maskedName(_ name: String) -> String {
        name.split(separator: " ").map { "\($0.prefix(1))•••" }.joined(separator: " ")
    }

    // MARK: Decoy PIN (salted hash only; PIN itself never stored)
    public static func setDecoyPIN(_ pin: String, accountKey: String) {
        let salt = UUID().uuidString
        let hash = SHA256.hash(data: Data((salt + pin).utf8)).map { String(format: "%02x", $0) }.joined()
        RafGramDefaults.shared.set("\(salt):\(hash)", forKey: defaultsKey("decoy", accountKey: accountKey))
    }
    public static func isDecoyPIN(_ pin: String, accountKey: String) -> Bool {
        guard let stored = RafGramDefaults.shared.string(forKey: defaultsKey("decoy", accountKey: accountKey)),
              let sep = stored.firstIndex(of: ":") else { return false }
        let salt = String(stored[..<sep])
        let hash = SHA256.hash(data: Data((salt + pin).utf8)).map { String(format: "%02x", $0) }.joined()
        let expected = String(stored[stored.index(after: sep)...])
        guard hash.count == expected.count else { return false }
        var diff: UInt8 = 0
        for (a, b) in zip(hash.utf8, expected.utf8) { diff |= a ^ b }
        return diff == 0
    }
    public static func clearDecoyPIN(accountKey: String) {
        RafGramDefaults.shared.removeObject(forKey: defaultsKey("decoy", accountKey: accountKey))
    }

    /// In-memory caches for the JSON/dictionary lists below: chat-list
    /// hooks (isLocallyPinned, foldersContaining, category) must not
    /// re-decode JSON from UserDefaults per row. Every save* writer
    /// below refreshes its cache, so they cannot go stale in-app.
    private static let listCacheLock = NSLock()
    private static var categoriesCache: [String: [String: String]] = [:]
    private static var pinsCache: [String: [LocalPin]] = [:]
    private static var foldersCache: [String: [LocalFolder]] = [:]
    private static var bookmarksCache: [String: [Bookmark]] = [:]

    // MARK: Chat categories
    private static func categoriesMap(accountKey: String) -> [String: String] {
        listCacheLock.lock()
        if let cached = categoriesCache[accountKey] {
            listCacheLock.unlock()
            return cached
        }
        listCacheLock.unlock()
        let map = (RafGramDefaults.shared.dictionary(forKey: defaultsKey("categories", accountKey: accountKey)) as? [String: String]) ?? [:]
        listCacheLock.lock(); categoriesCache[accountKey] = map; listCacheLock.unlock()
        return map
    }
    public static func category(peerId: Int64, accountKey: String) -> String? {
        categoriesMap(accountKey: accountKey)[String(peerId)]
    }
    public static func setCategory(_ category: String?, peerId: Int64, accountKey: String) {
        var map = categoriesMap(accountKey: accountKey)
        if let category, !category.isEmpty { map[String(peerId)] = category } else { map[String(peerId)] = nil }
        listCacheLock.lock(); categoriesCache[accountKey] = map; listCacheLock.unlock()
        RafGramDefaults.shared.set(map, forKey: defaultsKey("categories", accountKey: accountKey))
    }

    // MARK: Unlimited local pins (above Telegram's server pin limit)
    // Telegram caps pinned chats on the server; this layer is local-only:
    // extra pins live on this device, ordered by the user, and never claim
    // to break the server limit or appear in official clients. Optional
    // sync (companion/export) can carry them between RafGram installs.
    public struct LocalPin: Codable, Equatable {
        public var peerId: Int64
        public var order: Int          // lower = higher in the list
        public var pinnedAt: Date
        public init(peerId: Int64, order: Int, pinnedAt: Date = Date()) {
            self.peerId = peerId; self.order = order; self.pinnedAt = pinnedAt
        }
    }
    public static func localPins(accountKey: String) -> [LocalPin] {
        listCacheLock.lock()
        if let cached = pinsCache[accountKey] {
            listCacheLock.unlock()
            return cached
        }
        listCacheLock.unlock()
        let list: [LocalPin]
        if let data = RafGramDefaults.shared.data(forKey: defaultsKey("localPins", accountKey: accountKey)),
           let decoded = try? JSONDecoder().decode([LocalPin].self, from: data) {
            list = decoded.sorted { $0.order < $1.order }
        } else {
            list = []
        }
        listCacheLock.lock(); pinsCache[accountKey] = list; listCacheLock.unlock()
        return list
    }
    private static func saveLocalPins(_ list: [LocalPin], accountKey: String) {
        let renumbered = list.enumerated().map { LocalPin(peerId: $0.element.peerId, order: $0.offset, pinnedAt: $0.element.pinnedAt) }
        listCacheLock.lock(); pinsCache[accountKey] = renumbered; listCacheLock.unlock()
        if let data = try? JSONEncoder().encode(renumbered) {
            RafGramDefaults.shared.set(data, forKey: defaultsKey("localPins", accountKey: accountKey))
        }
    }
    /// No practical cap: any number of local pins, newest on top.
    @discardableResult
    public static func toggleLocalPin(peerId: Int64, accountKey: String) -> Bool {
        var list = localPins(accountKey: accountKey)
        if let i = list.firstIndex(where: { $0.peerId == peerId }) {
            list.remove(at: i); saveLocalPins(list, accountKey: accountKey); return false
        }
        list.insert(LocalPin(peerId: peerId, order: 0), at: 0)
        saveLocalPins(list, accountKey: accountKey); return true
    }
    public static func moveLocalPin(peerId: Int64, to index: Int, accountKey: String) {
        var list = localPins(accountKey: accountKey)
        guard let from = list.firstIndex(where: { $0.peerId == peerId }) else { return }
        let pin = list.remove(at: from)
        list.insert(pin, at: max(0, min(index, list.count)))
        saveLocalPins(list, accountKey: accountKey)
    }
    public static func isLocallyPinned(peerId: Int64, accountKey: String) -> Bool {
        localPins(accountKey: accountKey).contains { $0.peerId == peerId }
    }
    /// Chat-list ordering: server pins first (Telegram's own), then local
    /// pins in user order, then the rest untouched. Pure function for hooks.
    public static func mergedPinOrder(serverPinned: [Int64], accountKey: String) -> [Int64] {
        var seen = Set(serverPinned)
        var out = serverPinned
        for pin in localPins(accountKey: accountKey) where !seen.contains(pin.peerId) {
            seen.insert(pin.peerId); out.append(pin.peerId)
        }
        return out
    }

    // MARK: Unlimited local folders (above Telegram's server folder limit)
    // Local folders sit beside Telegram's own folders; a chat may belong to
    // several local folders at once. Server folders are untouched, and
    // official clients never see these. Optional sync via export/import or
    // the companion; merge is last-write-wins per folder by updatedAt.
    public struct LocalFolder: Codable, Equatable, Identifiable {
        public var id: String
        public var name: String
        public var emoji: String
        public var peerIds: [Int64]
        public var order: Int
        public var updatedAt: Date
        public init(id: String = UUID().uuidString, name: String, emoji: String = "📁",
                    peerIds: [Int64] = [], order: Int = 0, updatedAt: Date = Date()) {
            self.id = id; self.name = name; self.emoji = emoji
            self.peerIds = peerIds; self.order = order; self.updatedAt = updatedAt
        }
    }
    public static func localFolders(accountKey: String) -> [LocalFolder] {
        listCacheLock.lock()
        if let cached = foldersCache[accountKey] {
            listCacheLock.unlock()
            return cached
        }
        listCacheLock.unlock()
        let list: [LocalFolder]
        if let data = RafGramDefaults.shared.data(forKey: defaultsKey("localFolders", accountKey: accountKey)),
           let decoded = try? JSONDecoder().decode([LocalFolder].self, from: data) {
            list = decoded.sorted { $0.order < $1.order }
        } else {
            list = []
        }
        listCacheLock.lock(); foldersCache[accountKey] = list; listCacheLock.unlock()
        return list
    }
    private static func saveLocalFolders(_ list: [LocalFolder], accountKey: String) {
        var renumbered = list
        for i in renumbered.indices { renumbered[i].order = i }
        listCacheLock.lock(); foldersCache[accountKey] = renumbered; listCacheLock.unlock()
        if let data = try? JSONEncoder().encode(renumbered) {
            RafGramDefaults.shared.set(data, forKey: defaultsKey("localFolders", accountKey: accountKey))
        }
    }
    /// No practical cap on folder count or chats per folder.
    @discardableResult
    public static func createLocalFolder(name: String, emoji: String = "📁", accountKey: String) -> LocalFolder {
        var list = localFolders(accountKey: accountKey)
        let folder = LocalFolder(name: name, emoji: emoji, order: list.count)
        list.append(folder); saveLocalFolders(list, accountKey: accountKey)
        return folder
    }
    public static func deleteLocalFolder(id: String, accountKey: String) {
        saveLocalFolders(localFolders(accountKey: accountKey).filter { $0.id != id }, accountKey: accountKey)
    }
    public static func renameLocalFolder(id: String, name: String, emoji: String? = nil, accountKey: String) {
        var list = localFolders(accountKey: accountKey)
        guard let i = list.firstIndex(where: { $0.id == id }) else { return }
        list[i].name = name
        if let emoji { list[i].emoji = emoji }
        list[i].updatedAt = Date()
        saveLocalFolders(list, accountKey: accountKey)
    }
    @discardableResult
    public static func toggleChatInFolder(peerId: Int64, folderId: String, accountKey: String) -> Bool {
        var list = localFolders(accountKey: accountKey)
        guard let i = list.firstIndex(where: { $0.id == folderId }) else { return false }
        if let j = list[i].peerIds.firstIndex(of: peerId) {
            list[i].peerIds.remove(at: j)
            list[i].updatedAt = Date(); saveLocalFolders(list, accountKey: accountKey); return false
        }
        list[i].peerIds.append(peerId)
        list[i].updatedAt = Date(); saveLocalFolders(list, accountKey: accountKey); return true
    }
    public static func foldersContaining(peerId: Int64, accountKey: String) -> [LocalFolder] {
        localFolders(accountKey: accountKey).filter { $0.peerIds.contains(peerId) }
    }
    /// One-time migration: wave-3 single categories become local folders.
    public static func migrateCategoriesToFolders(accountKey: String) {
        guard localFolders(accountKey: accountKey).isEmpty,
              let map = RafGramDefaults.shared.dictionary(forKey: defaultsKey("categories", accountKey: accountKey)) as? [String: String],
              !map.isEmpty else { return }
        var byName: [String: [Int64]] = [:]
        for (peer, name) in map { if let id = Int64(peer) { byName[name, default: []].append(id) } }
        let folders = byName.keys.sorted().enumerated().map {
            LocalFolder(name: $0.element, peerIds: byName[$0.element] ?? [], order: $0.offset)
        }
        saveLocalFolders(folders, accountKey: accountKey)
    }
    // Optional sync payload (companion / export file). Merge: per folder id,
    // newer updatedAt wins; pins merge as union keeping local order first.
    public struct PinsFoldersSync: Codable {
        public var pins: [LocalPin]
        public var folders: [LocalFolder]
        public var exportedAt: Date
    }
    public static func exportPinsFolders(accountKey: String) -> Data? {
        try? JSONEncoder().encode(PinsFoldersSync(pins: localPins(accountKey: accountKey),
                                                  folders: localFolders(accountKey: accountKey),
                                                  exportedAt: Date()))
    }
    public static func importPinsFolders(_ data: Data, accountKey: String) -> Bool {
        guard let incoming = try? JSONDecoder().decode(PinsFoldersSync.self, from: data) else { return false }
        var pins = localPins(accountKey: accountKey)
        let known = Set(pins.map(\.peerId))
        pins.append(contentsOf: incoming.pins.filter { !known.contains($0.peerId) })
        saveLocalPins(pins, accountKey: accountKey)
        var folders = localFolders(accountKey: accountKey)
        for folder in incoming.folders {
            if let i = folders.firstIndex(where: { $0.id == folder.id }) {
                if folder.updatedAt > folders[i].updatedAt { folders[i] = folder }
            } else { folders.append(folder) }
        }
        saveLocalFolders(folders, accountKey: accountKey)
        return true
    }

    // MARK: Bookmarks (capped, newest first)
    public struct Bookmark: Codable, Equatable {
        public var peerId: Int64
        public var messageId: Int32
        public var preview: String
        public var date: Date
        public init(peerId: Int64, messageId: Int32, preview: String, date: Date = Date()) {
            self.peerId = peerId; self.messageId = messageId
            self.preview = String(preview.prefix(200)); self.date = date
        }
    }
    public static let bookmarkCap = 500
    public static func bookmarks(accountKey: String) -> [Bookmark] {
        listCacheLock.lock()
        if let cached = bookmarksCache[accountKey] {
            listCacheLock.unlock()
            return cached
        }
        listCacheLock.unlock()
        let list: [Bookmark]
        if let data = RafGramDefaults.shared.data(forKey: defaultsKey("bookmarks", accountKey: accountKey)),
           let decoded = try? JSONDecoder().decode([Bookmark].self, from: data) {
            list = decoded
        } else {
            list = []
        }
        listCacheLock.lock(); bookmarksCache[accountKey] = list; listCacheLock.unlock()
        return list
    }
    public static func toggleBookmark(_ bookmark: Bookmark, accountKey: String) -> Bool {
        var list = bookmarks(accountKey: accountKey)
        if let i = list.firstIndex(where: { $0.peerId == bookmark.peerId && $0.messageId == bookmark.messageId }) {
            list.remove(at: i)
            saveBookmarks(list, accountKey: accountKey)
            return false
        }
        list.insert(bookmark, at: 0)
        saveBookmarks(Array(list.prefix(bookmarkCap)), accountKey: accountKey)
        return true
    }
    private static func saveBookmarks(_ list: [Bookmark], accountKey: String) {
        listCacheLock.lock(); bookmarksCache[accountKey] = list; listCacheLock.unlock()
        if let data = try? JSONEncoder().encode(list) {
            RafGramDefaults.shared.set(data, forKey: defaultsKey("bookmarks", accountKey: accountKey))
        }
    }

    // MARK: Forward without source (local text sanitising)
    public static func stripForwardAttribution(_ text: String) -> String {
        let prefixes = ["forwarded from", "تمت إعادة توجيهها من", "رسالة معاد توجيهها من", "via @", "بواسطة @"]
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { line in
                let l = normalizeAr(String(line))
                return !prefixes.contains { l.hasPrefix(normalizeAr($0)) }
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Export redaction (message-to-image / share safety)
    public static func redact(_ text: String) -> String {
        var out = text
        let patterns: [(String, String)] = [
            ("\\+?\\d[\\d\\s\\-]{7,}\\d", "••• رقم •••"),
            ("@[A-Za-z0-9_]{4,}", "@•••"),
            ("https?://\\S+", "••• رابط •••"),
            ("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "••• بريد •••"),
        ]
        for (pattern, replacement) in patterns {
            out = out.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return out
    }

    // MARK: Bulk-action rate limiter (token bucket)
    public final class RateLimiter {
        private var tokens: Double
        private let capacity: Double
        private let refillPerSecond: Double
        private var last: Date
        private let lock = NSLock()
        public init(capacity: Double = 20, refillPerSecond: Double = 2) {
            self.capacity = capacity; self.tokens = capacity
            self.refillPerSecond = refillPerSecond; self.last = Date()
        }
        /// Seconds to wait before the next action (0 = go now, token consumed).
        public func acquire(now: Date = Date()) -> TimeInterval {
            lock.lock(); defer { lock.unlock() }
            tokens = min(capacity, tokens + now.timeIntervalSince(last) * refillPerSecond)
            last = now
            if tokens >= 1 { tokens -= 1; return 0 }
            return (1 - tokens) / refillPerSecond
        }
    }
}

// MARK: - Novagram-parity engines (clean-room, local decisions only)
// Every engine below is pure local logic/prefs. Deep hooks into chat
// list, camera, calls, CarPlay and notifications are documented in
// docs/WAVE3_AR.md and NOT claimed working until built + device-tested.
public extension RafGramWave3 {
    // Unread reminder: prefs + due decision (notification hook later)
    struct UnreadReminderPrefs: Codable, Equatable {
        public var minutes: Int = 5
        public var sound: String = "chime"
        public init() {}
    }
    static func unreadReminderDue(unreadSince: Date, now: Date = Date(), prefs: UnreadReminderPrefs) -> Bool {
        now.timeIntervalSince(unreadSince) >= Double(max(1, prefs.minutes)) * 60
    }
    // Share-settings link: feature raw values only, never secrets/tokens
    static func settingsShareLink(enabled: [RafGramFeature]) -> String {
        "rafgram://settings?f=" + enabled.map(\.rawValue).joined(separator: ",")
    }
    static func parseSettingsShareLink(_ link: String) -> [RafGramFeature] {
        // Bulk form rafgram://settings?f=a,b and the single-row form
        // copied on long press in Settings, rafgram://settings/<feature>.
        if link.hasPrefix("rafgram://settings?f=") {
            return link.dropFirst("rafgram://settings?f=".count)
                .split(separator: ",").compactMap { RafGramFeature(rawValue: String($0)) }
        }
        if link.hasPrefix("rafgram://settings/") {
            let name = String(link.dropFirst("rafgram://settings/".count))
            return RafGramFeature(rawValue: name).map { [$0] } ?? []
        }
        return []
    }
    // Foreign numbers: allow own country codes, mute/block the rest
    enum ForeignDecision: Equatable { case allow, mute, block }
    static func foreignDecision(phone: String, ownCountryCodes: [String], mode: ForeignDecision) -> ForeignDecision {
        let digits = phone.filter(\.isNumber)
        if ownCountryCodes.contains(where: { digits.hasPrefix($0.filter(\.isNumber)) }) { return .allow }
        return mode
    }
    // Auto text suffix + text style + new alphabet (outgoing transforms)
    static func applySuffix(_ text: String, suffix: String) -> String {
        suffix.isEmpty || text.hasSuffix(suffix) ? text : text + "\n" + suffix
    }
    enum TextStyle: String, Codable { case plain, bold, italic, mono, strike }
    static func applyTextStyle(_ text: String, style: TextStyle) -> String {
        switch style {
        case .plain: return text
        case .bold: return "**\(text)**"
        case .italic: return "__\(text)__"
        case .mono: return "`\(text)`"
        case .strike: return "~~\(text)~~"
        }
    }
    /// Decorative alphabet swap for Latin letters (reversible map).
    static func newAlphabet(_ text: String) -> String {
        let from = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
        let to = Array("αβ¢∂εƒghιjκlмηορqяѕтυνωχуzΑΒCDEFGHIJKLMNOPQRSTUVWXYZ")
        guard from.count == to.count else { return text }
        let map = Dictionary(uniqueKeysWithValues: zip(from, to))
        return String(text.map { map[$0] ?? $0 })
    }
    // Ask-before-sending kinds + auto sticker/heart decisions
    enum SendKind: String { case text, voice, sticker, gift, media }
    static func needsSendConfirmation(kind: SendKind, enabled: Bool) -> Bool {
        enabled && (kind == .voice || kind == .sticker || kind == .gift)
    }
    static func shouldAutoSticker(kind: SendKind, enabled: Bool, hasLastSticker: Bool) -> Bool {
        enabled && kind == .text && hasLastSticker
    }
    static func shouldHeartEffect(kind: SendKind, enabled: Bool) -> Bool {
        enabled && kind == .text
    }
    // Voice prefs: recognition language + translate transcription
    struct VoicePrefs: Codable, Equatable {
        public var recognitionLanguage: String = "ar-IQ"
        public var translateTranscription: Bool = false
        public var targetLanguage: String = "ar"
        public init() {}
    }
    // Auto-accept join requests: rate-limited decision (hook later)
    static func autoAcceptDecision(isAdmin: Bool, enabled: Bool, limiter: RateLimiter) -> Bool {
        isAdmin && enabled && limiter.acquire() == 0
    }
    // Call recording: consent gate, never silent
    static func callRecordingAllowed(enabled: Bool, selfConsent: Bool, peerConsent: Bool) -> Bool {
        enabled && selfConsent && peerConsent
    }
    // Voice changer presets (audio-unit params for the deep hook)
    struct VoicePreset: Codable, Equatable {
        public var nameAr: String
        public var pitchSemitones: Double
        public var formant: Double
    }
    static let voicePresets: [VoicePreset] = [
        VoicePreset(nameAr: "طبيعي", pitchSemitones: 0, formant: 0),
        VoicePreset(nameAr: "عميق", pitchSemitones: -4, formant: -0.3),
        VoicePreset(nameAr: "حاد", pitchSemitones: 4, formant: 0.3),
        VoicePreset(nameAr: "روبوت", pitchSemitones: -2, formant: 0.8),
    ]
    // Round video from gallery: max 60s, cut to first minute (Nova parity)
    static func roundVideoTrimSeconds(duration: Double) -> Double { min(max(duration, 0), 60) }
    // Quick menu items (chat-list long press, hook later)
    static let quickMenuItemsAr = ["الملف الشخصي", "الصورة", "المكالمات", "الوسائط", "البحث", "نسخ الرقم"]
    // Accent colour (palm green / fired clay, never navy-gold)
    static let accentHex = "#1F5C45"
    static let accentSecondaryHex = "#C05621"
}
