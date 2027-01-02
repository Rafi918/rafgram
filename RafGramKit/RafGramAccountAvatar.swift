import UIKit

enum RafGramAccountAvatar {
    static func image(initials: String) -> UIImage {
        let size = CGSize(width: 36, height: 36)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            UIColor.systemGreen.setFill()
            UIBezierPath(ovalIn: CGRect(origin: .zero, size: size)).fill()
            let text = initials.isEmpty ? "؟" : initials
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.preferredFont(forTextStyle: .headline),
                .foregroundColor: UIColor.white,
            ]
            let drawn = (text as NSString).size(withAttributes: attrs)
            let origin = CGPoint(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2)
            (text as NSString).draw(at: origin, withAttributes: attrs)
        }
    }
}
