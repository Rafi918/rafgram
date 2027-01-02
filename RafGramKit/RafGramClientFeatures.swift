// RafGram — client-side feature helpers: on-device voice text, unread
// reminders, decoy vault, and export redaction. No network calls.

import Foundation
import Speech
import UIKit
import UserNotifications

public enum RafGramVoiceText {
    public static func transcribe(path: String, completion: @escaping (String?) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            guard status == .authorized,
                  let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ar-SA")) ?? SFSpeechRecognizer(),
                  recognizer.isAvailable else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            let request = SFSpeechURLRecognitionRequest(url: URL(fileURLWithPath: path))
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = false
            recognizer.recognitionTask(with: request) { result, error in
                guard error == nil, let result, result.isFinal else {
                    if error != nil { DispatchQueue.main.async { completion(nil) } }
                    return
                }
                let text = result.bestTranscription.formattedString
                DispatchQueue.main.async { completion(text.isEmpty ? nil : text) }
            }
        }
    }

    public static func present(path: String) {
        transcribe(path: path) { text in
            guard let top = topController() else { return }
            let alert = UIAlertController(
                title: "النص",
                message: text ?? "تعذّر التحويل على الجهاز",
                preferredStyle: .alert)
            if let text {
                alert.addAction(UIAlertAction(title: "نسخ", style: .default) { _ in
                    UIPasteboard.general.string = text
                })
            }
            alert.addAction(UIAlertAction(title: "حسناً", style: .cancel))
            let show: (String?) -> Void = { translated in
                if let translated, !translated.isEmpty {
                    alert.message = (text ?? "") + "\n\n" + translated
                }
                top.present(alert, animated: true)
            }
            if let text,
               RafGramStore.shared.isOn(.translateVoiceMessages),
               RafGramStore.shared.isOn(.translation),
               RafGramTranslate.shouldTranslate(text) {
                let prefs = RafGramTranslate.prefs()
                RafGramTranslate.translate(texts: [text], from: RafGramTranslate.detect(text), to: prefs.targetLang, iraqi: prefs.iraqiStyle, allowCloud: false) { translated in
                    DispatchQueue.main.async { show(translated?.first) }
                }
            } else {
                show(nil)
            }
        }
    }

    private static func topController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

public enum RafGramUnreadReminder {
    private static var scheduled = false

    /// Called from the chat-list hook with the current unread chat count.
    public static func note(unreadChats: Int, accountPeerId: Int64) {
        guard RafGramStore.shared.isOn(.unreadReminder, accountPeerId: accountPeerId) else {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rafgram.unread"])
            scheduled = false
            return
        }
        guard unreadChats > 0 else {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rafgram.unread"])
            scheduled = false
            return
        }
        guard !scheduled else { return }
        scheduled = true
        let prefs = RafGramWave3.UnreadReminderPrefs()
        let content = UNMutableNotificationContent()
        content.title = "رسائل غير مقروءة"
        content.body = "عندك محادثات غير مقروءة"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Double(max(1, prefs.minutes)) * 60, repeats: false)
        let request = UNNotificationRequest(identifier: "rafgram.unread", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }
}

public enum RafGramDecoyVault {
    public static var unlockedDecoy = false

    public static func unlockIfDecoy(_ pin: String, accountKey: String) -> Bool {
        guard RafGramStore.shared.isOn(.decoyPIN, accountKey: accountKey),
              RafGramWave3.isDecoyPIN(pin, accountKey: accountKey) else { return false }
        unlockedDecoy = true
        return true
    }

    public static func clear() { unlockedDecoy = false }
}

public enum RafGramExport {
    public static func text(_ raw: String, accountPeerId: Int64) -> String {
        RafGramStore.shared.isOn(.exportRedaction, accountPeerId: accountPeerId) ? RafGramWave3.redact(raw) : raw
    }
}
