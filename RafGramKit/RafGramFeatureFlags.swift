// RafGram — feature switches (foundation skeleton, not yet wired into the
// upstream Settings UI). Every risky feature defaults to OFF and requires
// an explicit per-account opt-in with a plain warning.

import Foundation

public struct RafGramFeatureFlags: Codable, Equatable {
    // Wave 1 — connection and safe power
    public var proxyAutoFailover: Bool = true
    public var connectionDiagnostics: Bool = true
    public var unlimitedAccounts: Bool = false
    public var hideStories: Bool = false
    public var callConfirmation: Bool = false

    // Wave 2 — ghost / deleted / view-once (Telegram API Terms §1.4 risk)
    public var ghostRead: Bool = false
    public var ghostTyping: Bool = false
    public var ghostOnline: Bool = false
    public var ghostStories: Bool = false
    public var keepDeleted: Bool = false
    public var keepEdited: Bool = false
    public var saveViewOnce: Bool = false
    public var saveRestricted: Bool = false
    public var hideSponsored: Bool = false

    // Wave 3 — content and control
    public var hiddenChats: Bool = false
    public var keywordFilters: Bool = false
    public var downloadManager: Bool = false

    // Wave 4 — distinction (opt-in, user's own keys)
    public var iraqiAI: Bool = false
    public var superSearch: Bool = false
    public var encryptedDriveSave: Bool = false

    public init() {}

    /// Features that must show the Terms/risk warning before first enable.
    public static let riskyKeys: Set<String> = [
        "ghostRead", "ghostTyping", "ghostOnline", "ghostStories",
        "keepDeleted", "keepEdited", "saveViewOnce", "saveRestricted",
        "hideSponsored",
    ]
}
