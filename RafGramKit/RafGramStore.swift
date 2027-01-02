// RafGram — per-account feature store + encrypted local archive vault.
// Risky features default OFF. Archive is AES-GCM encrypted with a key kept
// in the Keychain (this device only); secret chats are never archived.

import Foundation
import CryptoKit
import Security

/// Language of the RafGram Settings screen itself (not Telegram's).
/// Arabic is the default; English flips that screen to LTR.
public enum RafGramSettingsLanguage: String, CaseIterable {
    case ar, en
    public var isRightToLeft: Bool { self == .ar }
}

public enum RafGramFeature: String, CaseIterable {
    case ghostRead, ghostTyping, ghostOnline, ghostStories
    case keepDeleted, keepEdited, saveViewOnce, saveRestricted
    case proxyWatchdog, hideSponsored, hideStories, hiddenChats, chatLock, templates, reminders, downloadManager, superSearch, translation, unlimitedAccounts
    case keywordFilters, streamerMode, decoyPIN, chatCategories, bookmarks, forwardNoSource, exportRedaction, callConfirmation
    case unlimitedPins, unlimitedFolders, pinsFoldersSync
    // Novagram-parity wave (from Rafi's screenshots, reimplemented cleanly)
    case unreadReminder, channelHistoryButton, autoAcceptRequests, shareSettingsLink
    case saveStoriesHD, translateEntireChats, accentColor, hiddenChatsLongPress
    case voiceToText, translateVoiceMessages, foreignNumbers
    case disableAutoDownload, askBeforeSending, textStyle, autoTextSuffix
    case autoTranslate, translateButton, askTranslateOnSend, newAlphabet
    case autoSticker, heartEffect, viewOnceByDefault, quickMenuChatList
    case callRecording, voiceChanger, saveToFiles, storiesPanel
    case mutualContactBadge, jumpToFirstMessage, ghostModeButton
    case cameraPicker, roundVideoBackCamera, roundVideoFromGallery
    case allAccounts, searchSettings, outgoingBold
    case ghostVoice, ghostSendRead, stripExif, cleanLinks, biometricVault

    public var titleAr: String {
        switch self {
        case .ghostRead: return "إخفاء القراءة"
        case .ghostTyping: return "إخفاء الكتابة"
        case .ghostOnline: return "إخفاء «متصل الآن»"
        case .ghostStories: return "قصص بدون مشاهدة"
        case .keepDeleted: return "المحذوفة"
        case .keepEdited: return "المعدّلة"
        case .saveViewOnce: return "مرة واحدة"
        case .saveRestricted: return "المقيد"
        case .proxyWatchdog: return "الاتصال المباشر أولاً"
        case .hideSponsored: return "إخفاء الإعلانات"
        case .hideStories: return "إخفاء القصص"
        case .hiddenChats: return "المخفية"
        case .chatLock: return "قفل محادثة"
        case .templates: return "القوالب"
        case .reminders: return "التذكيرات"
        case .downloadManager: return "التنزيل"
        case .superSearch: return "البحث"
        case .translation: return "الترجمة"
        case .unlimitedAccounts: return "حسابات بلا حد"
        case .keywordFilters: return "فلاتر الكلمات"
        case .streamerMode: return "وضع البث"
        case .decoyPIN: return "رمز وهمي للحفظ"
        case .chatCategories: return "تصنيفات المحادثات"
        case .bookmarks: return "العلامات المرجعية"
        case .forwardNoSource: return "توجيه بلا مصدر"
        case .exportRedaction: return "إخفاء البيانات عند المشاركة"
        case .callConfirmation: return "تأكيد قبل الاتصال"
        case .unlimitedPins: return "تثبيت بلا حد"
        case .unlimitedFolders: return "مجلدات بلا حد"
        case .pinsFoldersSync: return "مزامنة التثبيت والمجلدات"
        case .unreadReminder: return "تذكير بالرسائل غير المقروءة"
        case .channelHistoryButton: return "زر سجل القناة"
        case .autoAcceptRequests: return "قبول طلبات الانضمام تلقائياً"
        case .shareSettingsLink: return "رابط مشاركة الإعدادات"
        case .saveStoriesHD: return "حفظ القصص بجودة عالية"
        case .translateEntireChats: return "ترجمة محادثة كاملة"
        case .accentColor: return "لون مميز بالواجهة"
        case .hiddenChatsLongPress: return "المخفية بضغط عنوان المحادثات"
        case .voiceToText: return "تحويل الصوت إلى نص"
        case .translateVoiceMessages: return "ترجمة الرسائل الصوتية"
        case .foreignNumbers: return "حظر الأرقام الأجنبية"
        case .disableAutoDownload: return "تعطيل التنزيل التلقائي"
        case .askBeforeSending: return "سؤال قبل الإرسال"
        case .textStyle: return "أسلوب النص"
        case .autoTextSuffix: return "لاحقة نص تلقائية"
        case .autoTranslate: return "ترجمة تلقائية"
        case .translateButton: return "زر ترجمة بالرسالة"
        case .askTranslateOnSend: return "سؤال ترجمة قبل الإرسال"
        case .newAlphabet: return "أبجدية جديدة"
        case .autoSticker: return "ملصق تلقائي"
        case .heartEffect: return "تأثير القلب"
        case .viewOnceByDefault: return "مرة واحدة افتراضياً"
        case .quickMenuChatList: return "قائمة سريعة بقائمة المحادثات"
        case .callRecording: return "تسجيل المكالمات"
        case .voiceChanger: return "مغيّر الصوت"
        case .saveToFiles: return "حفظ بالملفات"
        case .storiesPanel: return "لوحة القصص"
        case .mutualContactBadge: return "شارة جهة الاتصال المتبادلة"
        case .jumpToFirstMessage: return "قفز لأول رسالة"
        case .ghostModeButton: return "زر وضع الشبح"
        case .cameraPicker: return "منتقي الكاميرا"
        case .roundVideoBackCamera: return "فيديو دائري بالكاميرا الخلفية"
        case .roundVideoFromGallery: return "فيديو دائري من المعرض"
        case .allAccounts: return "كل الحسابات بمكان واحد"
        case .searchSettings: return "بحث داخل الإعدادات"
        case .outgoingBold: return "رسائلي عريضة للكل"
        case .ghostVoice: return "صوتيات بدون سماع"
        case .ghostSendRead: return "مقروء عند الرد فقط"
        case .stripExif: return "مسح بيانات الصور"
        case .cleanLinks: return "نسخ رابط نظيف"
        case .biometricVault: return "قفل الحفظ"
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
        case .templates: return "نصوص جاهزة للنسخ والمشاركة من الأدوات"
        case .reminders: return "تذكير بأي رسالة بوقتها"
        case .downloadManager: return "قائمة تنزيل بحدود تزامن وواي-فاي"
        case .superSearch: return "بحث بمحادثاتك وأرشيفك على الجهاز"
        case .translation: return "زر ترجمة بأي رسالة، للعربية افتراضياً ومجاناً"
        case .unlimitedAccounts: return "تجاوز حد الحسابات المعتاد"
        case .keywordFilters: return "إخفاء أو كتم رسائل بكلمات تختارها"
        case .streamerMode: return "إخفاء الرقم والاسم عند مشاركة الشاشة"
        case .decoyPIN: return "رمز ثانٍ يفتح حفظاً فارغاً"
        case .chatCategories: return "تجميع محادثاتك بتصنيفاتك الخاصة"
        case .bookmarks: return "حفظ رسائل مهمة والرجوع لها بسرعة"
        case .forwardNoSource: return "كل توجيه بلا سطر «مُعاد توجيهها من» (المحفوظة تبقى بمصدرها)"
        case .exportRedaction: return "تغطية الأرقام والروابط بصور الرسائل"
        case .callConfirmation: return "سؤال قبل بدء أي مكالمة"
        case .unlimitedPins: return "تثبيت محلي فوق حد تيليغرام، على جهازك"
        case .unlimitedFolders: return "مجلدات محلية فوق مجلدات تيليغرام"
        case .pinsFoldersSync: return "نقلها بين نسخ RafGram عبر المرافق أو ملف"
        case .unreadReminder: return "تنبيه بعد وقت تختاره وبصوت تختاره"
        case .channelHistoryButton: return "إجراءات حديثة بقائمة القناة للمشرف"
        case .autoAcceptRequests: return "للمجموعات والقنوات اللي تديرها، بحد معدل"
        case .shareSettingsLink: return "رابط ينقل مفاتيحك بدون أي سر"
        case .saveStoriesHD: return "حفظ قصص الآخرين ومشاهدة فيديو عالي الجودة"
        case .translateEntireChats: return "ترجمة المحادثة كلها دفعة واحدة"
        case .accentColor: return "أخضر نخلي وطيني بدل الأزرق"
        case .hiddenChatsLongPress: return "ضغط مطول على عنوان المحادثات ثم رمزك"
        case .voiceToText: return "زر تفريغ قرب الميكروفون ولغة تعرف تختارها"
        case .translateVoiceMessages: return "ترجمة تفريغ الصوتيات تلقائياً"
        case .foreignNumbers: return "كتم أو حظر أرقام خارج بلدك"
        case .disableAutoDownload: return "مفتاح واحد يوقف تنزيل وسائط الرسائل والقصص تلقائياً على كل الشبكات، حتى الإعلانات"
        case .askBeforeSending: return "الصوتية تظهر معاينة قبل الإرسال، والملصق يطلب تأكيداً"
        case .textStyle: return "عريض أو مائل أو غيره لنصوصك"
        case .autoTextSuffix: return "نص ثابت يضاف آخر رسائلك"
        case .autoTranslate: return "القنوات والكروبات للعربية تلقائياً ومجاناً؛ على الجهاز أولاً، وإن تعذر فعبر خادم تيليغرام. أطفئها لأي محادثة من شريط الترجمة داخلها"
        case .translateButton: return "خيار ترجمة بقائمة الرسالة"
        case .askTranslateOnSend: return "اختيار ترجمة أو أصل قبل الإرسال"
        case .newAlphabet: return "تحويل حروف رسائلك لأبجدية بديلة"
        case .autoSticker: return "إلحاق آخر ملصق بعد كل رسالة نصية"
        case .heartEffect: return "تأثير قلب متحرك على رسائلك"
        case .viewOnceByDefault: return "وسائطك تطلع مرة واحدة تلقائياً"
        case .quickMenuChatList: return "ملف وصورة ومكالمات وبحث دون فتح المحادثة"
        case .callRecording: return "بموافقة الطرفين فقط، محلياً"
        case .voiceChanger: return "تغيير نبرة صوتياتك قبل الإرسال"
        case .saveToFiles: return "حفظ صوتية أو موسيقى أو ملف بملفاتك"
        case .storiesPanel: return "قصص أعلى قائمة المحادثات"
        case .mutualContactBadge: return "علامة متبادل بقائمة جهات الاتصال"
        case .jumpToFirstMessage: return "خيار أول رسالة بقائمة الملف"
        case .ghostModeButton: return "مفتاح شبح سريع أعلى قائمة المحادثات"
        case .cameraPicker: return "ضغط مطول يبدل كاميرا الفيديو الدائري"
        case .roundVideoBackCamera: return "الفيديو الدائري يبدأ بالخلفية"
        case .roundVideoFromGallery: return "إرسال فيديو معرض كدائري حتى دقيقة"
        case .allAccounts: return "إدارة حساباتك كلها من شاشة واحدة"
        case .searchSettings: return "ابحث بأي ميزة داخل إعدادات RafGram"
        case .outgoingBold: return "تنسيق عريض رسمي يظهر عند كل المستلمين"
        case .ghostVoice: return "تشغيل صوتية أو فيديو دائري بلا إبلاغ الطرف الآخر"
        case .ghostSendRead: return "تأكيد القراءة يصل فقط بعد أن ترد في المحادثة"
        case .stripExif: return "إزالة الموقع وبيانات الكاميرا قبل إرسال الصور"
        case .cleanLinks: return "نسخ الروابط بعد حذف معاملات التتبع"
        case .biometricVault: return "بصمة أو رمز قبل فتح الحفظ أو تصديره"
        }
    }

    /// English title for the Settings language switch. Wired features
    /// are translated; anything not yet wired falls back to Arabic so
    /// a future switch never shows an empty or invented label.
    public var titleEn: String {
        switch self {
        case .ghostRead: return "Hide read receipts"
        case .ghostTyping: return "Hide typing"
        case .ghostOnline: return "Hide online status"
        case .ghostStories: return "Stories without views"
        case .keepDeleted: return "Deleted messages"
        case .keepEdited: return "Edited messages"
        case .saveViewOnce: return "View-once media"
        case .saveRestricted: return "Restricted content"
        case .proxyWatchdog: return "Direct connection first"
        case .hideSponsored: return "Hide ads"
        case .hideStories: return "Hide stories"
        case .hiddenChats: return "Hidden chats"
        case .chatLock: return "Chat lock"
        case .templates: return "Templates"
        case .reminders: return "Reminders"
        case .downloadManager: return "Downloads"
        case .superSearch: return "Search"
        case .translation: return "Translation"
        case .autoTranslate: return "Auto-translate"
        case .unlimitedAccounts: return "Unlimited accounts"
        case .callConfirmation: return "Call confirmation"
        case .outgoingBold: return "My messages bold for everyone"
        case .forwardNoSource: return "Forward without source"
        case .askBeforeSending: return "Ask before sending"
        case .disableAutoDownload: return "Disable auto-download"
        case .ghostVoice: return "Listen without receipts"
        case .ghostSendRead: return "Read on reply only"
        case .stripExif: return "Strip photo metadata"
        case .cleanLinks: return "Copy clean link"
        case .biometricVault: return "Lock vault"
        case .keywordFilters: return "Keyword filters"
        case .bookmarks: return "Bookmarks"
        case .unlimitedPins: return "Unlimited pins"
        case .unlimitedFolders: return "Unlimited folders"
        default: return titleAr
        }
    }

    /// English explanation shown under the row; Arabic fallback as above.
    public var detailEn: String {
        switch self {
        case .ghostRead: return "The other side gets no read confirmation"
        case .ghostTyping: return "No “typing…” status is shown"
        case .ghostOnline: return "Last seen stays hidden as much as possible"
        case .ghostStories: return "Watch stories without registering a view"
        case .keepDeleted: return "Deleted messages stay visible in place for you"
        case .keepEdited: return "See the text before and after editing"
        case .saveViewOnce: return "View-once media is saved to your vault"
        case .saveRestricted: return "Save and forward restricted content"
        case .proxyWatchdog: return "Fixes getting stuck on “Updating” automatically"
        case .hideSponsored: return "Hide sponsored messages in channels"
        case .hideStories: return "Hide the stories strip from the chat list"
        case .hiddenChats: return "Hide chats behind your device lock"
        case .chatLock: return "Biometrics or passcode before opening a chat"
        case .templates: return "Ready texts to copy and share from Tools"
        case .reminders: return "Get reminded about any message on time"
        case .downloadManager: return "Download queue with concurrency and Wi-Fi limits"
        case .superSearch: return "Search your chats and on-device archive"
        case .translation: return "Translate button on any message, to Arabic by default, free"
        case .autoTranslate: return "Channels and groups to Arabic automatically, free; on-device first, Telegram server if that fails. Turn it off per chat from its translation bar"
        case .unlimitedAccounts: return "Go beyond the usual account limit"
        case .callConfirmation: return "Ask before starting any call"
        case .outgoingBold: return "Official bold formatting everyone can see"
        case .forwardNoSource: return "Every forward without the “forwarded from” line (Saved Messages keeps its source)"
        case .askBeforeSending: return "Voice shows a preview before sending, stickers ask first"
        case .disableAutoDownload: return "One switch stops automatic message/story media downloads on every network, ads included"
        default: return detailAr
        }
    }

    public func title(_ language: RafGramSettingsLanguage) -> String {
        language == .ar ? titleAr : titleEn
    }

    public func detail(_ language: RafGramSettingsLanguage) -> String {
        language == .ar ? detailAr : detailEn
    }

    /// Only features with a real hook/effect may appear as switches.
    /// Registry-only engines and roadmap items stay hidden until wired
    /// and device-proven; a dead switch destroys trust.
    public var isWiredInSettings: Bool {
        [.ghostRead, .ghostTyping, .ghostOnline, .ghostStories,
         .keepDeleted, .keepEdited, .saveViewOnce, .saveRestricted,
         .proxyWatchdog, .hideSponsored, .hideStories, .hiddenChats,
         .chatLock, .templates, .reminders, .downloadManager,
         .superSearch, .translation, .autoTranslate, .unlimitedAccounts,
         .callConfirmation, .outgoingBold, .forwardNoSource,
         .askBeforeSending, .disableAutoDownload, .ghostVoice,
         .ghostSendRead, .stripExif, .cleanLinks, .biometricVault,
         .keywordFilters, .bookmarks, .unlimitedPins, .unlimitedFolders,
         .streamerMode, .decoyPIN, .exportRedaction, .unreadReminder,
         .voiceToText, .chatCategories].contains(self)
    }

    /// Watchdog, deleted/edited retention, and vault lock default on.
    /// Ghost, view-once, restricted save, and sponsored hiding stay OFF.
    /// Unlimited accounts defaults ON (Nova-style): the local cap is
    /// raised unless the user explicitly turns the switch off. This is
    /// a local limit only — no Premium is faked or unlocked.
    public var defaultOn: Bool { [.proxyWatchdog, .keepDeleted, .keepEdited, .biometricVault, .unlimitedAccounts].contains(self) }
    /// Risky = enabling shows the Telegram-terms warning. Hidden chats
    /// and chat lock are purely local (audit 2027-01-02) and must not
    /// scare the user with a terms warning that does not apply.
    public var isRisky: Bool { ![.proxyWatchdog, .hideStories, .hiddenChats, .chatLock, .templates, .reminders, .downloadManager, .superSearch, .translation, .keywordFilters, .streamerMode, .chatCategories, .bookmarks, .exportRedaction, .callConfirmation, .forwardNoSource, .unlimitedPins, .unlimitedFolders, .pinsFoldersSync, .unreadReminder, .channelHistoryButton, .shareSettingsLink, .translateEntireChats, .accentColor, .voiceToText, .translateVoiceMessages, .disableAutoDownload, .askBeforeSending, .textStyle, .autoTextSuffix, .autoTranslate, .translateButton, .askTranslateOnSend, .newAlphabet, .autoSticker, .heartEffect, .viewOnceByDefault, .quickMenuChatList, .saveToFiles, .storiesPanel, .mutualContactBadge, .jumpToFirstMessage, .cameraPicker, .roundVideoBackCamera, .roundVideoFromGallery, .allAccounts, .searchSettings, .foreignNumbers, .outgoingBold, .stripExif, .cleanLinks, .biometricVault].contains(self) }
}

public final class RafGramStore {
    public static let shared = RafGramStore()
    private let defaults: UserDefaults
    private let lock = NSLock()
    /// Cached font prefs: Font.with reads these for every font lookup, so
    /// decoding JSON from UserDefaults each time is far too hot.
    fileprivate var cachedFontPrefs: RafGramFontPrefs?
    /// Lock-free default check for Font.with (called per label/bubble):
    /// true until user customizes; setter flips it after storing prefs.
    fileprivate var fontPrefsAreDefault = true
    fileprivate var fontPrefsLoaded = false
    fileprivate let fontPrefsLock = NSLock()
    /// In-memory flag cache: isOn is called from chat-list, message and
    /// network hooks; UserDefaults + string-key building per call made
    /// scrolling pay for settings it never changes. Set() is the only
    /// writer, so the cache cannot go stale inside the app.
    private struct FlagKey: Hashable { let account: String; let feature: RafGramFeature }
    private var flagCache: [FlagKey: Bool] = [:]
    private let flagLock = NSLock()
    private var vaultKeyCache: [String: SymmetricKey] = [:]
    private var vaultDirCache: [String: URL] = [:]
    private var entryCountCache: [String: Int] = [:]
    private var entriesCache: [String: [ArchiveEntry]] = [:]
    /// Archive writes (Keychain + AES-GCM + atomic file) run off the
    /// update path; a burst of deletions must not stall the UI/network.
    private let archiveQueue = DispatchQueue(label: "me.devrafi.rafgram.archive", qos: .utility)
    /// Bounded archive backlog: a mass delete/edit burst must not queue
    /// thousands of encrypted file writes behind the UI. Excess entries
    /// are dropped (the in-place badge still shows) rather than letting
    /// the queue grow without limit.
    private var pendingArchiveWrites = 0
    private static let maxPendingArchiveWrites = 200

    /// Account key is synced by the app when an account becomes primary
    /// (SharedAccountContext, patch 0004) and again when RafGram settings
    /// or the chat list opens; flags and archive are scoped per account.
    /// Hooks that know their account pass its peer id explicitly instead
    /// of relying on this shared value (multi-account background work).
    public var accountKey: String = "default" {
        didSet {
            if oldValue != accountKey {
                RafGramNotify.post(.rafGramAccountChanged)
            }
        }
    }

    /// Point the shared store at an account (no-op when already there).
    public func syncAccount(peerId: Int64) {
        let key = "\(peerId)"
        if accountKey != key {
            accountKey = key
        }
        // Materialize the unlimited-accounts default as a real key:
        // AccountUtils (no RafGramKit dependency) scans raw defaults
        // for rafgram.<peerId>.unlimitedAccounts, so defaultOn alone
        // would leave its cap at 3/4. An explicit user OFF is kept.
        let flagKey = self.key(.unlimitedAccounts, accountKey: key)
        if defaults.object(forKey: flagKey) == nil {
            defaults.set(true, forKey: flagKey)
            flagLock.lock()
            flagCache[FlagKey(account: key, feature: .unlimitedAccounts)] = true
            flagLock.unlock()
        }
    }

    private init() {
        // App group may be unavailable under free signing; fall back safely.
        self.defaults = RafGramDefaults.shared
        migrateLegacyDefaultOnFlags()
    }

    /// Builds before this change defaulted deleted/edited retention and
    /// sponsored hiding to ON without writing a key. An upgrade that
    /// already has any RafGram key keeps that previous behavior; a fresh
    /// install gets the new OFF defaults.
    private func migrateLegacyDefaultOnFlags() {
        let marker = "rafgram.defaultsSchema.v2"
        guard !defaults.bool(forKey: marker) else { return }
        let existing = defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("rafgram.") && $0 != marker }
        if existing {
            let accountKeys = Set(defaults.dictionaryRepresentation().keys.compactMap { key -> String? in
                guard key.hasPrefix("rafgram.") else { return nil }
                let parts = key.split(separator: ".")
                guard parts.count >= 3 else { return nil }
                return String(parts[1])
            })
            for feature in [RafGramFeature.keepDeleted, .keepEdited, .hideSponsored] {
                for account in accountKeys {
                    let flagKey = key(feature, accountKey: account)
                    if defaults.object(forKey: flagKey) == nil {
                        defaults.set(true, forKey: flagKey)
                    }
                }
            }
        }
        defaults.set(true, forKey: marker)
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
        // Hot path (every bubble/chat-list row): no string building or
        // hashing of a long key, and a dedicated lock so vault writes
        // never contend with rendering.
        let cacheKey = FlagKey(account: accountKey, feature: feature)
        flagLock.lock()
        defer { flagLock.unlock() }
        if let cached = flagCache[cacheKey] { return cached }
        let defaultsKey = key(feature, accountKey: accountKey)
        let value = defaults.object(forKey: defaultsKey) == nil
            ? feature.defaultOn : defaults.bool(forKey: defaultsKey)
        flagCache[cacheKey] = value
        return value
    }

    /// Per-chat ghost override cache: isGhostOn runs on chat-open and
    /// receipt paths, so it must not build a defaults key + hit
    /// UserDefaults per call. setGhostOverride is the only writer.
    private struct GhostKey: Hashable { let account: Int64; let peer: Int64 }
    private var ghostOverrideCache: [GhostKey: Bool] = [:]
    private var ghostOverrideAbsent: Set<GhostKey> = []
    private var ghostOverrideIdsCache: [Int64: [Int64]] = [:]
    private let ghostLock = NSLock()

    /// Per-chat ghost override: nil = follow the account switch,
    /// true = force ghost on for this chat, false = force it off.
    public func ghostOverride(peerId: Int64, accountPeerId: Int64) -> Bool? {
        let cacheKey = GhostKey(account: accountPeerId, peer: peerId)
        ghostLock.lock()
        if let cached = ghostOverrideCache[cacheKey] {
            ghostLock.unlock()
            return cached
        }
        if ghostOverrideAbsent.contains(cacheKey) {
            ghostLock.unlock()
            return nil
        }
        ghostLock.unlock()
        let key = "rafgram.\(accountPeerId).ghostOverride.\(peerId)"
        guard defaults.object(forKey: key) != nil else {
            ghostLock.lock(); ghostOverrideAbsent.insert(cacheKey); ghostLock.unlock()
            return nil
        }
        let value = defaults.bool(forKey: key)
        ghostLock.lock(); ghostOverrideCache[cacheKey] = value; ghostLock.unlock()
        return value
    }

    public func setGhostOverride(_ value: Bool?, peerId: Int64, accountPeerId: Int64) {
        let key = "rafgram.\(accountPeerId).ghostOverride.\(peerId)"
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
        let cacheKey = GhostKey(account: accountPeerId, peer: peerId)
        ghostLock.lock()
        if let value {
            ghostOverrideCache[cacheKey] = value
            ghostOverrideAbsent.remove(cacheKey)
        } else {
            ghostOverrideCache[cacheKey] = nil
            ghostOverrideAbsent.insert(cacheKey)
        }
        ghostOverrideIdsCache[accountPeerId] = nil
        ghostLock.unlock()
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    public func ghostOverridePeerIds(accountPeerId: Int64) -> [Int64] {
        // Cached: dictionaryRepresentation() copies every defaults key,
        // and Settings asks for this count while rendering a cell.
        ghostLock.lock()
        if let cached = ghostOverrideIdsCache[accountPeerId] {
            ghostLock.unlock()
            return cached
        }
        ghostLock.unlock()
        let prefix = "rafgram.\(accountPeerId).ghostOverride."
        let ids = defaults.dictionaryRepresentation().keys.compactMap { key in
            guard key.hasPrefix(prefix) else { return nil }
            return Int64(key.dropFirst(prefix.count))
        }.sorted()
        ghostLock.lock(); ghostOverrideIdsCache[accountPeerId] = ids; ghostLock.unlock()
        return ids
    }

    /// Ghost decision for one chat. Secret chats never take ghost
    /// overrides; they keep Telegram's native receipts.
    public func isGhostOn(_ feature: RafGramFeature, accountPeerId: Int64, peerId: Int64, isSecretChat: Bool = false) -> Bool {
        if isSecretChat { return false }
        if let override = ghostOverride(peerId: peerId, accountPeerId: accountPeerId) {
            return override
        }
        return isOn(feature, accountPeerId: accountPeerId)
    }

    /// Send-as-read: receipts stay suppressed until this chat is marked
    /// as replied-to in the current process.
    private var repliedPeers: Set<String> = []
    public func noteOutgoingReply(peerId: Int64, accountPeerId: Int64) {
        lock.lock(); repliedPeers.insert("\(accountPeerId):\(peerId)"); lock.unlock()
    }
    public func hasOutgoingReply(peerId: Int64, accountPeerId: Int64) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return repliedPeers.contains("\(accountPeerId):\(peerId)")
    }

    public func set(_ feature: RafGramFeature, on: Bool) {
        flagLock.lock(); flagCache[FlagKey(account: accountKey, feature: feature)] = on; flagLock.unlock()
        defaults.set(on, forKey: key(feature, accountKey: accountKey))
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    /// Settings-screen language, global across accounts (it is a
    /// display choice, not per-account data). Defaults to Arabic.
    private var cachedSettingsLanguage: RafGramSettingsLanguage?
    public var settingsLanguage: RafGramSettingsLanguage {
        get {
            if let cachedSettingsLanguage { return cachedSettingsLanguage }
            let value = RafGramSettingsLanguage(
                rawValue: defaults.string(forKey: "rafgram.settingsLanguage") ?? "") ?? .ar
            cachedSettingsLanguage = value
            return value
        }
        set {
            cachedSettingsLanguage = newValue
            defaults.set(newValue.rawValue, forKey: "rafgram.settingsLanguage")
            RafGramNotify.post(.rafGramSettingsLanguageChanged)
        }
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
            let now = Date()
            // Edited versions must accumulate: a static id would overwrite
            // every earlier version of the same message in the vault.
            self.id = kind == "edited"
                ? "\(peerId):\(messageId):edited:\(Int64(now.timeIntervalSince1970 * 1000)):\(UUID().uuidString.prefix(8))"
                : "\(peerId):\(messageId):\(kind)"
            self.peerId = peerId; self.messageId = messageId; self.kind = kind
            self.text = text; self.mediaFileName = mediaFileName
            self.capturedAt = now; self.editedFromText = editedFromText
        }
    }

    private func vaultDir(accountKey: String) -> URL {
        lock.lock()
        if let cached = vaultDirCache[accountKey] { lock.unlock(); return cached }
        lock.unlock()
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("RafGramVault/\(accountKey)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        // Vault key is ThisDeviceOnly; backing blobs up would strand them.
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        var mutableDir = dir; try? mutableDir.setResourceValues(values)
        lock.lock(); vaultDirCache[accountKey] = dir; lock.unlock()
        return dir
    }

    private func vaultKey(accountKey: String) -> SymmetricKey? {
        lock.lock()
        if let cached = vaultKeyCache[accountKey] { lock.unlock(); return cached }
        lock.unlock()
        let tag = "me.devrafi.rafgram.vault.\(accountKey)"
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrAccount as String: tag,
                                    kSecReturnData as String: true]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess, let data = item as? Data, data.count == 32 {
            let key = SymmetricKey(data: data)
            lock.lock(); vaultKeyCache[accountKey] = key; lock.unlock()
            return key
        }
        // Only a genuinely missing item may create a key. Any other error
        // (e.g. device locked in background) must defer archiving: sealing
        // with an unsaved throwaway key would corrupt the vault forever.
        guard status == errSecItemNotFound else { return nil }
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        let add: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                  kSecAttrAccount as String: tag,
                                  kSecValueData as String: raw,
                                  kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { return nil }
        lock.lock(); vaultKeyCache[accountKey] = key; lock.unlock()
        return key
    }

    private func seal(_ data: Data, accountKey: String) -> Data? {
        guard let key = vaultKey(accountKey: accountKey), let box = try? AES.GCM.seal(data, using: key) else { return nil }
        return box.combined
    }

    private func open(_ data: Data, accountKey: String) -> Data? {
        guard let box = try? AES.GCM.SealedBox(combined: data) else { return nil }
        guard let key = vaultKey(accountKey: accountKey) else { return nil }
        return try? AES.GCM.open(box, using: key)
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
        lock.lock()
        guard pendingArchiveWrites < Self.maxPendingArchiveWrites else { lock.unlock(); return }
        pendingArchiveWrites += 1
        lock.unlock()
        archiveQueue.async { [weak self] in
            guard let self else { return }
            defer {
                self.lock.lock(); self.pendingArchiveWrites -= 1; self.lock.unlock()
            }
            guard let json = try? JSONEncoder().encode(entry),
                  let sealed = self.seal(json, accountKey: accountKey) else { return }
            let name = entry.id.replacingOccurrences(of: ":", with: "_") + ".vault"
            try? sealed.write(to: self.vaultDir(accountKey: accountKey).appendingPathComponent(name),
                              options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            self.lock.lock(); self.entryCountCache[accountKey] = nil; self.entriesCache[accountKey] = nil; self.lock.unlock()
        }
    }

    public func archiveMedia(_ data: Data, name: String) -> String? {
        archiveMedia(data, name: name, accountKey: accountKey)
    }

    public func archiveMedia(_ data: Data, name: String, accountPeerId: Int64) -> String? {
        archiveMedia(data, name: name, accountKey: "\(accountPeerId)")
    }

    // Chunked media format "RGS1": magic + repeated (UInt32 BE length +
    // AES-GCM combined box), AAD binds chunk index. Sealing/opening stream
    // in 256 KB chunks so a large video never needs 2-3x its size in RAM.
    private static let mediaMagic = Data("RGS1".utf8)
    private static let mediaChunkBytes = 256 * 1024

    public func archiveMedia(_ data: Data, name: String, accountKey: String) -> String? {
        guard let key = vaultKey(accountKey: accountKey) else { return nil }
        let file = name + ".vault"
        let url = vaultDir(accountKey: accountKey).appendingPathComponent(file)
        let tmp = url.appendingPathExtension("tmp")
        guard FileManager.default.createFile(atPath: tmp.path, contents: nil,
              attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]),
              let handle = try? FileHandle(forWritingTo: tmp) else { return nil }
        defer { try? handle.close() }
        do {
            try handle.write(contentsOf: Self.mediaMagic)
            var offset = 0, index: UInt64 = 0
            while offset < data.count {
                let end = min(offset + Self.mediaChunkBytes, data.count)
                var aad = Self.mediaMagic
                withUnsafeBytes(of: index.bigEndian) { aad.append(contentsOf: $0) }
                let box = try AES.GCM.seal(data[offset..<end], using: key,
                                           authenticating: aad)
                guard let combined = box.combined else { throw CocoaError(.fileWriteUnknown) }
                var len = UInt32(combined.count).bigEndian
                try withUnsafeBytes(of: &len) { try handle.write(contentsOf: Data($0)) }
                try handle.write(contentsOf: combined)
                offset = end; index += 1
            }
            try handle.close()
            _ = try FileManager.default.replaceItemAt(url, withItemAt: tmp)
            return file
        } catch {
            try? FileManager.default.removeItem(at: tmp)
            return nil
        }
    }

    public func entries() -> [ArchiveEntry] {
        entries(accountKey: accountKey)
    }

    public func entries(accountKey: String) -> [ArchiveEntry] {
        // Decoded-vault cache: search-as-you-type and the Saved screen
        // must not re-read + AES-decrypt every file per keystroke/open.
        // Invalidated on archive write and wipe.
        lock.lock()
        if let cached = entriesCache[accountKey] { lock.unlock(); return cached }
        lock.unlock()
        let dir = vaultDir(accountKey: accountKey)
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        let decoded: [ArchiveEntry] = files.filter { $0.pathExtension == "vault" && !$0.lastPathComponent.contains(".media.") }
            .compactMap { url -> ArchiveEntry? in
                guard let sealed = try? Data(contentsOf: url),
                      let json = open(sealed, accountKey: accountKey) else { return nil }
                return try? JSONDecoder().decode(ArchiveEntry.self, from: json)
            }
            .sorted { (lhs: ArchiveEntry, rhs: ArchiveEntry) -> Bool in
                lhs.capturedAt > rhs.capturedAt
            }
        lock.lock(); entriesCache[accountKey] = decoded; lock.unlock()
        return decoded
    }

    /// Cheap vault count: filenames only, no AES-GCM decryption, so
    /// rendering Settings never decrypts the whole vault (CR-08).
    public func entryCount() -> Int {
        let key = accountKey
        lock.lock()
        if let cached = entryCountCache[key] { lock.unlock(); return cached }
        lock.unlock()
        let dir = vaultDir(accountKey: key)
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        let count = files.filter { $0.pathExtension == "vault" && !$0.lastPathComponent.contains(".media.") }.count
        lock.lock(); entryCountCache[key] = count; lock.unlock()
        return count
    }

    public func entry(peerId: Int64, messageId: Int32) -> ArchiveEntry? {
        // Targeted lookup by filename prefix; decrypt only matches,
        // never the whole vault on the main thread (CR-08).
        let dir = vaultDir(accountKey: accountKey)
        let prefix = "\(peerId)_\(messageId)_"
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "vault" }
            .compactMap { url -> ArchiveEntry? in
                guard let sealed = try? Data(contentsOf: url),
                      let json = open(sealed, accountKey: accountKey) else { return nil }
                return try? JSONDecoder().decode(ArchiveEntry.self, from: json)
            }
            .sorted { (lhs: ArchiveEntry, rhs: ArchiveEntry) -> Bool in lhs.capturedAt > rhs.capturedAt }
            .first
    }

    /// Previous versions of one edited message, oldest first. Targeted
    /// by filename prefix: decrypts only this message's edited entries,
    /// never the whole vault. Call off the main thread.
    public func editedHistory(peerId: Int64, messageId: Int32,
                              accountPeerId: Int64) -> [ArchiveEntry] {
        let key = "\(accountPeerId)"
        let dir = vaultDir(accountKey: key)
        let prefix = "\(peerId)_\(messageId)_edited_"
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "vault" }
            .compactMap { url -> ArchiveEntry? in
                guard let sealed = try? Data(contentsOf: url),
                      let json = open(sealed, accountKey: key),
                      let entry = try? JSONDecoder().decode(ArchiveEntry.self, from: json),
                      entry.kind == "edited" else { return nil }
                return entry
            }
            .sorted { (lhs: ArchiveEntry, rhs: ArchiveEntry) -> Bool in lhs.capturedAt < rhs.capturedAt }
    }

    public func openMedia(fileName: String) -> Data? {
        let key = accountKey
        let url = vaultDir(accountKey: key).appendingPathComponent(fileName)
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let magic = try? handle.read(upToCount: 4), magic == Self.mediaMagic else {
            // Legacy single-blob media written before chunking.
            guard let sealed = try? Data(contentsOf: url) else { return nil }
            return open(sealed, accountKey: key)
        }
        guard let vaultKey = vaultKey(accountKey: key) else { return nil }
        var result = Data(), index: UInt64 = 0
        while let lenData = try? handle.read(upToCount: 4), lenData.count == 4 {
            let len = lenData.withUnsafeBytes { Int(UInt32(bigEndian: $0.load(as: UInt32.self))) }
            guard len > 0, len <= Self.mediaChunkBytes + 1024,
                  let combined = try? handle.read(upToCount: len), combined.count == len,
                  let box = try? AES.GCM.SealedBox(combined: combined) else { return nil }
            var aad = Self.mediaMagic
            withUnsafeBytes(of: index.bigEndian) { aad.append(contentsOf: $0) }
            guard let chunk = try? AES.GCM.open(box, using: vaultKey, authenticating: aad)
            else { return nil }
            result.append(chunk); index += 1
        }
        return result
    }

    /// Wipes the vault files AND the capture registry that accounts for
    /// them, so dedupe/caps do not keep counting deleted media (a stale
    /// registry would block re-capture and shrink the vault budget).
    public func wipeArchive() {
        let key = accountKey
        try? FileManager.default.removeItem(at: vaultDir(accountKey: key))
        lock.lock(); vaultDirCache[key] = nil; entryCountCache[key] = 0; entriesCache[key] = []; lock.unlock()
        RafGramWave2Media.clearRegistry(accountKey: key)
        RafGramNotify.post(.rafGramFlagsChanged)
    }
}

public extension Notification.Name {
    static let rafGramFlagsChanged = Notification.Name("rafgram.flagsChanged")
    static let rafGramAccountChanged = Notification.Name("rafgram.accountChanged")
    static let rafGramSettingsLanguageChanged = Notification.Name("rafgram.settingsLanguageChanged")
}

// MARK: - Font control (always-bold, weight, size, Arabic font, line spacing)

public struct RafGramFontPrefs: Codable, Equatable {
    public var alwaysBold: Bool = false
    public var weight: Int = 0          // 0 regular, 1 medium, 2 semibold, 3 bold, 4 heavy
    public var sizeDelta: Double = 0    // -3 ... +6 pt, applied with caps
    public var arabicFont: String = ""  // "" = system; else UIFont name
    public var lineSpacing: Double = 0  // 0 ... 8 pt extra
    public init() {}
    /// True when nothing custom is set: Font.with then takes the exact
    /// upstream fast path with no key building or cache lookup.
    public var isDefault: Bool {
        !alwaysBold && weight == 0 && sizeDelta == 0 && arabicFont.isEmpty
    }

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
            if fontPrefsLoaded && fontPrefsAreDefault { return RafGramFontPrefs() }
            fontPrefsLock.lock()
            if let cached = cachedFontPrefs {
                fontPrefsLock.unlock()
                return cached
            }
            fontPrefsLock.unlock()
            let prefs: RafGramFontPrefs
            if let data = RafGramDefaults.shared.data(forKey: "rafgram.fontPrefs"),
               let decoded = try? JSONDecoder().decode(RafGramFontPrefs.self, from: data) {
                prefs = decoded
            } else {
                prefs = RafGramFontPrefs()
            }
            fontPrefsLock.lock()
            cachedFontPrefs = prefs
            fontPrefsAreDefault = prefs.isDefault && prefs.lineSpacing == 0
            fontPrefsLoaded = true
            fontPrefsLock.unlock()
            return prefs
        }
        set {
            fontPrefsLock.lock()
            cachedFontPrefs = newValue
            fontPrefsAreDefault = newValue.isDefault && newValue.lineSpacing == 0
            fontPrefsLoaded = true
            fontPrefsLock.unlock()
            if let data = try? JSONEncoder().encode(newValue) {
                RafGramDefaults.shared.set(data, forKey: "rafgram.fontPrefs")
            }
            RafGramNotify.post(.rafGramFlagsChanged)
        }
    }
}
