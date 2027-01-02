// RafGram — client-side translation. Default engine is Apple on-device
// Translation (iOS 18+). Optional cloud uses the user's own key and never
// runs for secret chats. Telegram Premium translation is left untouched.

import Foundation
import NaturalLanguage
import Security
import CryptoKit

public enum RafGramTranslateEngine: String {
    case device, cloud
}

public struct RafGramTranslatePrefs: Codable, Equatable {
    public var targetLang: String = "ar"
    public var engine: String = RafGramTranslateEngine.device.rawValue
    public var iraqiStyle: Bool = false
    public var skipLanguages: [String] = ["ar"]
    public var outgoingPreview: Bool = false
    public init() {}
}

public enum RafGramTranslate {
    public static let supportedTargets = ["ar", "en", "fa", "tr", "ku"]
    /// Apple on-device Translation language availability is decided at
    /// runtime. Kurdish (`ku`) is often missing from the on-device packs;
    /// Arabic, English, Persian, and Turkish are the usual pairs.
    public static let oftenUnsupportedOnDevice: Set<String> = ["ku"]

    private static let lock = NSLock()
    private static var memory: [String: String] = [:]
    public static var localTranslator: (([String], String, String, @escaping ([String]?) -> Void) -> Void)?
    public static var allowsTelegramServerFallback = false

    /// Cached prefs: prefs() is the default argument of shouldTranslate
    /// and runs per message/chat-open, so it must not JSON-decode from
    /// UserDefaults every call. setPrefs is the only writer.
    private static var cachedPrefs: RafGramTranslatePrefs?

    public static func prefs() -> RafGramTranslatePrefs {
        lock.lock()
        if let cachedPrefs {
            lock.unlock()
            return cachedPrefs
        }
        lock.unlock()
        let decoded: RafGramTranslatePrefs
        if let data = RafGramDefaults.shared.data(forKey: "rafgram.translate.prefs"),
           let value = try? JSONDecoder().decode(RafGramTranslatePrefs.self, from: data) {
            decoded = value
        } else {
            decoded = RafGramTranslatePrefs()
        }
        lock.lock(); cachedPrefs = decoded; lock.unlock()
        return decoded
    }

    public static func setPrefs(_ prefs: RafGramTranslatePrefs) {
        lock.lock(); cachedPrefs = prefs; lock.unlock()
        if let data = try? JSONEncoder().encode(prefs) {
            RafGramDefaults.shared.set(data, forKey: "rafgram.translate.prefs")
        }
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    public static func detect(_ text: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(text.prefix(280)))
        return recognizer.dominantLanguage?.rawValue
    }

    public static func shouldTranslate(_ text: String, prefs: RafGramTranslatePrefs = prefs()) -> Bool {
        guard text.rangeOfCharacter(from: .letters) != nil else { return false }
        guard let lang = detect(text) else { return true }
        if lang == prefs.targetLang { return false }
        return !prefs.skipLanguages.contains(lang)
    }

    public static func chatEnabled(peerId: Int64, accountPeerId: Int64) -> Bool {
        RafGramDefaults.shared.bool(forKey: "rafgram.\(accountPeerId).translateChat.\(peerId)")
    }

    /// Non-secret chats may show the native translation bar when the
    /// detected language is not the target. Premium is not required:
    /// RafGram translates on device. Secret chats never offer this.
    public static func shouldOfferChatBar(isSecretChat: Bool, fromLang: String, targetLang: String) -> Bool {
        if isSecretChat { return false }
        if fromLang.isEmpty { return false }
        return fromLang != targetLang
    }

    /// Per-message Translate is offered for text with letters whose
    /// language is not the target. A failed detection still offers it.
    public static func shouldOfferMessageTranslate(text: String, detectedLang: String?, targetLang: String, isSecretChat: Bool) -> Bool {
        if isSecretChat { return false }
        guard text.rangeOfCharacter(from: .letters) != nil else { return false }
        guard let detectedLang else { return true }
        return detectedLang != targetLang
    }

    public static func setChatEnabled(_ on: Bool, peerId: Int64, accountPeerId: Int64) {
        RafGramDefaults.shared.set(on, forKey: "rafgram.\(accountPeerId).translateChat.\(peerId)")
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    public static func enabledChats(accountPeerId: Int64) -> [Int64] {
        let prefix = "rafgram.\(accountPeerId).translateChat."
        return RafGramDefaults.shared.dictionaryRepresentation().compactMap { key, value in
            guard key.hasPrefix(prefix), (value as? Bool) == true else { return nil }
            return Int64(key.dropFirst(prefix.count))
        }.sorted()
    }

    public static func cloudAllowed(peerId: Int64, accountPeerId: Int64, isSecretChat: Bool) -> Bool {
        if isSecretChat { return false }
        return prefs().engine == RafGramTranslateEngine.cloud.rawValue
            && RafGramDefaults.shared.bool(forKey: "rafgram.\(accountPeerId).translateCloud.\(peerId)")
            && cloudKey() != nil
    }

    public static func setCloudAllowed(_ on: Bool, peerId: Int64, accountPeerId: Int64) {
        RafGramDefaults.shared.set(on, forKey: "rafgram.\(accountPeerId).translateCloud.\(peerId)")
    }

    public static func cacheKey(text: String, from: String, to: String, iraqi: Bool) -> String {
        let raw = "\(from)|\(to)|\(iraqi ? 1 : 0)|\(text)"
        return SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public static func cached(text: String, from: String, to: String, iraqi: Bool) -> String? {
        let key = cacheKey(text: text, from: from, to: to, iraqi: iraqi)
        lock.lock(); let hit = memory[key]; lock.unlock()
        if let hit { return hit }
        guard let sealed = try? Data(contentsOf: cacheURL(key)),
              let opened = open(sealed) else { return nil }
        let value = String(data: opened, encoding: .utf8)
        if let value {
            lock.lock()
            if memory.count >= 1000, memory[key] == nil { memory.removeAll() }
            memory[key] = value
            lock.unlock()
        }
        return value
    }

    public static func store(text: String, translated: String, from: String, to: String, iraqi: Bool) {
        let key = cacheKey(text: text, from: from, to: to, iraqi: iraqi)
        lock.lock()
        // Bound memory: the on-disk cache still holds evicted entries.
        if memory.count >= 1000, memory[key] == nil { memory.removeAll() }
        memory[key] = translated
        lock.unlock()
        if let sealed = seal(Data(translated.utf8)) {
            try? sealed.write(to: cacheURL(key), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// Translates a batch off the caller. Completion is not promised on main.
    public static func translate(texts: [String], from: String?, to: String, iraqi: Bool, allowCloud: Bool, completion: @escaping ([String]?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var output = Array(repeating: "", count: texts.count)
            var missing: [(Int, String)] = []
            for (i, text) in texts.enumerated() {
                let source = from ?? detect(text) ?? "en"
                if let hit = cached(text: text, from: source, to: to, iraqi: iraqi) {
                    output[i] = hit
                } else {
                    missing.append((i, text))
                }
            }
            guard !missing.isEmpty else { completion(output); return }
            let payload = missing.map(\.1)
            let source = from ?? detect(payload.first ?? "") ?? "en"
            let finish: ([String]?) -> Void = { translated in
                guard let translated, translated.count == missing.count else { completion(nil); return }
                for (offset, pair) in missing.enumerated() {
                    output[pair.0] = translated[offset]
                    store(text: pair.1, translated: translated[offset], from: source, to: to, iraqi: iraqi)
                }
                completion(output)
            }
            if allowCloud, let key = cloudKey() {
                cloudTranslate(texts: payload, to: to, iraqi: iraqi, apiKey: key, completion: finish)
            } else if let localTranslator {
                localTranslator(payload, source, to, finish)
            } else {
                completion(nil)
            }
        }
    }

    // MARK: - Cloud key (Keychain, opt-in)

    private static let keyTag = "me.devrafi.rafgram.translate.cloudKey"

    public static func cloudKey() -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: keyTag,
                                    kSecReturnData as String: true]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public static func setCloudKey(_ key: String) -> Bool {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: keyTag]
        SecItemDelete(query as CFDictionary)
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        var add = query
        add[kSecValueData as String] = Data(trimmed.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }

    public static func cloudEndpoint() -> String {
        RafGramDefaults.shared.string(forKey: "rafgram.translate.cloudEndpoint")
            ?? "https://api.openai.com/v1/chat/completions"
    }

    public static func setCloudEndpoint(_ value: String) {
        RafGramDefaults.shared.set(value, forKey: "rafgram.translate.cloudEndpoint")
    }

    private static func cloudTranslate(texts: [String], to: String, iraqi: Bool, apiKey: String, completion: @escaping ([String]?) -> Void) {
        guard let url = URL(string: cloudEndpoint()) else { completion(nil); return }
        let style = iraqi && to == "ar" ? "Translate into natural Iraqi Arabic." : "Translate into \(to)."
        let joined = texts.enumerated().map { "[\($0.offset)] \($0.element)" }.joined(separator: "\n")
        let body: [String: Any] = [
            "model": "gpt-4o-mini",
            "messages": [
                ["role": "system", "content": style + " Return only the numbered lines."],
                ["role": "user", "content": joined],
            ],
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any],
                  let content = message["content"] as? String else {
                completion(nil)
                return
            }
            var lines = Array(repeating: "", count: texts.count)
            for line in content.split(separator: "\n") {
                let raw = String(line)
                guard raw.hasPrefix("["), let close = raw.firstIndex(of: "]"),
                      let idx = Int(raw[raw.index(after: raw.startIndex)..<close]),
                      lines.indices.contains(idx) else { continue }
                lines[idx] = raw[raw.index(after: close)...].trimmingCharacters(in: .whitespaces)
            }
            completion(lines.contains(where: \.isEmpty) ? nil : lines)
        }.resume()
    }

    // MARK: - Encrypted cache

    private static func cacheDir() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("RafGramTranslate", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        var mutable = dir; try? mutable.setResourceValues(values)
        return dir
    }

    private static func cacheURL(_ key: String) -> URL {
        cacheDir().appendingPathComponent(key)
    }

    private static func cacheKeyData() -> SymmetricKey? {
        let tag = "me.devrafi.rafgram.translate.cache"
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: tag,
                                    kSecReturnData as String: true]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        guard status == errSecItemNotFound else { return nil }
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        let add: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                  kSecAttrAccount as String: tag,
                                  kSecValueData as String: raw,
                                  kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { return nil }
        return key
    }

    private static func seal(_ data: Data) -> Data? {
        guard let key = cacheKeyData() else { return nil }
        return try? AES.GCM.seal(data, using: key).combined
    }

    private static func open(_ data: Data) -> Data? {
        guard let key = cacheKeyData(), let box = try? AES.GCM.SealedBox(combined: data) else { return nil }
        return try? AES.GCM.open(box, using: key)
    }
}
