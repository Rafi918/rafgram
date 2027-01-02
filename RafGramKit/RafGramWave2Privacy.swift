// RafGram — Wave 2 privacy: hidden chats, per-chat lock, and the gates for
// hiding sponsored messages / the stories strip and always offering message
// translation. Hooks live in patches/0010-translation-hidden-hide.patch.
//
// Honest limits (also shown in the management screen):
// - Hidden chats are filtered out of the chat list (root, archive, folders)
//   only. Search, notifications, share/forward pickers and chat previews can
//   still surface them; opening one through normal navigation asks for device
//   authentication first. Unread badges / archive counters still count them.
// - The chat lock gates normal navigation (navigateToChatController). Direct
//   makeChatController callers and previews are not gated.
// - Authentication is the device passcode / biometrics (LocalAuthentication).
//   If the device has no passcode, a RafGram fallback PIN (salted hash in
//   Keychain) gates instead. Hidden/lock switches cannot be turned on until
//   one of those gates exists. A locked Keychain never caches an empty set.
// - Nothing here touches Premium: translation uses Telegram's existing
//   per-message translate path / the iOS system sheet, just always offered.

import Foundation
import UIKit
import LocalAuthentication
import CryptoKit
import Security

public enum RafGramWave2 {
    /// How long an authentication keeps a chat unlocked / hidden chats
    /// revealed. Cleared early when the app enters the background.
    public static let sessionDuration: TimeInterval = 5 * 60

    // MARK: - Feature flags (per account, independent of RafGramStore.accountKey)

    /// Reads a feature switch for a specific account. Hooks that know
    /// their account must not rely on the shared accountKey (it follows
    /// the primary account); this mirrors RafGramStore's storage format
    /// ("rafgram.<accountPeerId>.<feature>") exactly.
    public static func isEnabled(_ feature: RafGramFeature, accountPeerId: Int64) -> Bool {
        // Delegate to the store: cached, locked, one defaults container.
        RafGramStore.shared.isOn(feature, accountPeerId: accountPeerId)
    }

    /// Keeps RafGramStore.accountKey in step with the account on screen, for
    /// the hooks that can only read the shared store (stories strip, wave 1).
    public static func syncAccountKey(accountPeerId: Int64) {
        RafGramStore.shared.syncAccount(peerId: accountPeerId)
    }

    // MARK: - Hidden / locked sets (encrypted at rest, per account)

    public struct PrivacySets: Codable, Equatable {
        public var hidden: Set<Int64> = []
        public var locked: Set<Int64> = []
        public init() {}
    }

    private static let lock = NSLock()
    private static var cache: [Int64: PrivacySets] = [:]
    /// Accounts whose privacy file was read successfully. A locked-device
    /// miss must never land here: caching empty would open hidden chats.
    private static var cacheReady: Set<Int64> = []
    private static var unlockedUntil: [String: Date] = [:]
    private static var revealedUntil: [String: Date] = [:]
    private static var revealAllUntil: [Int64: Date] = [:]

    private static func sessionKey(peerId: Int64, accountPeerId: Int64) -> String {
        "\(accountPeerId):\(peerId)"
    }

    private static func setsFile(accountPeerId: Int64) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("RafGramPrivacy", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.protectionKey: FileProtectionType.complete])
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        var mutableDir = dir; try? mutableDir.setResourceValues(values)
        return dir.appendingPathComponent("\(accountPeerId).bin")
    }

    private static func setsKey(accountPeerId: Int64) -> SymmetricKey? {
        let tag = "me.devrafi.rafgram.privacy.\(accountPeerId)"
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: tag,
                                    kSecReturnData as String: true]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        // Twin of the vault-key bug: only a missing item may create a key;
        // a locked-device error must defer, never seal with a throwaway.
        guard status == errSecItemNotFound else { return nil }
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        let add: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                  kSecAttrAccount as String: tag,
                                  kSecValueData as String: raw,
                                  kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { return nil }
        return key
    }

    /// nil means the sets could not be read (locked Keychain / unreadable
    /// file). Callers that gate access must fail closed on nil.
    private static func loadSetsLocked(accountPeerId: Int64) -> PrivacySets? {
        if cacheReady.contains(accountPeerId), let cached = cache[accountPeerId] {
            return cached
        }
        let file = setsFile(accountPeerId: accountPeerId)
        // No file = nothing was ever locked/hidden: an empty set needs no
        // Keychain. Checking the key first made a Keychain failure (free
        // signing / re-signing) turn an empty account "unreadable", and
        // the navigation gate then blocked every chat (device report
        // 2027-01-02: v0.3.6, no chat opens on tap).
        if !FileManager.default.fileExists(atPath: file.path) {
            let empty = PrivacySets()
            cache[accountPeerId] = empty
            cacheReady.insert(accountPeerId)
            return empty
        }
        guard let key = setsKey(accountPeerId: accountPeerId) else {
            return nil
        }
        guard let sealed = try? Data(contentsOf: file),
              let box = try? AES.GCM.SealedBox(combined: sealed),
              let json = try? AES.GCM.open(box, using: key),
              let decoded = try? JSONDecoder().decode(PrivacySets.self, from: json) else {
            return nil
        }
        cache[accountPeerId] = decoded
        cacheReady.insert(accountPeerId)
        return decoded
    }

    public static func privacySets(accountPeerId: Int64) -> PrivacySets {
        lock.lock(); defer { lock.unlock() }
        return loadSetsLocked(accountPeerId: accountPeerId) ?? PrivacySets()
    }

    public static func privacySetsAvailable(accountPeerId: Int64) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return loadSetsLocked(accountPeerId: accountPeerId) != nil
    }

    private static func save(_ sets: PrivacySets, accountPeerId: Int64) {
        lock.lock()
        cache[accountPeerId] = sets
        cacheReady.insert(accountPeerId)
        lock.unlock()
        if let key = setsKey(accountPeerId: accountPeerId),
           let json = try? JSONEncoder().encode(sets),
           let box = try? AES.GCM.seal(json, using: key),
           let combined = box.combined {
            try? combined.write(to: setsFile(accountPeerId: accountPeerId),
                                options: [.atomic, .completeFileProtection])
        }
        // Reuses the flags notification: the chat list observes it to rebuild
        // its entries, so hiding/unhiding applies without waiting for a new
        // message to refresh the list.
        RafGramNotify.post(.rafGramFlagsChanged)
        RafGramNotify.post(.rafGramPrivacyChanged)
    }

    public static func isHidden(peerId: Int64, accountPeerId: Int64) -> Bool {
        // Chat-list hot path: cached set lookup only, no struct copy of
        // both sets per row; empty set (the common case) exits at once.
        lock.lock(); defer { lock.unlock() }
        guard let sets = loadSetsLocked(accountPeerId: accountPeerId) else {
            // Unreadable while hidden-chats is on: treat as hidden.
            return isEnabled(.hiddenChats, accountPeerId: accountPeerId)
        }
        return !sets.hidden.isEmpty && sets.hidden.contains(peerId)
    }

    public static func isLocked(peerId: Int64, accountPeerId: Int64) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let sets = loadSetsLocked(accountPeerId: accountPeerId) else {
            return isEnabled(.chatLock, accountPeerId: accountPeerId)
        }
        return sets.locked.contains(peerId)
    }

    public static func setHidden(_ hidden: Bool, peerId: Int64, accountPeerId: Int64) {
        lock.lock()
        guard var sets = loadSetsLocked(accountPeerId: accountPeerId) else {
            lock.unlock()
            return
        }
        lock.unlock()
        if hidden { sets.hidden.insert(peerId) } else { sets.hidden.remove(peerId) }
        save(sets, accountPeerId: accountPeerId)
    }

    public static func setLocked(_ locked: Bool, peerId: Int64, accountPeerId: Int64) {
        lock.lock()
        guard var sets = loadSetsLocked(accountPeerId: accountPeerId) else {
            lock.unlock()
            return
        }
        lock.unlock()
        if locked { sets.locked.insert(peerId) } else { sets.locked.remove(peerId) }
        save(sets, accountPeerId: accountPeerId)
    }

    public static func clearAll(accountPeerId: Int64) {
        save(PrivacySets(), accountPeerId: accountPeerId)
        lockSession()
    }

    // MARK: - Unlock / reveal sessions

    private static let backgroundObserver: NSObjectProtocol = {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil, queue: .main
        ) { _ in
            RafGramWave2.lockSession()
        }
    }()

    public static func markUnlocked(peerId: Int64, accountPeerId: Int64) {
        _ = backgroundObserver
        let until = Date().addingTimeInterval(sessionDuration)
        lock.lock()
        unlockedUntil[sessionKey(peerId: peerId, accountPeerId: accountPeerId)] = until
        revealedUntil[sessionKey(peerId: peerId, accountPeerId: accountPeerId)] = until
        lock.unlock()
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    public static func revealAllHidden(accountPeerId: Int64) {
        _ = backgroundObserver
        lock.lock()
        revealAllUntil[accountPeerId] = Date().addingTimeInterval(sessionDuration)
        lock.unlock()
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    public static func lockSession() {
        lock.lock()
        unlockedUntil.removeAll()
        revealedUntil.removeAll()
        revealAllUntil.removeAll()
        lock.unlock()
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    private static func sessionActive(_ table: [String: Date], peerId: Int64, accountPeerId: Int64) -> Bool {
        guard let until = table[sessionKey(peerId: peerId, accountPeerId: accountPeerId)] else {
            return false
        }
        return until > Date()
    }

    /// Chat-list filter: true when this chat must not be listed right now.
    public static func shouldHideFromChatList(peerId: Int64, accountPeerId: Int64) -> Bool {
        guard isEnabled(.hiddenChats, accountPeerId: accountPeerId),
              isHidden(peerId: peerId, accountPeerId: accountPeerId) else {
            return false
        }
        lock.lock(); defer { lock.unlock() }
        if let until = revealAllUntil[accountPeerId], until > Date() {
            return false
        }
        return !sessionActive(revealedUntil, peerId: peerId, accountPeerId: accountPeerId)
    }

    /// Navigation gate: true when opening this chat must authenticate first.
    /// Returns false when the device has no passcode/biometrics to check
    /// against, so a removed device passcode cannot trap the chat forever.
    public static func needsAuthentication(peerId: Int64, accountPeerId: Int64) -> Bool {
        // Flags + sets first: LAContext/Keychain must not be paid on
        // every chat open when lock/hidden are off (the common case).
        // Unlocked chats must open from a normal tap with no prompt.
        let lockOn = isEnabled(.chatLock, accountPeerId: accountPeerId)
        let hiddenOn = isEnabled(.hiddenChats, accountPeerId: accountPeerId)
        guard lockOn || hiddenOn else { return false }
        // A live unlock session opens the chat, full stop. Checking the
        // sets first made successful authentication loop forever when
        // the sets were unreadable: auth -> markUnlocked -> re-navigate
        // -> needsAuthentication true again (v0.3.6 device report).
        // Only unlockedUntil counts here. markUnlocked sets it, so the
        // post-auth re-navigation proceeds. revealedUntil and the
        // account-wide revealAllUntil belong to the hidden-chat branch
        // below: "reveal all hidden" must not open a locked chat.
        lock.lock()
        let sessionLive = sessionActive(unlockedUntil, peerId: peerId, accountPeerId: accountPeerId)
        lock.unlock()
        if sessionLive { return false }
        // No way to authenticate = no gate. Returning true here trapped
        // every chat silently: authenticate() completed false at once
        // and the tap did nothing, contradicting the doc above.
        guard canAuthenticate || hasFallbackPIN else { return false }
        lock.lock()
        let loaded = loadSetsLocked(accountPeerId: accountPeerId)
        lock.unlock()
        // Fail closed once: unreadable sets ask for authentication, and
        // recoverAfterAuthentication (called on success) quarantines
        // the unreadable file so the next open is normal, not a loop.
        guard let sets = loaded else { return true }
        guard (lockOn && sets.locked.contains(peerId))
            || (hiddenOn && sets.hidden.contains(peerId)) else { return false }
        lock.lock(); defer { lock.unlock() }
        if lockOn, sets.locked.contains(peerId),
           !sessionActive(unlockedUntil, peerId: peerId, accountPeerId: accountPeerId) {
            return true
        }
        if hiddenOn, sets.hidden.contains(peerId),
           !sessionActive(revealedUntil, peerId: peerId, accountPeerId: accountPeerId) {
            if let until = revealAllUntil[accountPeerId], until > Date() {
                return false
            }
            return true
        }
        return false
    }

    /// Called after a successful gate authentication. If the privacy
    /// sets still cannot be read (key changed by re-signing, corrupt
    /// file), quarantine the file and seed an empty set: the successful
    /// authentication is the authorization, and without this every
    /// chat open would demand authentication forever. Readable sets
    /// are left untouched.
    public static func recoverAfterAuthentication(accountPeerId: Int64) {
        lock.lock(); defer { lock.unlock() }
        guard loadSetsLocked(accountPeerId: accountPeerId) == nil else { return }
        let file = setsFile(accountPeerId: accountPeerId)
        if FileManager.default.fileExists(atPath: file.path) {
            let stamp = Int(Date().timeIntervalSince1970)
            let quarantine = file.appendingPathExtension("corrupt-\(stamp)")
            try? FileManager.default.moveItem(at: file, to: quarantine)
        }
        cache[accountPeerId] = PrivacySets()
        cacheReady.insert(accountPeerId)
    }

    /// True when hidden chats / chat lock may be enabled: device auth or
    /// a RafGram fallback PIN is already configured.
    public static var canGatePrivateChats: Bool {
        canAuthenticate || hasFallbackPIN
    }


    // MARK: - Fallback PIN (no device passcode)

    private static let pinTag = "me.devrafi.rafgram.fallbackPIN"

    public static var hasFallbackPIN: Bool {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: pinTag]
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    /// Stores only a salted SHA-256 hash in Keychain, never the PIN itself.
    @discardableResult
    public static func setFallbackPIN(_ pin: String) -> Bool {
        guard pin.count >= 4 else { return false }
        let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        let hash = Data(SHA256.hash(data: salt + Data(pin.utf8)))
        let value = salt + hash
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: pinTag]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = value
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    public static func verifyFallbackPIN(_ pin: String) -> Bool {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: pinTag,
                                    kSecReturnData as String: true]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let value = item as? Data, value.count == 16 + 32 else { return false }
        let salt = value.prefix(16), expected = value.suffix(32)
        let hash = Data(SHA256.hash(data: salt + Data(pin.utf8)))
        // Constant-time compare.
        var diff: UInt8 = 0
        for i in 0..<32 { diff |= hash[i] ^ expected[expected.startIndex + i] }
        return diff == 0
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    private static func promptFallbackPIN(reason: String, completion: @escaping (Bool) -> Void) {
        DispatchQueue.main.async {
            guard let presenter = topViewController() else { completion(false); return }
            let alert = UIAlertController(title: "رمز RafGram", message: reason, preferredStyle: .alert)
            alert.addTextField { field in
                field.isSecureTextEntry = true
                field.keyboardType = .numberPad
                field.placeholder = "الرمز"
                field.accessibilityLabel = "رمز RafGram"
            }
            alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel) { _ in completion(false) })
            alert.addAction(UIAlertAction(title: "فتح", style: .default) { _ in
                completion(verifyFallbackPIN(alert.textFields?.first?.text ?? ""))
            })
            presenter.present(alert, animated: true)
        }
    }

    // MARK: - Device authentication

    public static var canAuthenticate: Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    /// Biometrics or device passcode. Completion always runs on the main queue.
    public static func authenticate(reason: String, completion: @escaping (Bool) -> Void) {
        let context = LAContext()
        context.localizedFallbackTitle = "استخدام رمز الجهاز"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No device passcode: fall back to the RafGram PIN if one is set.
            if hasFallbackPIN { promptFallbackPIN(reason: reason, completion: completion) }
            else { DispatchQueue.main.async { completion(false) } }
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
            DispatchQueue.main.async { completion(success) }
        }
    }
}

public extension Notification.Name {
    static let rafGramPrivacyChanged = Notification.Name("rafgram.privacyChanged")
}

// MARK: - Management screen (settings integration: push this controller)

/// Lists hidden/locked chats behind device authentication. RafGramKit has no
/// peer names, so rows show the peer id unless the host passes a resolver:
/// `RafGramWave2PrivacyViewController(accountPeerId:nameResolver:)`.
public final class RafGramWave2PrivacyViewController: UITableViewController {
    private let accountPeerId: Int64
    private let nameResolver: ((Int64) -> String?)?
    private var authenticated = false
    private var sets = RafGramWave2.PrivacySets()

    public init(accountPeerId: Int64, nameResolver: ((Int64) -> String?)? = nil) {
        self.accountPeerId = accountPeerId
        self.nameResolver = nameResolver
        super.init(style: .insetGrouped)
        title = "المخفية والمقفلة"
    }

    /// Uses the account RafGramStore currently points at (set when the
    /// RafGram settings screen opens).
    public convenience init(nameResolver: ((Int64) -> String?)? = nil) {
        self.init(accountPeerId: Int64(RafGramStore.shared.accountKey) ?? 0,
                  nameResolver: nameResolver)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var didRequestAuthentication = false

    public override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.largeTitleDisplayMode = .never
        RafGramAccessibility.prepare(self)
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if !didRequestAuthentication {
            didRequestAuthentication = true
            authenticate()
        }
    }

    private func authenticate() {
        RafGramWave2.authenticate(reason: "عرض المحادثات المخفية والمقفلة") { [weak self] ok in
            guard let self else { return }
            self.authenticated = ok
            if ok {
                self.sets = RafGramWave2.privacySets(accountPeerId: self.accountPeerId)
            }
            self.tableView.reloadData()
        }
    }

    private var hiddenIds: [Int64] { sets.hidden.sorted() }
    private var lockedIds: [Int64] { sets.locked.sorted() }

    public override func numberOfSections(in tableView: UITableView) -> Int {
        authenticated ? 3 : 1
    }

    public override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        guard authenticated else { return nil }
        switch section {
        case 0: return "المحادثات المخفية"
        case 1: return "المحادثات المقفلة"
        default: return "الجلسة"
        }
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        guard authenticated else {
            return "التحقق ببصمة أو رمز الجهاز أو رمز RafGram مطلوب."
        }
        guard section == 2 else { return nil }
        return "الإخفاء من قائمة المحادثات فقط: البحث والإشعارات وقوائم المشاركة قد تظهر المحادثة، وفتحها يطلب التحقق. الجلسة تنقفل بعد 5 دقائق أو عند خروجك من التطبيق."
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        guard authenticated else { return 1 }
        switch section {
        case 0: return max(hiddenIds.count, 1)
        case 1: return max(lockedIds.count, 1)
        default: return 3
        }
    }

    private func title(for peerId: Int64) -> String {
        nameResolver?(peerId) ?? "محادثة \(peerId)"
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "w2")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "w2")
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .none
        cell.textLabel?.textColor = .label
        cell.detailTextLabel?.text = nil

        guard authenticated else {
            cell.textLabel?.text = "اضغط للتحقق"
            cell.selectionStyle = .default
            return cell
        }
        switch indexPath.section {
        case 0:
            if hiddenIds.isEmpty {
                cell.textLabel?.text = "لا محادثات مخفية"
                cell.detailTextLabel?.text = "اضغط مطولاً على محادثة بالقائمة واختر «إخفاء المحادثة»"
            } else {
                cell.textLabel?.text = title(for: hiddenIds[indexPath.row])
                cell.detailTextLabel?.text = "اسحب للإظهار"
            }
        case 1:
            if lockedIds.isEmpty {
                cell.textLabel?.text = "لا محادثات مقفلة"
                cell.detailTextLabel?.text = "اضغط مطولاً على محادثة بالقائمة واختر «قفل المحادثة»"
            } else {
                cell.textLabel?.text = title(for: lockedIds[indexPath.row])
                cell.detailTextLabel?.text = "اسحب لإلغاء القفل"
            }
        default:
            cell.selectionStyle = .default
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "إظهار المخفية مؤقتاً (5 دقائق)"
            case 1:
                cell.textLabel?.text = "قفل الجلسة الآن"
            default:
                cell.textLabel?.text = "مسح كل المخفية والمقفلة"
                cell.textLabel?.textColor = .systemRed
            }
        }
        return cell
    }

    public override func tableView(_ tableView: UITableView, canEditRowAt indexPath: IndexPath) -> Bool {
        guard authenticated else { return false }
        if indexPath.section == 0 { return !hiddenIds.isEmpty }
        if indexPath.section == 1 { return !lockedIds.isEmpty }
        return false
    }

    public override func tableView(_ tableView: UITableView,
                                   commit editingStyle: UITableViewCell.EditingStyle,
                                   forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }
        if indexPath.section == 0 {
            RafGramWave2.setHidden(false, peerId: hiddenIds[indexPath.row], accountPeerId: accountPeerId)
        } else if indexPath.section == 1 {
            RafGramWave2.setLocked(false, peerId: lockedIds[indexPath.row], accountPeerId: accountPeerId)
        }
        sets = RafGramWave2.privacySets(accountPeerId: accountPeerId)
        tableView.reloadData()
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard authenticated else {
            authenticate()
            return
        }
        guard indexPath.section == 2 else { return }
        switch indexPath.row {
        case 0:
            RafGramWave2.revealAllHidden(accountPeerId: accountPeerId)
            navigationController?.popViewController(animated: true)
        case 1:
            RafGramWave2.lockSession()
            authenticated = false
            tableView.reloadData()
        default:
            let alert = UIAlertController(
                title: "مسح الكل؟",
                message: "ترجع كل المحادثات المخفية للقائمة وينلغي قفل المقفلة.",
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
            alert.addAction(UIAlertAction(title: "مسح", style: .destructive) { [weak self] _ in
                guard let self else { return }
                RafGramWave2.clearAll(accountPeerId: self.accountPeerId)
                self.sets = RafGramWave2.PrivacySets()
                self.tableView.reloadData()
            })
            present(alert, animated: true)
        }
    }
}
