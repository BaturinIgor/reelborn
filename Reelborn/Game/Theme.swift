import SpriteKit
import UIKit

enum Theme {
    static let title = "YesevaOne-Regular"
    static let number = "Nunito-Black"

    static let gold = UIColor(red: 0.98, green: 0.82, blue: 0.45, alpha: 1)
    static let cream = UIColor(red: 1.0, green: 0.95, blue: 0.85, alpha: 1)
    static let ink = UIColor(red: 0.07, green: 0.05, blue: 0.10, alpha: 1)
    static let damage = UIColor(red: 1.0, green: 0.36, blue: 0.28, alpha: 1)
    static let heal = UIColor(red: 0.45, green: 0.95, blue: 0.50, alpha: 1)
    static let block = UIColor(red: 0.50, green: 0.78, blue: 1.0, alpha: 1)
    static let poison = UIColor(red: 0.62, green: 0.95, blue: 0.30, alpha: 1)
    static let burn = UIColor(red: 1.0, green: 0.62, blue: 0.20, alpha: 1)
    static let fate = UIColor(red: 0.78, green: 0.62, blue: 1.0, alpha: 1)
    static let dim = UIColor(white: 0.6, alpha: 1)

    /// Text with a dark outline so it reads on any background (never "…": callers fit by scaling).
    static func label(_ text: String, size: CGFloat, font: String = number, color: UIColor = cream,
                      stroke: CGFloat = 4, strokeColor: UIColor = ink) -> SKLabelNode {
        let l = SKLabelNode()
        set(l, text, size: size, font: font, color: color, stroke: stroke, strokeColor: strokeColor)
        l.verticalAlignmentMode = .center
        l.horizontalAlignmentMode = .center
        return l
    }

    static func set(_ l: SKLabelNode, _ text: String, size: CGFloat, font: String = number, color: UIColor = cream,
                    stroke: CGFloat = 4, strokeColor: UIColor = ink) {
        let f = UIFont(name: font, size: size) ?? UIFont.systemFont(ofSize: size, weight: .black)
        let p = NSMutableParagraphStyle(); p.alignment = .center
        l.attributedText = NSAttributedString(string: text, attributes: [
            .font: f, .foregroundColor: color, .strokeColor: strokeColor,
            .strokeWidth: -min(7, stroke * 40 / max(size, 1)), .paragraphStyle: p,
        ])
    }

    /// Shrink a label until it fits `width` (no truncation, text stays whole).
    static func fit(_ l: SKLabelNode, width: CGFloat) {
        l.setScale(1)
        let w = l.frame.width
        if w > width, w > 0 { l.setScale(width / w) }
    }
}
