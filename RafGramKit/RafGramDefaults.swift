// RafGram — one defaults container + main-thread notifications (CR-20/26).
import Foundation

public enum RafGramDefaults {
    /// Single container for every RafGram module. App Group suite when the
    /// signer preserves it, otherwise standard. Legacy standard keys are
    /// migrated once so unifying containers never resets user settings.
    public static let shared: UserDefaults = {
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.me.devrafi.rafgram") != nil,
              let suite = UserDefaults(suiteName: "group.me.devrafi.rafgram") else {
            return .standard
        }
        if !suite.bool(forKey: "rafgram.defaultsMigrated.v1") {
            for (key, value) in UserDefaults.standard.dictionaryRepresentation()
            where key.hasPrefix("rafgram.") && suite.object(forKey: key) == nil {
                suite.set(value, forKey: key)
            }
            suite.set(true, forKey: "rafgram.defaultsMigrated.v1")
        }
        return suite
    }()
}

public enum RafGramNotify {
    /// UIKit observers must never be called from Postbox/background queues.
    public static func post(_ name: Notification.Name) {
        if Thread.isMainThread {
            NotificationCenter.default.post(name: name, object: nil)
        } else {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: name, object: nil)
            }
        }
    }
}
