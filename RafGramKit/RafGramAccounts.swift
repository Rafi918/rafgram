import Foundation

/// One signed-in account as the all-accounts screen shows it.
public struct RafGramAccountRow: Equatable {
    public var recordId: Int64
    public var title: String
    public var username: String
    public var phone: String
    public var initials: String
    public var unread: Int32
    public var isPrimary: Bool
    public var sleeping: Bool

    public init(recordId: Int64, title: String, username: String, phone: String = "", initials: String = "", unread: Int32, isPrimary: Bool, sleeping: Bool) {
        self.recordId = recordId
        self.title = title
        self.username = username
        self.phone = phone
        self.initials = initials
        self.unread = unread
        self.isPrimary = isPrimary
        self.sleeping = sleeping
    }
}

/// Host wiring for the account switcher. RafGramKit stays free of
/// AccountContext; the settings patch fills these closures.
public enum RafGramAccountsBridge {
    public static var list: (() -> [RafGramAccountRow])?
    public static var switchTo: ((Int64) -> Void)?
    public static var setSleeping: ((Int64, Bool) -> Void)?
    public static var refresh: ((@escaping () -> Void) -> Void)?
    /// Opens Telegram's own add-account flow, which already offers QR login.
    public static var beginQRLogin: (() -> Void)?
    /// Wakes every sleeping account so an incoming call can ring.
    public static var wakeSleepingForCall: (() -> Void)?
    /// Re-applies the sleeping set (startup, account changes, and after
    /// a call wake window ends). The primary account is never slept.
    public static var enforceSleeping: (() -> Void)?
    /// While in the future, sleeping accounts stay connected for a call.
    public static var callWakeUntil: Date?
    /// Loads a cached profile photo. The host fills this from Telegram media.
    public static var loadAvatar: ((Int64, @escaping (Data?) -> Void) -> Void)?
    public static var snapshot: [RafGramAccountRow] = []

    private static let sleepKey = "rafgram.accounts.sleeping"

    public static func sleepingIds() -> Set<Int64> {
        let raw = RafGramDefaults.shared.array(forKey: sleepKey) as? [NSNumber] ?? []
        return Set(raw.map { $0.int64Value })
    }

    public static func setSleepingLocal(_ id: Int64, _ sleeping: Bool) {
        var ids = sleepingIds()
        if sleeping { ids.insert(id) } else { ids.remove(id) }
        RafGramDefaults.shared.set(ids.map { NSNumber(value: $0) }, forKey: sleepKey)
    }

    /// At most 5 accounts stay marked awake, matching the public
    /// multi-account behavior. The primary account is never put to sleep.
    public static func awakeCount(rows: [RafGramAccountRow]) -> Int {
        rows.filter { !$0.sleeping }.count
    }
}
