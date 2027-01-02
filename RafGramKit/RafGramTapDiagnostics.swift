// Privacy-safe tap-path breadcrumbs. Off unless the hidden Diagnostics
// switch is on. Logs step names and booleans only: no peer names, no
// message text, no peer ids.

import Foundation
import os

public enum RafGramTapDiagnostics {
    public static let defaultsKey = "rafgram.diagnostics.tap"

    private static let logger = Logger(subsystem: "me.devrafi.rafgram", category: "tap")

    public static var isEnabled: Bool {
        get { RafGramDefaults.shared.bool(forKey: defaultsKey) }
        set { RafGramDefaults.shared.set(newValue, forKey: defaultsKey) }
    }

    /// `step` is a fixed token such as "list.activate". `detail` may only
    /// carry flags and counts, never names or message contents.
    public static func log(_ step: String, _ detail: String = "") {
        guard isEnabled else { return }
        if detail.isEmpty {
            logger.info("\(step, privacy: .public)")
        } else {
            logger.info("\(step, privacy: .public) \(detail, privacy: .public)")
        }
    }
}
