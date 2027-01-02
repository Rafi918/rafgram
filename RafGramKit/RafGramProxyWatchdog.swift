// RafGram — anti-stuck-"Updating" watchdog.
// Watches connection state fed by upstream hooks; when the client sits in
// "updating/connecting" with no progress, it escalates: soft reset of the
// network session, then proxy failover, with exponential backoff so it can
// never loop. All actions are injected closures wired by the patch hooks.

import Foundation

public final class RafGramProxyWatchdog {
    public static let shared = RafGramProxyWatchdog()

    /// Wired by upstream patch: restart MTProto session without dropping auth.
    public var softReset: (() -> Void)?
    /// Wired by upstream patch: advance to next configured proxy (or direct).
    public var failoverToNextPath: (() -> Void)?
    /// Wired by upstream patch: current path label for diagnostics.
    public var currentPathLabel: (() -> String?)?

    private var timer: Timer?
    private var stuckSince: Date?
    private var lastProgressAt = Date()
    private var escalation = 0
    private var nextActionAt = Date.distantPast
    private let lock = NSLock()

    public private(set) var lastActionAr: String?
    public private(set) var lastActionAt: Date?

    private init() {}

    public func start() {
        lock.lock(); defer { lock.unlock() }
        guard timer == nil else { return }
        let t = Timer(timeInterval: 5.0, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 2.0
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func stop() {
        lock.lock(); defer { lock.unlock() }; timer?.invalidate(); timer = nil
    }

    /// Upstream hook: connection became healthy / received data.
    public func noteProgress() {
        lock.lock()
        lastProgressAt = Date(); stuckSince = nil; escalation = 0
        lock.unlock()
    }

    /// Upstream hook: UI shows Updating/Connecting.
    public func noteUpdating() {
        lock.lock()
        if stuckSince == nil { stuckSince = Date() }
        lock.unlock()
    }

    private func tick() {
        guard RafGramStore.shared.isOn(.proxyWatchdog) else { return }
        lock.lock()
        let now = Date()
        let stuckFor = stuckSince.map { now.timeIntervalSince($0) } ?? 0
        let silentFor = now.timeIntervalSince(lastProgressAt)
        let due = now >= nextActionAt
        var action: (() -> Void)?
        var label: String?
        // Stuck on Updating >15s with >8s of silence: act, backing off.
        if stuckFor > 15 && silentFor > 8 && due {
            escalation += 1
            let backoff = min(120.0, pow(2.0, Double(escalation)) * 10.0)
            nextActionAt = now.addingTimeInterval(backoff)
            if escalation % 2 == 1 {
                action = softReset; label = "أعدنا ضبط الاتصال"
            } else {
                action = failoverToNextPath; label = "بدّلنا مسار البروكسي"
            }
            stuckSince = now
            lastActionAr = label; lastActionAt = now
        }
        let healthy = stuckSince == nil && silentFor < 30
        lock.unlock()
        action?()
        // A healthy connection does not probe Direct. The probe briefly
        // drops the active proxy, so it runs only after the path looks stuck.
        if !healthy {
            RafGramProxyPool.shared.considerDirectFailback()
        }
    }
}
