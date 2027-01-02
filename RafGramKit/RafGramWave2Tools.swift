// RafGram Wave 2 (team C) — download manager, local super-search,
// quick-reply templates, reminders, chat wallpaper application and
// message line spacing.
//
// Dependency-free on purpose (RafGramKit BUILD has no deps): everything
// that needs upstream types is injected by patch 0011 as closures
// (local Postbox search + Telegram media fetch), wired when the RafGram
// Settings section is opened. Nothing here talks to Telegram servers
// except through that injected media fetch, and search is local only:
// Postbox FTS on device + the encrypted deleted/edited archive.
// No fake-Premium claims: caps below are client-side queue caps only.

import Foundation
import UIKit
import UserNotifications
import Network

// MARK: - Arabic-aware text normalization (super-search)

public enum RafGramArabic {
    /// Normalizes Arabic text for matching: strips diacritics/tatweel,
    /// unifies alef/ya/ta-marbuta/hamza forms and Arabic-Indic digits,
    /// drops punctuation, lowercases Latin. Display text is never changed;
    /// this is only for comparison.
    public static func normalize(_ text: String) -> String {
        var scalars: [UnicodeScalar] = []
        scalars.reserveCapacity(text.unicodeScalars.count)
        for scalar in text.unicodeScalars {
            let v = scalar.value
            switch v {
            case 0x064B...0x0652, 0x0670, 0x0640: // tanwin/harakat, superscript alef, tatweel
                continue
            case 0x0622, 0x0623, 0x0625, 0x0671: // آ أ إ ٱ -> ا
                scalars.append("ا")
            case 0x0629: // ة -> ه
                scalars.append("ه")
            case 0x0649, 0x0626: // ى ئ -> ي
                scalars.append("ي")
            case 0x0624: // ؤ -> و
                scalars.append("و")
            case 0x0660...0x0669: // ٠-٩ -> 0-9
                scalars.append(UnicodeScalar(0x30 + (v - 0x0660))!)
            case 0x06F0...0x06F9: // ۰-۹ -> 0-9
                scalars.append(UnicodeScalar(0x30 + (v - 0x06F0))!)
            default:
                if CharacterSet.alphanumerics.contains(scalar) || scalar == " " {
                    scalars.append(scalar)
                } else {
                    scalars.append(" ")
                }
            }
        }
        let lowered = String(String.UnicodeScalarView(scalars)).lowercased()
        return lowered.split(separator: " ").joined(separator: " ")
    }

    public static func tokens(_ text: String) -> [String] {
        normalize(text).split(separator: " ").map(String.init)
    }

    /// Query variants handed to the local FTS index, which matches raw
    /// text: the user's spelling, the normalized spelling, and the common
    /// ة/ه and ي/ى swaps, so «مدرسه» still finds «مدرسة». Capped and deduped.
    public static func queryVariants(_ query: String) -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var variants: [String] = []
        func add(_ s: String) {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty && !variants.contains(t) { variants.append(t) }
        }
        add(trimmed)
        add(normalize(trimmed))
        add(trimmed.replacingOccurrences(of: "ة", with: "ه"))
        add(trimmed.replacingOccurrences(of: "ه", with: "ة"))
        add(trimmed.replacingOccurrences(of: "ى", with: "ي"))
        add(trimmed.replacingOccurrences(of: "ي", with: "ى"))
        add(trimmed.replacingOccurrences(of: "إ", with: "ا")
            .replacingOccurrences(of: "أ", with: "ا")
            .replacingOccurrences(of: "آ", with: "ا"))
        return Array(variants.prefix(6))
    }

    /// Match score of a candidate text against a query, on normalized
    /// forms. 0 = no match. Exact phrase beats all-tokens beats prefixes.
    public static func score(query: String, candidate: String) -> Int {
        let q = normalize(query)
        guard !q.isEmpty else { return 0 }
        let c = normalize(candidate)
        if c == q { return 100 }
        if c.contains(q) { return 80 }
        let qTokens = q.split(separator: " ").map(String.init)
        let cTokens = c.split(separator: " ").map(String.init)
        guard !qTokens.isEmpty else { return 0 }
        var matched = 0
        var prefixMatched = 0
        for token in qTokens {
            if cTokens.contains(token) {
                matched += 1
            } else if cTokens.contains(where: { $0.hasPrefix(token) }) {
                prefixMatched += 1
            }
        }
        if matched == qTokens.count { return 60 }
        if matched + prefixMatched == qTokens.count { return 40 }
        if matched > 0 { return 10 + matched }
        return 0
    }
}

// MARK: - Super-search (local only)

public struct RafGramSearchHit: Equatable {
    public var peerId: Int64
    public var messageId: Int32
    public var peerTitle: String
    public var text: String
    public var timestamp: Int32
    /// message | deleted | edited
    public var kind: String
    /// Pre-edit text for edited hits.
    public var editedFromText: String?
    public var score: Int = 0

    public init(peerId: Int64, messageId: Int32, peerTitle: String, text: String,
                timestamp: Int32, kind: String, editedFromText: String? = nil) {
        self.peerId = peerId
        self.messageId = messageId
        self.peerTitle = peerTitle
        self.text = text
        self.timestamp = timestamp
        self.kind = kind
        self.editedFromText = editedFromText
    }
}

public final class RafGramSuperSearch {
    public static let shared = RafGramSuperSearch()
    private init() {}

    /// Injected by the TelegramCore helper (patch 0012): runs the variants
    /// against the on-device Postbox FTS index, secret chats excluded by
    /// the helper, capped there and again here. Wired at account
    /// activation, not only when Settings opens. Archive search below
    /// works regardless.
    public var localMessageProvider: (([String], @escaping ([RafGramSearchHit]) -> Void) -> Void)?

    /// Hard cap on hits handed to the UI, whatever the provider returns.
    public static let maxHits = 300

    public enum Scope: String, CaseIterable {
        case all, messages, deleted, edited
        public var titleAr: String {
            switch self {
            case .all: return "الكل"
            case .messages: return "رسائل"
            case .deleted: return "محذوف"
            case .edited: return "معدّل"
            }
        }
    }

    /// Searches local messages (via provider) + the encrypted
    /// deleted/edited archive, re-scores everything with Arabic
    /// normalization, dedupes and sorts. Completion on main queue.
    public func search(query: String, scope: Scope,
                       completion: @escaping ([RafGramSearchHit]) -> Void) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { completion([]); return }

        DispatchQueue.global(qos: .userInitiated).async {
            var archiveHits: [RafGramSearchHit] = []
            if scope == .all || scope == .deleted || scope == .edited {
                for entry in RafGramStore.shared.entries() {
                    if scope == .deleted && entry.kind != "deleted" { continue }
                    if scope == .edited && entry.kind != "edited" { continue }
                    let haystack = entry.text + " " + (entry.editedFromText ?? "")
                    let score = RafGramArabic.score(query: trimmed, candidate: haystack)
                    guard score > 0 else { continue }
                    var hit = RafGramSearchHit(
                        peerId: entry.peerId, messageId: entry.messageId,
                        peerTitle: entry.kind == "deleted" ? "محذوفة محفوظة" : "معدّلة محفوظة",
                        text: entry.text, timestamp: Int32(entry.capturedAt.timeIntervalSince1970),
                        kind: entry.kind, editedFromText: entry.editedFromText)
                    hit.score = score
                    archiveHits.append(hit)
                }
            }

            func finish(_ messageHits: [RafGramSearchHit]) {
                var byKey: [String: RafGramSearchHit] = [:]
                for var hit in Array(messageHits.prefix(1000)) + archiveHits {
                    if hit.score == 0 {
                        hit.score = RafGramArabic.score(query: trimmed, candidate: hit.text)
                    }
                    guard hit.score > 0 else { continue }
                    let key = "\(hit.peerId):\(hit.messageId):\(hit.kind)"
                    if let existing = byKey[key], existing.score >= hit.score { continue }
                    byKey[key] = hit
                }
                let sorted = byKey.values.sorted {
                    $0.score != $1.score ? $0.score > $1.score : $0.timestamp > $1.timestamp
                }
                DispatchQueue.main.async { completion(Array(sorted.prefix(RafGramSuperSearch.maxHits))) }
            }

            guard scope == .all || scope == .messages, let provider = self.localMessageProvider else {
                finish([])
                return
            }
            provider(RafGramArabic.queryVariants(trimmed)) { hits in finish(hits) }
        }
    }
}

// MARK: - Download manager

public struct RafGramDownloadItem: Codable, Identifiable, Equatable {
    public enum Source: Codable, Equatable {
        case url(String)
        case telegram(peerId: Int64, messageId: Int32)
    }
    public enum State: String, Codable {
        case queued, active, paused, waitingWifi, done, failed, cancelled
        public var titleAr: String {
            switch self {
            case .queued: return "بالانتظار"
            case .active: return "يتنزّل"
            case .paused: return "موقوف مؤقتاً"
            case .waitingWifi: return "ينتظر الواي فاي"
            case .done: return "اكتمل"
            case .failed: return "فشل"
            case .cancelled: return "ملغي"
            }
        }
    }

    public var id: String
    public var title: String
    public var source: Source
    public var state: State
    public var progress: Double        // 0...1, -1 = unknown
    public var bytesDone: Int64
    public var bytesTotal: Int64       // 0 = unknown
    public var filePath: String?
    public var errorAr: String?
    public var createdAt: Date
    /// URLSession resume data (URL source only), base64 in JSON.
    public var resumeData: Data?

    public init(title: String, source: Source) {
        self.id = UUID().uuidString
        self.title = title
        self.source = source
        self.state = .queued
        self.progress = -1
        self.bytesDone = 0
        self.bytesTotal = 0
        self.createdAt = Date()
    }
}

public struct RafGramDownloadCaps: Codable, Equatable {
    public var maxConcurrent: Int = 2      // 1...5
    public var wifiOnly: Bool = false
    public var maxFileSizeMB: Int = 0      // 0 = no client cap
    public init() {}
}

public final class RafGramDownloads: NSObject {
    public static let shared = RafGramDownloads()

    /// Injected by patch 0011: fetches a Telegram message's media through
    /// the real MediaBox fetch path. Progress is (fraction, done, total);
    /// completion is (localPath, errorAr). Returns a cancel closure.
    /// Pausing a Telegram item cancels the fetch; MediaBox keeps the
    /// partial file, so resuming continues where it stopped.
    public var telegramExecutor: ((RafGramDownloadItem,
                                   @escaping (Double, Int64, Int64) -> Void,
                                   @escaping (String?, String?) -> Void) -> (() -> Void))? {
        didSet {
            // Queued Telegram items may have been waiting for the executor
            // (relaunch / account activation): pump as soon as it lands.
            if telegramExecutor != nil {
                pump()
            }
        }
    }

    /// Called when an account becomes active / the queue should resume:
    /// items left active at relaunch come back paused (init), queued
    /// items start now that an executor may exist.
    public func activate() {
        pump()
    }

    public private(set) var items: [RafGramDownloadItem] = []
    private var cachedCaps: RafGramDownloadCaps?
    public var caps: RafGramDownloadCaps {
        get {
            if let cachedCaps { return cachedCaps }
            let decoded = RafGramDefaults.shared.data(forKey: "rafgram.downloadCaps")
                .flatMap { try? JSONDecoder().decode(RafGramDownloadCaps.self, from: $0) }
                ?? RafGramDownloadCaps()
            cachedCaps = decoded
            return decoded
        }
        set {
            cachedCaps = newValue
            if let data = try? JSONEncoder().encode(newValue) {
                RafGramDefaults.shared.set(data, forKey: "rafgram.downloadCaps")
            }
            pump()
            notify()
        }
    }

    private let lock = NSLock()
    private var urlTasks: [String: URLSessionDownloadTask] = [:]
    private var telegramCancels: [String: () -> Void] = [:]
    private var speedSamples: [String: (date: Date, bytes: Int64, speed: Double)] = [:]
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        config.allowsCellularAccess = true // wifiOnly is enforced by the queue, visibly
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()
    private let pathMonitor = NWPathMonitor()
    private var onWifi = true

    private override init() {
        super.init()
        load()
        // Anything mid-flight at relaunch comes back paused, never lost.
        var changed = false
        for i in items.indices where items[i].state == .active || items[i].state == .waitingWifi {
            items[i].state = .paused
            changed = true
        }
        if changed { save() }
        pathMonitor.pathUpdateHandler = { [weak self] path in
            guard let self = self else { return }
            self.onWifi = path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet)
            if self.onWifi { self.pump() }
        }
        pathMonitor.start(queue: DispatchQueue(label: "rafgram.downloads.path"))
    }

    // MARK: Queue API

    @discardableResult
    public func enqueueURL(_ urlString: String) -> RafGramDownloadItem? {
        guard let url = URL(string: urlString),
              url.scheme == "http" || url.scheme == "https" else { return nil }
        let name = url.lastPathComponent.isEmpty ? (url.host ?? "ملف") : url.lastPathComponent
        let item = RafGramDownloadItem(title: name.removingPercentEncoding ?? name,
                                       source: .url(urlString))
        append(item)
        return item
    }

    @discardableResult
    public func enqueueTelegram(peerId: Int64, messageId: Int32, title: String) -> RafGramDownloadItem {
        if let existing = items.first(where: {
            $0.source == .telegram(peerId: peerId, messageId: messageId)
                && $0.state != .failed && $0.state != .cancelled
        }) {
            return existing
        }
        let item = RafGramDownloadItem(title: title.isEmpty ? "وسائط رسالة" : title,
                                       source: .telegram(peerId: peerId, messageId: messageId))
        append(item)
        return item
    }

    public func pause(id: String) {
        lock.lock()
        let task = urlTasks[id]
        let cancel = telegramCancels[id]
        lock.unlock()
        if let task = task {
            task.cancel(byProducingResumeData: { [weak self] data in
                self?.update(id: id) { item in
                    item.resumeData = data
                    if item.state == .active { item.state = .paused }
                }
                self?.pump()
            })
        } else if let cancel = cancel {
            cancel()
            update(id: id) { if $0.state == .active { $0.state = .paused } }
            pump()
        } else {
            update(id: id) { if $0.state == .queued || $0.state == .waitingWifi { $0.state = .paused } }
        }
    }

    public func resume(id: String) {
        update(id: id) {
            if $0.state == .paused || $0.state == .failed || $0.state == .cancelled {
                $0.state = .queued
                $0.errorAr = nil
            }
        }
        pump()
    }

    public func cancel(id: String) {
        lock.lock()
        let task = urlTasks.removeValue(forKey: id)
        let cancel = telegramCancels.removeValue(forKey: id)
        lock.unlock()
        task?.cancel()
        cancel?()
        update(id: id) { $0.state = .cancelled; $0.resumeData = nil }
        pump()
    }

    public func remove(id: String, deleteFile: Bool = false) {
        cancel(id: id)
        lock.lock()
        let removed = items.first { $0.id == id }
        items.removeAll { $0.id == id }
        lock.unlock()
        if deleteFile, let path = removed?.filePath {
            try? FileManager.default.removeItem(atPath: path)
        }
        save()
        notify()
    }

    public func speedBytesPerSecond(id: String) -> Double {
        speedSamples[id]?.speed ?? 0
    }

    // MARK: Internals

    private func append(_ item: RafGramDownloadItem) {
        lock.lock(); items.insert(item, at: 0); lock.unlock()
        save(); notify(); pump()
    }

    private var lastProgressSave = Date.distantPast
    private var lastProgressNotify = Date.distantPast
    private func update(id: String, _ mutate: (inout RafGramDownloadItem) -> Void) {
        update(id: id, persist: true, mutate)
    }
    /// Progress arrives per data chunk: persisting whole queue JSON +
    /// reloading table each time was heaviest background cost. Progress
    /// in memory, save <= every 2s, notify <= 4x/s; state changes persist.
    private func update(id: String, persist: Bool, _ mutate: (inout RafGramDownloadItem) -> Void) {
        lock.lock()
        if let index = items.firstIndex(where: { $0.id == id }) {
            mutate(&items[index])
        }
        lock.unlock()
        if persist { save(); notify(); return }
        let now = Date()
        if now.timeIntervalSince(lastProgressSave) >= 2 { lastProgressSave = now; save() }
        if now.timeIntervalSince(lastProgressNotify) >= 0.25 { lastProgressNotify = now; notify() }
    }

    private func notify() {
        DispatchQueue.main.async {
            RafGramNotify.post(.rafGramDownloadsChanged)
        }
    }

    private var storeURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("rafgram-downloads.json")
    }

    private func save() {
        lock.lock(); let snapshot = items; lock.unlock()
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: storeURL, options: [.atomic, .completeFileProtection])
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let decoded = try? JSONDecoder().decode([RafGramDownloadItem].self, from: data) else { return }
        items = decoded
    }

    public var downloadsDirectory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("RafGramDownloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func pump() {
        guard RafGramStore.shared.isOn(.downloadManager) else { return }
        lock.lock()
        let activeCount = items.filter { $0.state == .active }.count
        var slots = max(1, min(5, caps.maxConcurrent)) - activeCount
        var toStart: [RafGramDownloadItem] = []
        for i in items.indices where slots > 0 {
            if items[i].state == .queued || items[i].state == .waitingWifi {
                if caps.wifiOnly && !onWifi {
                    items[i].state = .waitingWifi
                    continue
                }
                items[i].state = .active
                toStart.append(items[i])
                slots -= 1
            }
        }
        lock.unlock()
        save(); notify()
        for item in toStart { start(item) }
    }

    private func start(_ item: RafGramDownloadItem) {
        switch item.source {
        case let .url(urlString):
            guard let url = URL(string: urlString) else {
                fail(id: item.id, errorAr: "رابط غير صالح")
                return
            }
            let task: URLSessionDownloadTask
            if let resumeData = item.resumeData {
                task = session.downloadTask(withResumeData: resumeData)
            } else {
                task = session.downloadTask(with: url)
            }
            task.taskDescription = item.id
            lock.lock(); urlTasks[item.id] = task; lock.unlock()
            task.resume()
        case .telegram:
            guard let executor = telegramExecutor else {
                fail(id: item.id, errorAr: "افتح قسم RafGram بالإعدادات مرة حتى يرتبط التنزيل بالحساب")
                return
            }
            let id = item.id
            let cancel = executor(item, { [weak self] fraction, done, total in
                self?.reportProgress(id: id, fraction: fraction, done: done, total: total)
            }, { [weak self] path, errorAr in
                guard let self = self else { return }
                self.lock.lock(); self.telegramCancels.removeValue(forKey: id); self.lock.unlock()
                if let path = path {
                    self.update(id: id) {
                        $0.state = .done; $0.progress = 1; $0.filePath = path; $0.errorAr = nil
                    }
                } else {
                    // A pause cancels the fetch; don't mark that as failure.
                    self.lock.lock()
                    let state = self.items.first { $0.id == id }?.state
                    self.lock.unlock()
                    if state == .active {
                        self.fail(id: id, errorAr: errorAr ?? "تعذّر تنزيل الوسائط")
                        return
                    }
                }
                self.pump()
            })
            lock.lock(); telegramCancels[id] = cancel; lock.unlock()
        }
    }

    private func reportProgress(id: String, fraction: Double, done: Int64, total: Int64) {
        if caps.maxFileSizeMB > 0 && total > Int64(caps.maxFileSizeMB) * 1024 * 1024 {
            cancel(id: id)
            update(id: id) {
                $0.state = .failed
                $0.errorAr = "تجاوز حد الحجم (\(self.caps.maxFileSizeMB) ميغابايت) من إعدادات مدير التنزيل"
            }
            return
        }
        let now = Date()
        if let sample = speedSamples[id] {
            let dt = now.timeIntervalSince(sample.date)
            if dt >= 0.5 {
                let instant = Double(max(0, done - sample.bytes)) / dt
                speedSamples[id] = (now, done, sample.speed * 0.6 + instant * 0.4)
            }
        } else {
            speedSamples[id] = (now, done, 0)
        }
        update(id: id, persist: false) {
            $0.progress = fraction
            $0.bytesDone = done
            if total > 0 { $0.bytesTotal = total }
        }
    }

    private func fail(id: String, errorAr: String) {
        update(id: id) { $0.state = .failed; $0.errorAr = errorAr }
        pump()
    }
}

extension RafGramDownloads: URLSessionDownloadDelegate {
    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                           didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                           totalBytesExpectedToWrite: Int64) {
        guard let id = downloadTask.taskDescription else { return }
        let fraction = totalBytesExpectedToWrite > 0
            ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite) : -1
        reportProgress(id: id, fraction: fraction, done: totalBytesWritten,
                       total: max(0, totalBytesExpectedToWrite))
    }

    public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                           didFinishDownloadingTo location: URL) {
        guard let id = downloadTask.taskDescription else { return }
        lock.lock()
        let title = items.first { $0.id == id }?.title ?? "ملف"
        lock.unlock()
        var destination = downloadsDirectory.appendingPathComponent(title)
        if FileManager.default.fileExists(atPath: destination.path) {
            let stamp = Int(Date().timeIntervalSince1970)
            destination = downloadsDirectory.appendingPathComponent("\(stamp)-\(title)")
        }
        do {
            try FileManager.default.moveItem(at: location, to: destination)
            update(id: id) {
                $0.state = .done; $0.progress = 1
                $0.filePath = destination.path; $0.resumeData = nil; $0.errorAr = nil
                if $0.bytesTotal == 0 { $0.bytesTotal = $0.bytesDone }
            }
        } catch {
            fail(id: id, errorAr: "تعذّر حفظ الملف على الجهاز")
            return
        }
        lock.lock(); urlTasks.removeValue(forKey: id); lock.unlock()
        pump()
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask,
                           didCompleteWithError error: Error?) {
        guard let id = task.taskDescription, let error = error else { return }
        lock.lock(); urlTasks.removeValue(forKey: id); lock.unlock()
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled {
            // Pause/cancel already set the state; keep resume data if given.
            if let data = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                update(id: id) { if $0.state == .paused { $0.resumeData = data } }
            }
            pump()
            return
        }
        fail(id: id, errorAr: "انقطع التنزيل: \(error.localizedDescription)")
    }
}

public extension Notification.Name {
    static let rafGramDownloadsChanged = Notification.Name("rafgram.downloadsChanged")
    static let rafGramToolsChanged = Notification.Name("rafgram.toolsChanged")
}

// MARK: - Quick-reply templates

public struct RafGramTemplate: Codable, Identifiable, Equatable {
    public var id: String
    public var title: String
    public var body: String
    public var useCount: Int
    public var updatedAt: Date

    public init(title: String, body: String) {
        self.id = UUID().uuidString
        self.title = title
        self.body = body
        self.useCount = 0
        self.updatedAt = Date()
    }

    /// Expands {الاسم}/{name}, {التاريخ}/{date}, {الوقت}/{time} and
    /// {اليوم}/{day}. Unknown placeholders are left untouched.
    public func rendered(name: String = "") -> String {
        let now = Date()
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "ar_IQ")
        dateFormatter.dateStyle = .medium
        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "ar_IQ")
        timeFormatter.timeStyle = .short
        let dayFormatter = DateFormatter()
        dayFormatter.locale = Locale(identifier: "ar_IQ")
        dayFormatter.dateFormat = "EEEE"
        var text = body
        let pairs: [(String, String)] = [
            ("{الاسم}", name), ("{name}", name),
            ("{التاريخ}", dateFormatter.string(from: now)),
            ("{date}", dateFormatter.string(from: now)),
            ("{الوقت}", timeFormatter.string(from: now)),
            ("{time}", timeFormatter.string(from: now)),
            ("{اليوم}", dayFormatter.string(from: now)),
            ("{day}", dayFormatter.string(from: now)),
        ]
        for (placeholder, value) in pairs {
            text = text.replacingOccurrences(of: placeholder, with: value)
        }
        return text
    }
}

public final class RafGramTemplates {
    public static let shared = RafGramTemplates()
    private init() {}
    private var cachedAll: [RafGramTemplate]?

    public var all: [RafGramTemplate] {
        get {
            if let cachedAll { return cachedAll }
            let decoded = RafGramDefaults.shared.data(forKey: "rafgram.templates")
                .flatMap { try? JSONDecoder().decode([RafGramTemplate].self, from: $0) } ?? []
            let sorted = decoded.sorted {
                $0.useCount != $1.useCount ? $0.useCount > $1.useCount : $0.updatedAt > $1.updatedAt
            }
            cachedAll = sorted
            return sorted
        }
        set {
            cachedAll = newValue.sorted {
                $0.useCount != $1.useCount ? $0.useCount > $1.useCount : $0.updatedAt > $1.updatedAt
            }
            if let data = try? JSONEncoder().encode(newValue) {
                RafGramDefaults.shared.set(data, forKey: "rafgram.templates")
            }
            RafGramNotify.post(.rafGramToolsChanged)
        }
    }

    public func upsert(_ template: RafGramTemplate) {
        var list = all
        var template = template
        template.updatedAt = Date()
        if let index = list.firstIndex(where: { $0.id == template.id }) {
            list[index] = template
        } else {
            list.append(template)
        }
        all = list
    }

    public func remove(id: String) {
        all = all.filter { $0.id != id }
    }

    public func noteUsed(id: String) {
        var list = all
        if let index = list.firstIndex(where: { $0.id == id }) {
            list[index].useCount += 1
            all = list
        }
    }
}

// MARK: - Reminders (local notifications, on device only)

public struct RafGramReminder: Codable, Identifiable, Equatable {
    public var id: String
    public var title: String
    public var body: String
    public var fireDate: Date
    /// Optional source message, for "remind me about this message".
    public var peerId: Int64?
    public var messageId: Int32?
    public var done: Bool

    public init(title: String, body: String, fireDate: Date,
                peerId: Int64? = nil, messageId: Int32? = nil) {
        self.id = UUID().uuidString
        self.title = title
        self.body = body
        self.fireDate = fireDate
        self.peerId = peerId
        self.messageId = messageId
        self.done = false
    }
}

public final class RafGramReminders {
    public static let shared = RafGramReminders()
    private init() {}
    private var cachedAll: [RafGramReminder]?

    public var all: [RafGramReminder] {
        get {
            if let cachedAll { return cachedAll }
            let decoded = RafGramDefaults.shared.data(forKey: "rafgram.reminders")
                .flatMap { try? JSONDecoder().decode([RafGramReminder].self, from: $0) } ?? []
            let sorted = decoded.sorted { $0.fireDate < $1.fireDate }
            cachedAll = sorted
            return sorted
        }
        set {
            cachedAll = newValue.sorted { $0.fireDate < $1.fireDate }
            if let data = try? JSONEncoder().encode(newValue) {
                RafGramDefaults.shared.set(data, forKey: "rafgram.reminders")
            }
            RafGramNotify.post(.rafGramToolsChanged)
        }
    }

    /// Schedules a real local notification. Asks for permission on first
    /// use; the reminder is stored only when scheduling actually
    /// succeeded, so a denied permission or a past date never leaves a
    /// dead entry that looks armed. Completion reports the outcome.
    public func add(_ reminder: RafGramReminder, completion: @escaping (Bool) -> Void) {
        schedule(reminder) { [weak self] scheduled in
            guard scheduled, let self = self else {
                completion(false)
                return
            }
            var list = self.all
            list.removeAll { $0.id == reminder.id }
            list.append(reminder)
            self.all = list
            completion(true)
        }
    }

    public func schedule(_ reminder: RafGramReminder, completion: @escaping (Bool) -> Void) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted, reminder.fireDate > Date() else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = reminder.title.isEmpty ? "تذكير RafGram" : reminder.title
            content.body = reminder.body
            content.sound = .default
            if let peerId = reminder.peerId, let messageId = reminder.messageId {
                content.userInfo = ["peerId": peerId, "messageId": messageId]
            }
            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: "rafgram.reminder.\(reminder.id)",
                                                content: content, trigger: trigger)
            center.add(request) { error in
                DispatchQueue.main.async { completion(error == nil) }
            }
        }
    }

    public func remove(id: String) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: ["rafgram.reminder.\(id)"])
        all = all.filter { $0.id != id }
    }

    public func markDone(id: String) {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: ["rafgram.reminder.\(id)"])
        var list = all
        if let index = list.firstIndex(where: { $0.id == id }) {
            list[index].done = true
            all = list
        }
    }
}

// MARK: - Chat wallpaper application + message line spacing

public enum RafGramWallpaperApply {
    /// Changes whenever the global wallpaper prefs change, so the chat
    /// background node (patch 0011) knows to re-render even when the
    /// upstream wallpaper value itself is unchanged.
    private static var cachedSignature: String?
    private static var cachedPrefs: RafGramWallpaperPrefs?
    public static func signature() -> String {
        let prefs = RafGramStore.shared.wallpaper()
        if prefs == cachedPrefs, let cachedSignature { return cachedSignature }
        let signature = [prefs.kind, prefs.colorHex, prefs.gradientHex2,
                prefs.photoFileName ?? "", "\(prefs.blur)", "\(prefs.dim)"]
            .joined(separator: "|")
        cachedPrefs = prefs; cachedSignature = signature
        return signature
    }

    /// Rendered global wallpaper (photo/color/gradient with blur + dim
    /// and the readability guard), or nil when kind is "none" and the
    /// native Telegram wallpaper should show. Per-chat prefs exist in
    /// RafGramStore.wallpaper(peerId:) but the background node has no
    /// peer id, so only the global wallpaper is applied for now.
    public static func image(size: CGSize) -> UIImage? {
        RafGramStore.shared.wallpaperImage(size: size)
    }
}

public enum RafGramLineSpacing {
    /// Message text line-spacing factor for TextNode layout: the native
    /// factor plus the user's extra points converted at a 17pt reference
    /// size, capped so bubbles never explode. 0pt = exactly native.
    public static func factor(base: CGFloat) -> CGFloat {
        let extra = CGFloat(RafGramStore.shared.fontPrefs.lineSpacing) / 17.0
        guard extra > 0 else { return base }
        return min(0.60, base + extra)
    }
}

// MARK: - Tools hub entry (installed on the Settings section by patch 0011)

public enum RafGramWave2Tools {
    private static var buttonTarget: RafGramToolsButtonTarget?

    /// Adds an «أدوات» button to the RafGram Settings screen without
    /// modifying the shared settings view controller.
    public static func installToolsButton(on viewController: UIViewController) {
        let target = RafGramToolsButtonTarget()
        target.host = viewController
        buttonTarget = target
        viewController.navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "أدوات", style: .plain, target: target,
            action: #selector(RafGramToolsButtonTarget.openTools))
    }
}

private final class RafGramToolsButtonTarget: NSObject {
    weak var host: UIViewController?
    @objc func openTools() {
        host?.navigationController?.pushViewController(
            RafGramToolsHubViewController(), animated: true)
    }
}

public final class RafGramToolsHubViewController: UITableViewController {
    private struct Row {
        let feature: RafGramFeature
        let make: () -> UIViewController
    }
    private var rows: [Row] {
        [
            Row(feature: .downloadManager) { RafGramDownloadsViewController() },
            Row(feature: .superSearch) { RafGramSuperSearchViewController() },
            Row(feature: .templates) { RafGramTemplatesViewController() },
            Row(feature: .reminders) { RafGramRemindersViewController() },
        ]
    }

    public init() {
        super.init(style: .insetGrouped)
        title = "أدوات RafGram"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        RafGramAccessibility.prepare(self)
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tableView.reloadData()
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        rows.count
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "كل أداة لها مفتاحها المستقل بقسم RafGram. البحث محلي على جهازك فقط، والتنزيل بحدودك أنت."
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "tool")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "tool")
        let row = rows[indexPath.row]
        let on = RafGramStore.shared.isOn(row.feature)
        cell.textLabel?.text = row.feature.titleAr
        cell.detailTextLabel?.text = on ? row.feature.detailAr
            : "مطفية — فعّل مفتاحها بقسم RafGram أولاً"
        cell.textLabel?.textColor = on ? .label : .secondaryLabel
        cell.accessoryType = on ? .disclosureIndicator : .none
        cell.selectionStyle = on ? .default : .none
        return cell
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = rows[indexPath.row]
        guard RafGramStore.shared.isOn(row.feature) else { return }
        navigationController?.pushViewController(row.make(), animated: true)
    }
}

// MARK: - Downloads screen

public final class RafGramDownloadsViewController: UITableViewController {
    public init() {
        super.init(style: .insetGrouped)
        title = "مدير التنزيل"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        RafGramAccessibility.prepare(self)
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add, target: self, action: #selector(addURL))
        NotificationCenter.default.addObserver(
            self, selector: #selector(reload),
            name: .rafGramDownloadsChanged, object: nil)
    }

    @objc private func reload() { tableView.reloadData() }

    @objc private func addURL() {
        let alert = UIAlertController(title: "تنزيل من رابط",
                                      message: "الصق رابط ملف مباشر http أو https",
                                      preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "https://…" }
        alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        alert.addAction(UIAlertAction(title: "تنزيل", style: .default) { _ in
            let text = alert.textFields?.first?.text ?? ""
            if RafGramDownloads.shared.enqueueURL(text.trimmingCharacters(in: .whitespaces)) == nil {
                let error = UIAlertController(title: "رابط غير صالح", message: nil,
                                              preferredStyle: .alert)
                error.addAction(UIAlertAction(title: "حسناً", style: .default))
                self.present(error, animated: true)
            }
        })
        present(alert, animated: true)
    }

    public override func numberOfSections(in tableView: UITableView) -> Int { 2 }

    public override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        section == 0 ? "الحدود" : "التنزيلات"
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        section == 0 ? "حدود على جهازك فقط: عدد متزامن، واي فاي فقط، وحجم أقصى. سرعة الخادم لا تتغير." : nil
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        section == 0 ? 3 : max(RafGramDownloads.shared.items.count, 1)
    }

    private func byteText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "d")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "d")
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .none
        let caps = RafGramDownloads.shared.caps
        if indexPath.section == 0 {
            switch indexPath.row {
            case 0:
                cell.textLabel?.text = "تنزيلات متزامنة"
                cell.detailTextLabel?.text = "\(caps.maxConcurrent)"
                let stepper = UIStepper()
                stepper.minimumValue = 1; stepper.maximumValue = 5
                stepper.value = Double(caps.maxConcurrent)
                stepper.addTarget(self, action: #selector(concurrentChanged(_:)), for: .valueChanged)
                cell.accessoryView = stepper
            case 1:
                cell.textLabel?.text = "واي فاي فقط"
                cell.detailTextLabel?.text = "التنزيل ينتظر الواي فاي ولا يستهلك بياناتك"
                let toggle = UISwitch()
                toggle.isOn = caps.wifiOnly
                toggle.addTarget(self, action: #selector(wifiChanged(_:)), for: .valueChanged)
                cell.accessoryView = toggle
            default:
                cell.textLabel?.text = "حجم أقصى للملف"
                cell.detailTextLabel?.text = caps.maxFileSizeMB == 0
                    ? "بدون حد" : "\(caps.maxFileSizeMB) ميغابايت"
                cell.accessoryType = .disclosureIndicator
                cell.selectionStyle = .default
            }
            return cell
        }
        let items = RafGramDownloads.shared.items
        guard !items.isEmpty else {
            cell.textLabel?.text = "لا تنزيلات بعد"
            cell.detailTextLabel?.text = "أضف رابطاً من + أو نزّل وسائط من نتائج البحث الخارق"
            return cell
        }
        let item = items[indexPath.row]
        cell.textLabel?.text = item.title
        cell.textLabel?.numberOfLines = 2
        var detail = item.state.titleAr
        if item.state == .active || item.state == .paused {
            if item.progress >= 0 {
                detail += " · \(Int(item.progress * 100))٪"
            }
            if item.bytesTotal > 0 {
                detail += " · \(byteText(item.bytesDone)) من \(byteText(item.bytesTotal))"
            }
            let speed = RafGramDownloads.shared.speedBytesPerSecond(id: item.id)
            if item.state == .active && speed > 0 {
                detail += " · \(byteText(Int64(speed)))/ث"
            }
        } else if item.state == .done, item.bytesTotal > 0 {
            detail += " · \(byteText(item.bytesTotal))"
        } else if let errorAr = item.errorAr {
            detail += " · \(errorAr)"
        }
        cell.detailTextLabel?.text = detail
        cell.detailTextLabel?.numberOfLines = 2
        if item.state == .done { cell.selectionStyle = .default }
        return cell
    }

    @objc private func concurrentChanged(_ sender: UIStepper) {
        var caps = RafGramDownloads.shared.caps
        caps.maxConcurrent = Int(sender.value)
        RafGramDownloads.shared.caps = caps
    }

    @objc private func wifiChanged(_ sender: UISwitch) {
        var caps = RafGramDownloads.shared.caps
        caps.wifiOnly = sender.isOn
        RafGramDownloads.shared.caps = caps
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 0 && indexPath.row == 2 {
            let sheet = UIAlertController(title: "حجم أقصى للملف", message: nil,
                                          preferredStyle: .actionSheet)
            for mb in [0, 50, 200, 500, 1024, 2048] {
                sheet.addAction(UIAlertAction(
                    title: mb == 0 ? "بدون حد" : "\(mb) ميغابايت", style: .default) { _ in
                    var caps = RafGramDownloads.shared.caps
                    caps.maxFileSizeMB = mb
                    RafGramDownloads.shared.caps = caps
                })
            }
            sheet.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
            sheet.popoverPresentationController?.sourceView = tableView.cellForRow(at: indexPath)
            present(sheet, animated: true)
            return
        }
        guard indexPath.section == 1 else { return }
        let items = RafGramDownloads.shared.items
        guard indexPath.row < items.count, let path = items[indexPath.row].filePath else { return }
        let share = UIActivityViewController(activityItems: [URL(fileURLWithPath: path)],
                                             applicationActivities: nil)
        share.popoverPresentationController?.sourceView = tableView.cellForRow(at: indexPath)
        present(share, animated: true)
    }

    public override func tableView(_ tableView: UITableView,
                                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
        -> UISwipeActionsConfiguration? {
        guard indexPath.section == 1 else { return nil }
        let items = RafGramDownloads.shared.items
        guard indexPath.row < items.count else { return nil }
        let item = items[indexPath.row]
        var actions: [UIContextualAction] = []
        if item.state == .active || item.state == .queued || item.state == .waitingWifi {
            actions.append(UIContextualAction(style: .normal, title: "إيقاف مؤقت") { _, _, done in
                RafGramDownloads.shared.pause(id: item.id); done(true)
            })
        }
        if item.state == .paused || item.state == .failed || item.state == .cancelled {
            actions.append(UIContextualAction(style: .normal, title: "استئناف") { _, _, done in
                RafGramDownloads.shared.resume(id: item.id); done(true)
            })
        }
        actions.append(UIContextualAction(style: .destructive, title: "حذف") { _, _, done in
            RafGramDownloads.shared.remove(id: item.id, deleteFile: false); done(true)
        })
        return UISwipeActionsConfiguration(actions: actions)
    }
}

// MARK: - Super-search screen

public final class RafGramSuperSearchViewController: UITableViewController, UISearchResultsUpdating {
    private var hits: [RafGramSearchHit] = []
    private var scope: RafGramSuperSearch.Scope = .all
    private var query = ""
    private var searchWork: DispatchWorkItem?
    private var searchGeneration = 0

    public init() {
        super.init(style: .insetGrouped)
        title = "البحث الخارق المحلي"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        RafGramAccessibility.prepare(self)
        let search = UISearchController(searchResultsController: nil)
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "ابحث برسائلك والمحذوف والمعدّل…"
        search.searchBar.scopeButtonTitles = RafGramSuperSearch.Scope.allCases.map { $0.titleAr }
        search.searchBar.showsScopeBar = true
        search.searchBar.delegate = self
        navigationItem.searchController = search
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
    }

    public func updateSearchResults(for searchController: UISearchController) {
        query = searchController.searchBar.text ?? ""
        // Debounce: a full vault+FTS scan per keystroke is the search
        // screen's heaviness. Only the latest query runs, and stale
        // completions are dropped by generation.
        searchWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.runSearch() }
        searchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    private func runSearch() {
        searchGeneration += 1
        let generation = searchGeneration
        RafGramSuperSearch.shared.search(query: query, scope: scope) { [weak self] hits in
            guard let self, generation == self.searchGeneration else { return }
            self.hits = hits
            self.tableView.reloadData()
        }
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(hits.count, 1)
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        RafGramSuperSearch.shared.localMessageProvider == nil
            ? "بحث الرسائل يرتبط بحسابك بعد فتح قسم RafGram بالإعدادات؛ المحذوف والمعدّل يُبحثان دائماً."
            : "بحث على جهازك فقط بمحادثاتك المحفوظة وأرشيفك المشفر؛ لا يصل الخادم."
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "s")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "s")
        guard !hits.isEmpty else {
            cell.textLabel?.text = query.count < 2 ? "اكتب حرفين على الأقل" : "لا نتائج"
            cell.detailTextLabel?.text = "التطبيع العربي يطابق ة/ه وي/ى والهمزات والتشكيل"
            cell.selectionStyle = .none
            return cell
        }
        let hit = hits[indexPath.row]
        let kind = hit.kind == "deleted" ? "محذوفة · " : (hit.kind == "edited" ? "معدّلة · " : "")
        cell.textLabel?.text = hit.text.isEmpty ? "(وسائط)" : hit.text
        cell.textLabel?.numberOfLines = 3
        var detail = kind + hit.peerTitle
        if let from = hit.editedFromText, !from.isEmpty {
            detail += " · قبل: \(from)"
        }
        detail += " · " + DateFormatter.localizedString(
            from: Date(timeIntervalSince1970: TimeInterval(hit.timestamp)),
            dateStyle: .short, timeStyle: .short)
        cell.detailTextLabel?.text = detail
        cell.detailTextLabel?.numberOfLines = 2
        cell.selectionStyle = .default
        return cell
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard indexPath.row < hits.count else { return }
        let hit = hits[indexPath.row]
        let sheet = UIAlertController(title: hit.peerTitle, message: hit.text,
                                      preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "نسخ النص", style: .default) { _ in
            UIPasteboard.general.string = hit.text
        })
        if RafGramStore.shared.isOn(.downloadManager) && hit.kind == "message" {
            sheet.addAction(UIAlertAction(title: "تنزيل وسائط الرسالة", style: .default) { _ in
                RafGramDownloads.shared.enqueueTelegram(
                    peerId: hit.peerId, messageId: hit.messageId,
                    title: hit.text.isEmpty ? "وسائط من \(hit.peerTitle)" : hit.text)
            })
        }
        if RafGramStore.shared.isOn(.reminders) {
            sheet.addAction(UIAlertAction(title: "ذكّرني بهذه الرسالة بعد ساعة", style: .default) { _ in
                let reminder = RafGramReminder(
                    title: "تذكير برسالة", body: hit.text,
                    fireDate: Date().addingTimeInterval(3600),
                    peerId: hit.peerId, messageId: hit.messageId)
                RafGramReminders.shared.add(reminder) { _ in }
            })
        }
        if RafGramStore.shared.isOn(.templates) && !hit.text.isEmpty {
            sheet.addAction(UIAlertAction(title: "حفظ كقالب رد", style: .default) { _ in
                RafGramTemplates.shared.upsert(RafGramTemplate(
                    title: String(hit.text.prefix(30)), body: hit.text))
            })
        }
        sheet.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        sheet.popoverPresentationController?.sourceView = tableView.cellForRow(at: indexPath)
        present(sheet, animated: true)
    }
}

extension RafGramSuperSearchViewController: UISearchBarDelegate {
    public func searchBar(_ searchBar: UISearchBar, selectedScopeButtonIndexDidChange selectedScope: Int) {
        scope = RafGramSuperSearch.Scope.allCases[selectedScope]
        runSearch()
    }
}

// MARK: - Templates screen

public final class RafGramTemplatesViewController: UITableViewController {
    public init() {
        super.init(style: .insetGrouped)
        title = "قوالب الرد السريع"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        RafGramAccessibility.prepare(self)
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add, target: self, action: #selector(addTemplate))
        NotificationCenter.default.addObserver(
            self, selector: #selector(reload), name: .rafGramToolsChanged, object: nil)
    }

    @objc private func reload() { tableView.reloadData() }
    @objc private func addTemplate() { edit(nil) }

    private func edit(_ existing: RafGramTemplate?) {
        let alert = UIAlertController(
            title: existing == nil ? "قالب جديد" : "تعديل القالب",
            message: "متغيرات جاهزة: {الاسم} {التاريخ} {الوقت} {اليوم}",
            preferredStyle: .alert)
        alert.addTextField {
            $0.placeholder = "عنوان القالب"
            $0.text = existing?.title
        }
        alert.addTextField {
            $0.placeholder = "نص الرد"
            $0.text = existing?.body
        }
        alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        alert.addAction(UIAlertAction(title: "حفظ", style: .default) { _ in
            let title = alert.textFields?[0].text ?? ""
            let body = alert.textFields?[1].text ?? ""
            guard !body.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            var template = existing ?? RafGramTemplate(title: title, body: body)
            template.title = title.isEmpty ? String(body.prefix(30)) : title
            template.body = body
            RafGramTemplates.shared.upsert(template)
        })
        present(alert, animated: true)
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(RafGramTemplates.shared.all.count, 1)
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "اضغط القالب لنسخه جاهزاً للصق بأي محادثة، أو شاركه مباشرة."
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "t")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "t")
        let templates = RafGramTemplates.shared.all
        guard !templates.isEmpty else {
            cell.textLabel?.text = "لا قوالب بعد"
            cell.detailTextLabel?.text = "أضف أول قالب من +"
            cell.selectionStyle = .none
            return cell
        }
        let template = templates[indexPath.row]
        cell.textLabel?.text = template.title
        cell.detailTextLabel?.text = template.body
        cell.detailTextLabel?.numberOfLines = 2
        cell.selectionStyle = .default
        return cell
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let templates = RafGramTemplates.shared.all
        guard indexPath.row < templates.count else { return }
        let template = templates[indexPath.row]
        let rendered = template.rendered()
        let sheet = UIAlertController(title: template.title, message: rendered,
                                      preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "نسخ", style: .default) { _ in
            UIPasteboard.general.string = rendered
            RafGramTemplates.shared.noteUsed(id: template.id)
        })
        sheet.addAction(UIAlertAction(title: "مشاركة", style: .default) { _ in
            RafGramTemplates.shared.noteUsed(id: template.id)
            let share = UIActivityViewController(activityItems: [rendered],
                                                 applicationActivities: nil)
            share.popoverPresentationController?.sourceView = tableView.cellForRow(at: indexPath)
            self.present(share, animated: true)
        })
        sheet.addAction(UIAlertAction(title: "تعديل", style: .default) { _ in
            self.edit(template)
        })
        sheet.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        sheet.popoverPresentationController?.sourceView = tableView.cellForRow(at: indexPath)
        present(sheet, animated: true)
    }

    public override func tableView(_ tableView: UITableView,
                                   commit editingStyle: UITableViewCell.EditingStyle,
                                   forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }
        let templates = RafGramTemplates.shared.all
        guard indexPath.row < templates.count else { return }
        RafGramTemplates.shared.remove(id: templates[indexPath.row].id)
    }
}

// MARK: - Reminders screen

public final class RafGramRemindersViewController: UITableViewController {
    public init() {
        super.init(style: .insetGrouped)
        title = "التذكيرات"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func viewDidLoad() {
        super.viewDidLoad()
        RafGramAccessibility.prepare(self)
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add, target: self, action: #selector(addReminder))
        NotificationCenter.default.addObserver(
            self, selector: #selector(reload), name: .rafGramToolsChanged, object: nil)
    }

    @objc private func reload() { tableView.reloadData() }

    @objc private func addReminder() {
        let alert = UIAlertController(title: "تذكير جديد", message: nil,
                                      preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "بماذا أذكّرك؟" }
        alert.addAction(UIAlertAction(title: "إلغاء", style: .cancel))
        for (title, interval) in [("بعد ساعة", 3600.0), ("بعد ٣ ساعات", 10800.0),
                                  ("غداً بهذا الوقت", 86400.0)] {
            alert.addAction(UIAlertAction(title: title, style: .default) { _ in
                let text = alert.textFields?.first?.text ?? ""
                guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                let reminder = RafGramReminder(
                    title: "تذكير RafGram", body: text,
                    fireDate: Date().addingTimeInterval(interval))
                RafGramReminders.shared.add(reminder) { scheduled in
                    if !scheduled {
                        let error = UIAlertController(
                            title: "لم يُجدول التذكير",
                            message: "اسمح بإشعارات RafGram من إعدادات الجهاز حتى يصلك التذكير.",
                            preferredStyle: .alert)
                        error.addAction(UIAlertAction(title: "حسناً", style: .default))
                        self.present(error, animated: true)
                    }
                }
            })
        }
        present(alert, animated: true)
    }

    public override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        max(RafGramReminders.shared.all.count, 1)
    }

    public override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "تذكيرات محلية على جهازك فقط، تصلك كإشعار بوقتها."
    }

    public override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "r")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "r")
        let reminders = RafGramReminders.shared.all
        guard !reminders.isEmpty else {
            cell.textLabel?.text = "لا تذكيرات بعد"
            cell.detailTextLabel?.text = "أضف تذكيراً من + أو من نتيجة بحث"
            cell.selectionStyle = .none
            return cell
        }
        let reminder = reminders[indexPath.row]
        cell.textLabel?.text = reminder.body.isEmpty ? reminder.title : reminder.body
        cell.textLabel?.numberOfLines = 2
        let when = DateFormatter.localizedString(from: reminder.fireDate,
                                                 dateStyle: .medium, timeStyle: .short)
        cell.detailTextLabel?.text = reminder.done ? "تم · \(when)" : when
        cell.textLabel?.textColor = reminder.done ? .secondaryLabel : .label
        cell.accessoryType = reminder.done ? .checkmark : .none
        cell.selectionStyle = .default
        return cell
    }

    public override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let reminders = RafGramReminders.shared.all
        guard indexPath.row < reminders.count else { return }
        let reminder = reminders[indexPath.row]
        if !reminder.done {
            RafGramReminders.shared.markDone(id: reminder.id)
        }
    }

    public override func tableView(_ tableView: UITableView,
                                   commit editingStyle: UITableViewCell.EditingStyle,
                                   forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete else { return }
        let reminders = RafGramReminders.shared.all
        guard indexPath.row < reminders.count else { return }
        RafGramReminders.shared.remove(id: reminders[indexPath.row].id)
    }
}
