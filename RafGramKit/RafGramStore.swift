// RafGram — per-account feature store + encrypted local archive vault.
// Risky features default OFF. Archive is AES-GCM encrypted with a key kept
// in the Keychain (this device only); secret chats are never archived.

import Foundation
import CryptoKit
import Security

public enum RafGramFeature: String, CaseIterable {
    case ghostRead, ghostTyping, ghostOnline, ghostStories
    case keepDeleted, keepEdited, saveViewOnce, saveRestricted
    case proxyWatchdog, hideSponsored, hideStories, hiddenChats, chatLock, templates, reminders, downloadManager, superSearch, translation, unlimitedAccounts

    public var titleAr: String {
        switch self {
        case .ghostRead: return "إخفاء قراءتي"
        case .ghostTyping: return "إخفاء الكتابة"
        case .ghostOnline: return "إخفاء ظهوري"
        case .ghostStories: return "إخفاء مشاهدة القصص"
        case .keepDeleted: return "حفظ الرسائل المحذوفة"
        case .keepEdited: return "حفظ تعديلات الرسائل"
        case .saveViewOnce: return "حفظ المرة الواحدة"
        case .saveRestricted: return "حفظ المحتوى المقيد"
        case .proxyWatchdog: return "مراقب الاتصال والبروكسي"
        case .hideSponsored: return "إخفاء الإعلانات"
        case .hideStories: return "إخفاء القصص"
        case .hiddenChats: return "المحادثات المخفية"
        case .chatLock: return "قفل المحادثات"
        case .templates: return "قوالب الرد السريع"
        case .reminders: return "التذكيرات"
        case .downloadManager: return "مدير التنزيل"
        case .superSearch: return "البحث الخارق المحلي"
        case .translation: return "الترجمة داخل المحادثة"
        case .unlimitedAccounts: return "حسابات بلا حد"
        }
    }

    public var detailAr: String {
        switch self {
        case .ghostRead: return "لا يصل الطرف الآخر تأكيد قراءة"
        case .ghostTyping: return "لا تظهر حالة «يكتب…»"
        case .ghostOnline: return "يبقى آخر ظهور مخفياً قدر الإمكان"
        case .ghostStories: return "مشاهدة القصص دون تسجيل مشاهدة"
        case .keepDeleted: return "المحذوف يبقى ظاهراً عندك بمكانه"
        case .keepEdited: return "عرض النص قبل التعديل وبعده"
        case .saveViewOnce: return "وسائط المرة الواحدة تُحفظ بخزنتك"
        case .saveRestricted: return "حفظ وتوجيه المحتوى المقيد"
        case .proxyWatchdog: return "إصلاح التعليق على «يتم التحديث» تلقائياً"
        case .hideSponsored: return "إخفاء الرسائل الممولة بالقنوات"
        case .hideStories: return "إخفاء شريط القصص من القائمة"
        case .hiddenChats: return "إخفاء محادثات خلف قفل الجهاز"
        case .chatLock: return "بصمة أو رمز قبل فتح محادثة"
        case .templates: return "نصوص جاهزة ترسلها بضغطة"
        case .reminders: return "تذكير بأي رسالة بوقتها"
        case .downloadManager: return "قائمة تنزيل بحدود سرعة وشبكة"
        case .superSearch: return "بحث بمحادثاتك وأرشيفك على الجهاز"
        case .translation: return "ترجمة الرسائل دون مغادرة المحادثة"
        case .unlimitedAccounts: return "تجاوز حد الحسابات المعتاد"
        }
    }

    /// On by default only for the connection watchdog (safe, no Terms risk).
    public var defaultOn: Bool { self == .proxyWatchdog }
    public var isRisky: Bool { ![.proxyWatchdog, .hideStories, .templates, .reminders, .downloadManager, .superSearch, .translation].contains(self) }
}

public final class RafGramStore {
    public static let shared = RafGramStore()
    private let defaults: UserDefaults
    private let lock = NSLock()
    /// Cached font prefs: Font.with reads these for every font lookup, so
    /// decoding JSON from UserDefaults each time is far too hot.
    fileprivate var cachedFontPrefs: RafGramFontPrefs?
    fileprivate let fontPrefsLock = NSLock()

    /// Account key is synced by the app when an account becomes primary
    /// (SharedAccountContext, patch 0004) and again when RafGram settings
    /// or the chat list opens; flags and archive are scoped per account.
    /// Hooks that know their account pass its peer id explicitly instead
    /// of relying on this shared value (multi-account background work).
    public var accountKey: String = "default" {
        didSet {
            if oldValue != accountKey {
                NotificationCenter.default.post(name: .rafGramAccountChanged, object: nil)
            }
        }
    }

    /// Point the shared store at an account (no-op when already there).
    public func syncAccount(peerId: Int64) {
        let key = "\(peerId)"
        if accountKey != key {
            accountKey = key
        }
    }

    private init() {
        // App group may be unavailable under free signing; fall back safely.
        self.defaults = UserDefaults(suiteName: "group.me.devrafi.rafgram") ?? .standard
    }

    private func key(_ feature: RafGramFeature, accountKey: String) -> String {
        "rafgram.\(accountKey).\(feature.rawValue)"
    }

    public func isOn(_ feature: RafGramFeature) -> Bool {
        isOn(feature, accountKey: accountKey)
    }

    /// Flag for a specific account, independent of the shared accountKey.
    public func isOn(_ feature: RafGramFeature, accountPeerId: Int64) -> Bool {
        isOn(feature, accountKey: "\(accountPeerId)")
    }

    public func isOn(_ feature: RafGramFeature, accountKey: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if defaults.object(forKey: key(feature, accountKey: accountKey)) == nil { return feature.defaultOn }
        return defaults.bool(forKey: key(feature, accountKey: accountKey))
    }

    public func set(_ feature: RafGramFeature, on: Bool) {
        lock.lock(); defaults.set(on, forKey: key(feature, accountKey: accountKey)); lock.unlock()
        NotificationCenter.default.post(name: .rafGramFlagsChanged, object: nil)
    }

    // MARK: - Encrypted archive vault (deleted / edited / view-once)

    public struct ArchiveEntry: Codable, Identifiable {
        public var id: String            // "\(peerId):\(messageId)"
        public var peerId: Int64
        public var messageId: Int32
        public var kind: String          // deleted | edited | viewOnce
        public var text: String
        public var mediaFileName: String?
        public var capturedAt: Date
        public var editedFromText: String?
        public init(peerId: Int64, messageId: Int32, kind: String, text: String,
                    mediaFileName: String? = nil, editedFromText: String? = nil) {
            self.id = "\(peerId):\(messageId):\(kind)"
            self.peerId = peerId; self.messageId = messageId; self.kind = kind
            self.text = text; self.mediaFileName = mediaFileName
            self.capturedAt = Date(); self.editedFromText = editedFromText
        }
    }

    private func vaultDir(accountKey: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("RafGramVault/\(accountKey)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.protectionKey: FileProtectionType.complete])
        return dir
    }

    private func vaultKey(accountKey: String) -> SymmetricKey {
        let tag = "me.devrafi.rafgram.vault.\(accountKey)"
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: tag,
                                    kSecReturnData as String: true]
        var item: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
           let data = item as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        let add: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                  kSecAttrAccount as String: tag,
                                  kSecValueData as String: raw,
                                  kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        SecItemAdd(add as CFDictionary, nil)
        return key
    }

    private func seal(_ data: Data, accountKey: String) -> Data? {
        guard let box = try? AES.GCM.seal(data, using: vaultKey(accountKey: accountKey)) else { return nil }
        return box.combined
    }

    private func open(_ data: Data, accountKey: String) -> Data? {
        guard let box = try? AES.GCM.SealedBox(combined: data) else { return nil }
        return try? AES.GCM.open(box, using: vaultKey(accountKey: accountKey))
    }

    public func archive(_ entry: ArchiveEntry) {
        archive(entry, accountKey: accountKey)
    }

    /// Archive into a specific account's vault, whatever the shared
    /// accountKey currently points at (background multi-account hooks).
    public func archive(_ entry: ArchiveEntry, accountPeerId: Int64) {
        archive(entry, accountKey: "\(accountPeerId)")
    }

    public func archive(_ entry: ArchiveEntry, accountKey: String) {
        guard let json = try? JSONEncoder().encode(entry),
              let sealed = seal(json, accountKey: accountKey) else { return }
        let name = entry.id.replacingOccurrences(of: ":", with: "_") + ".vault"
        try? sealed.write(to: vaultDir(accountKey: accountKey).appendingPathComponent(name),
                          options: [.atomic, .completeFileProtection])
    }

    public func archiveMedia(_ data: Data, name: String) -> String? {
        archiveMedia(data, name: name, accountKey: accountKey)
    }

    public func archiveMedia(_ data: Data, name: String, accountPeerId: Int64) -> String? {
        archiveMedia(data, name: name, accountKey: "\(accountPeerId)")
    }

    public func archiveMedia(_ data: Data, name: String, accountKey: String) -> String? {
        guard let sealed = seal(data, accountKey: accountKey) else { return nil }
        let file = name + ".vault"
        do {
            try sealed.write(to: vaultDir(accountKey: accountKey).appendingPathComponent(file),
                             options: [.atomic, .completeFileProtection])
            return file
        } catch { return nil }
    }

    public func entries() -> [ArchiveEntry] {
        entries(accountKey: accountKey)
    }

    public func entries(accountKey: String) -> [ArchiveEntry] {
        let dir = vaultDir(accountKey: accountKey)
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "vault" && !$0.lastPathComponent.contains(".media.") }
            .compactMap { url in
                guard let sealed = try? Data(contentsOf: url),
                      let json = open(sealed, accountKey: accountKey) else { return nil }
                return try? JSONDecoder().decode(ArchiveEntry.self, from: json)
            }
            .sorted { $0.capturedAt > $1.capturedAt }
    }

    public func entry(peerId: Int64, messageId: Int32) -> ArchiveEntry? {
        entries().first { $0.peerId == peerId && $0.messageId == messageId }
    }

    public func openMedia(fileName: String) -> Data? {
        let key = accountKey
        guard let sealed = try? Data(contentsOf: vaultDir(accountKey: key).appendingPathComponent(fileName)) else { return nil }
        return open(sealed, accountKey: key)
    }

    /// Wipes the vault files AND the capture registry that accounts for
    /// them, so dedupe/caps do not keep counting deleted media (a stale
    /// registry would block re-capture and shrink the vault budget).
    public func wipeArchive() {
        let key = accountKey
        try? FileManager.default.removeItem(at: vaultDir(accountKey: key))
        RafGramWave2Media.clearRegistry(accountKey: key)
        NotificationCenter.default.post(name: .rafGramFlagsChanged, object: nil)
    }
}

public extension Notification.Name {
    static let rafGramFlagsChanged = Notification.Name("rafgram.flagsChanged")
    static let rafGramAccountChanged = Notification.Name("rafgram.accountChanged")
}

// MARK: - Font control (always-bold, weight, size, Arabic font, line spacing)

public struct RafGramFontPrefs: Codable, Equatable {
    public var alwaysBold: Bool = false
    public var weight: Int = 0          // 0 regular, 1 medium, 2 semibold, 3 bold, 4 heavy
    public var sizeDelta: Double = 0    // -3 ... +6 pt, applied with caps
    public var arabicFont: String = ""  // "" = system; else UIFont name
    public var lineSpacing: Double = 0  // 0 ... 8 pt extra
    public init() {}

    public static let arabicFonts: [(name: String, titleAr: String)] = [
        ("", "خط النظام"),
        ("GeezaPro", "جيزة"),
        ("AlNile", "النيل"),
        ("Damascus", "دمشق"),
        ("Baghdad", "بغداد"),
        ("KufiStandardGK", "كوفي"),
    ]
}

public extension RafGramStore {
    var fontPrefs: RafGramFontPrefs {
        get {
            fontPrefsLock.lock()
            if let cached = cachedFontPrefs {
                fontPrefsLock.unlock()
                return cached
            }
            fontPrefsLock.unlock()
            let prefs: RafGramFontPrefs
            if let data = UserDefaults.standard.data(forKey: "rafgram.fontPrefs"),
               let decoded = try? JSONDecoder().decode(RafGramFontPrefs.self, from: data) {
                prefs = decoded
            } else {
                prefs = RafGramFontPrefs()
            }
            fontPrefsLock.lock()
            cachedFontPrefs = prefs
            fontPrefsLock.unlock()
            return prefs
        }
        set {
            fontPrefsLock.lock()
            cachedFontPrefs = newValue
            fontPrefsLock.unlock()
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: "rafgram.fontPrefs")
            }
            NotificationCenter.default.post(name: .rafGramFlagsChanged, object: nil)
        }
    }
}
