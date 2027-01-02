// RafGram — local privacy helpers: clean links, photo metadata strip,
// and a biometric/passcode gate for vault export and active sessions.

import Foundation
import ImageIO
import UIKit

public enum RafGramLinks {
    private static let trackingKeys: Set<String> = [
        "utm_source", "utm_medium", "utm_campaign", "utm_term", "utm_content",
        "utm_id", "fbclid", "gclid", "igshid", "igsh", "si", "mc_cid", "mc_eid",
        "yclid", "msclkid", "_ga", "vero_id", "wickedid"
    ]

    /// Removes common tracking query items from every http(s) URL in text.
    public static func clean(_ text: String) -> String {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return text
        }
        let ns = text as NSString
        let matches = detector.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }
        var result = text
        for match in matches.reversed() {
            guard let url = match.url, var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { continue }
            let kept = (comps.queryItems ?? []).filter { item in
                !trackingKeys.contains(item.name.lowercased())
            }
            comps.queryItems = kept.isEmpty ? nil : kept
            guard let cleaned = comps.string else { continue }
            if let range = Range(match.range, in: result) {
                result.replaceSubrange(range, with: cleaned)
            }
        }
        return result
    }
}

public enum RafGramExifStrip {
    /// Re-encodes image bytes without GPS / camera metadata. Returns the
    /// original data when the payload is not a rewritable image.
    public static func strip(_ data: Data) -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let type = CGImageSourceGetType(source) else {
            return data
        }
        let output = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(output, type, 1, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return data
        }
        // Re-encode pixels only. Passing a null metadata dictionary is not
        // a documented strip; omitting properties drops GPS/camera tags.
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return data }
        return output as Data
    }
}

public enum RafGramBiometricGate {
    /// Runs `work` only after device authentication when the vault lock
    /// switch is on. Completion always hops to the main queue.
    public static func run(reason: String, work: @escaping () -> Void) {
        let account = Int64(RafGramStore.shared.accountKey) ?? 0
        guard RafGramStore.shared.isOn(.biometricVault, accountPeerId: account) else {
            DispatchQueue.main.async(execute: work)
            return
        }
        // No device lock and no fallback PIN: do not trap the vault.
        guard RafGramWave2.canAuthenticate || RafGramWave2.hasFallbackPIN else {
            DispatchQueue.main.async(execute: work)
            return
        }
        RafGramWave2.authenticate(reason: reason) { ok in
            if ok { work() }
        }
    }
}
