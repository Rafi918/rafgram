import Foundation

/// Decision for the in-place «محذوفة» badge. A message is marked only
/// when a real server delete update named that cloud message. Local
/// history holes, cache trimming, scroll windows, re-fetch replacement,
/// and secret chats never qualify.
public enum RafGramDeletedMark {
    public static func shouldMark(
        keepDeleted: Bool,
        isSecretChat: Bool,
        isCloudMessage: Bool,
        isIncomingFromOther: Bool,
        alreadyMarked: Bool,
        fromServerDeleteUpdate: Bool
    ) -> Bool {
        guard fromServerDeleteUpdate else { return false }
        guard keepDeleted else { return false }
        guard !isSecretChat else { return false }
        guard isCloudMessage else { return false }
        guard isIncomingFromOther else { return false }
        guard !alreadyMarked else { return false }
        return true
    }

    /// The server returned this id again, so it was not deleted.
    public static func shouldClear(serverReturnedMessage: Bool, isMarked: Bool) -> Bool {
        return serverReturnedMessage && isMarked
    }
}
