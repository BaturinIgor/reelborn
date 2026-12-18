import SpriteKit
import UIKit

enum Theme {
    static let title = "CormorantSC-Bold"
    static let number = "AlegreyaSC-Black"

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
                      stroke: CGFloat = 4, strokeColor: UIColor = ink) -> OutlinedLabel {
        let l = OutlinedLabel()
        set(l, text, size: size, font: font, color: color, stroke: stroke, strokeColor: strokeColor)
        l.verticalAlignmentMode = .center
        l.horizontalAlignmentMode = .center
        return l
    }

    static func set(_ l: SKLabelNode, _ text: String, size: CGFloat, font: String = number, color: UIColor = cream,
                    stroke: CGFloat = 4, strokeColor: UIColor = ink) {
        let name = UIFont(name: font, size: size) != nil ? font : "AvenirNext-Heavy"
        l.text = text
        l.fontName = name
        l.fontSize = size
        l.fontColor = color
        if let o = l as? OutlinedLabel { o.outline(width: min(stroke * 0.5, size * 0.12), color: strokeColor) }
    }

    /// Splits text into lines no wider than `width`, measured with the real font.
    /// Break points come from the system line breaker, so CJK and Thai (no spaces) wrap too.
    static func wrap(_ text: String, font: String, size: CGFloat, width: CGFloat) -> [String] {
        let f = UIFont(name: font, size: size) ?? UIFont.systemFont(ofSize: size, weight: .heavy)
        func w(_ s: String) -> CGFloat { (s as NSString).size(withAttributes: [.font: f]).width }
        func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
        var lines: [String] = [], cur = ""
        for unit in breakUnits(text) {
            let next = cur + unit
            if trim(cur).isEmpty || w(trim(next)) <= width { cur = next }
            else { lines.append(trim(cur)); cur = String(unit.drop(while: { $0 == " " })) }
        }
        if !trim(cur).isEmpty { lines.append(trim(cur)) }
        return lines
    }

    /// Pieces of `text` between legal line-break points (each piece keeps its trailing spaces).
    static func breakUnits(_ text: String) -> [String] {
        let s = text as NSString
        guard s.length > 0 else { return [] }
        let tok = CFStringTokenizerCreate(nil, text as CFString, CFRange(location: 0, length: s.length),
                                          CFOptionFlags(kCFStringTokenizerUnitLineBreak), nil)
        var starts: [Int] = []
        while CFStringTokenizerAdvanceToNextToken(tok) != [] {
            let r = CFStringTokenizerGetCurrentTokenRange(tok)
            if r.location != kCFNotFound { starts.append(r.location) }
        }
        if starts.isEmpty { return text.split(separator: " ", omittingEmptySubsequences: false).map { $0 + " " } }
        starts[0] = 0
        return starts.indices.map { i in
            let end = i + 1 < starts.count ? starts[i + 1] : s.length
            return s.substring(with: NSRange(location: starts[i], length: end - starts[i]))
        }
    }

    /// Centered multi-line text block; the first line's centre is at y = 0, lines go down.
    /// Shrinks the font (down to 70%) to keep within `maxLines`.
    static func paragraph(_ text: String, size: CGFloat, font: String = number, color: UIColor = cream, stroke: CGFloat = 2.5,
                          width: CGFloat, maxLines: Int = 3) -> SKNode {
        var sz = size
        var lines = wrap(text, font: font, size: sz, width: width)
        // Shrink to keep within maxLines, but never drop words: past 60% the block just gets taller.
        while lines.count > maxLines && sz > size * 0.6 { sz -= 0.5; lines = wrap(text, font: font, size: sz, width: width) }
        let n = SKNode()
        for (i, l) in lines.enumerated() {
            let t = label(l, size: sz, font: font, color: color, stroke: stroke)
            t.position = CGPoint(x: 0, y: -CGFloat(i) * sz * 1.22)
            fit(t, width: width)
            n.addChild(t)
        }
        return n
    }

    /// Shrink a label until it fits `width` (no truncation, text stays whole).
    static func fit(_ l: SKLabelNode, width: CGFloat) {
        l.setScale(1)
        let w = l.frame.width
        if w > width, w > 0 { l.setScale(width / w) }
    }
}

/// SKLabelNode with a dark outline made of 8 offset copies behind it.
/// (Attributed text with a stroke renders clipped on iOS 18+, so plain labels are stacked instead.)
final class OutlinedLabel: SKLabelNode {
    private var copies: [SKLabelNode] = []
    private var outlineWidth: CGFloat = 0
    private var outlineColor: UIColor = Theme.ink

    override var text: String? { didSet { sync() } }
    override var fontName: String? { didSet { sync() } }
    override var fontSize: CGFloat { didSet { sync() } }
    override var horizontalAlignmentMode: SKLabelHorizontalAlignmentMode { didSet { sync() } }
    override var verticalAlignmentMode: SKLabelVerticalAlignmentMode { didSet { sync() } }
    override var numberOfLines: Int { didSet { sync() } }
    override var preferredMaxLayoutWidth: CGFloat { didSet { sync() } }

    func outline(width: CGFloat, color: UIColor) {
        outlineWidth = width; outlineColor = color
        if copies.isEmpty {
            for _ in 0..<8 { let c = SKLabelNode(); c.zPosition = -0.1; copies.append(c); addChild(c) }
        }
        sync()
    }

    private func sync() {
        for (i, c) in copies.enumerated() {
            let a = CGFloat(i) * .pi / 4
            c.text = text; c.fontName = fontName; c.fontSize = fontSize; c.fontColor = outlineColor
            c.horizontalAlignmentMode = horizontalAlignmentMode
            c.verticalAlignmentMode = verticalAlignmentMode
            c.numberOfLines = numberOfLines; c.preferredMaxLayoutWidth = preferredMaxLayoutWidth
            c.lineBreakMode = .byWordWrapping
            c.position = CGPoint(x: cos(a) * outlineWidth, y: sin(a) * outlineWidth)
            c.isHidden = outlineWidth <= 0
        }
    }
}
