// RafGram — Arabic plural forms for counts shown in Settings.
import Foundation

public enum RafGramArabicPlurals {
    public static func items(_ n: Int) -> String {
        switch n {
        case 0: return "لا عناصر"
        case 1: return "عنصر واحد"
        case 2: return "عنصران"
        case 3...10: return "\(n) عناصر"
        default: return "\(n) عنصراً"
        }
    }
}
