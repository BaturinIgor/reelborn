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

    /// No text in the game is drawn smaller than this (12 pt on the smallest iPhone; Igor's rule).
    static var minText: CGFloat = 12

    /// Cormorant/Alegreya have no CJK or Thai glyphs: mixing them with system fallback glyphs gives tiny
    /// small-caps digits on a different baseline, so those languages use a matching system font for everything.
    static let scriptFont: String? = {
        switch Loc.lang {
        case "ja": return "HiraginoSans-W7"
        case "ko": return "AppleSDGothicNeo-Heavy"
        case "zh-Hans": return "PingFangSC-Semibold"
        case "zh-Hant": return "PingFangTC-Semibold"
        case "th": return "Thonburi-Bold"
        default: return nil
        }
    }()

    static func resolved(_ font: String) -> String {
        if let s = scriptFont, UIFont(name: s, size: 12) != nil { return s }
        return UIFont(name: font, size: 12) != nil ? font : "AvenirNext-Heavy"
    }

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
        let size = max(minText, size)
        let name = resolved(font)
        l.text = text
        l.fontName = name
        l.fontSize = size
        l.fontColor = color
        if let o = l as? OutlinedLabel { o.outline(width: min(stroke * 0.5, size * 0.12), color: strokeColor) }
    }

    /// Splits text into lines no wider than `width`, measured with the real font.
    /// Break points come from the system line breaker, so CJK and Thai (no spaces) wrap too.
    static func wrap(_ text: String, font: String, size: CGFloat, width: CGFloat) -> [String] {
        let f = UIFont(name: resolved(font), size: max(minText, size)) ?? UIFont.systemFont(ofSize: size, weight: .heavy)
        func w(_ s: String) -> CGFloat { (s as NSString).size(withAttributes: [.font: f]).width }
        func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
        var lines: [String] = [], cur = ""
        for unit in breakUnits(text) {
            let next = cur + unit
            if trim(cur).isEmpty || w(trim(next)) <= width { cur = next }
            else { lines.append(trim(cur)); cur = String(unit.drop(while: { $0 == " " })) }
        }
        if !trim(cur).isEmpty { lines.append(trim(cur)) }
        return tidy(lines)
    }

    /// Line-break etiquette: no line starts with closing punctuation (CJK kinsoku), and the last line
    /// is never a lone orphan ("1", "撃。"): one more piece moves down from the line above.
    static func tidy(_ input: [String]) -> [String] {
        var lines = input
        let noStart: Set<Character> = ["。", "、", "」", "』", "）", ")", "，", "！", "？", "・", ".", ",", "!", "?", ":", ";", "ー", "々"]
        var i = 1
        while i < lines.count {
            while let c = lines[i].first, noStart.contains(c) {
                lines[i - 1].append(c); lines[i].removeFirst()
            }
            if lines[i].trimmingCharacters(in: .whitespaces).isEmpty { lines.remove(at: i) } else { i += 1 }
        }
        if lines.count >= 2, lines[lines.count - 1].count <= 2 {
            let prevUnits = breakUnits(lines[lines.count - 2])
            if prevUnits.count >= 2, let last = prevUnits.last {
                lines[lines.count - 2] = prevUnits.dropLast().joined().trimmingCharacters(in: .whitespaces)
                lines[lines.count - 1] = last.trimmingCharacters(in: .whitespaces) + (last.hasSuffix(" ") ? " " : "") + lines[lines.count - 1]
            }
        }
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
    /// Shrinks the font (down to 80%, never under 12 pt) to keep within `maxLines`; past that it grows taller.
    static func paragraph(_ text: String, size: CGFloat, font: String = number, color: UIColor = cream, stroke: CGFloat = 2.5,
                          width: CGFloat, maxLines: Int = 3) -> SKNode {
        var sz = size
        var lines = wrap(text, font: font, size: sz, width: width)
        // Shrink to keep within maxLines, but never drop words: past 80% the block just gets taller.
        while lines.count > maxLines && sz > max(minText, size * 0.8) { sz -= 0.5; lines = wrap(text, font: font, size: sz, width: width) }
        sz = max(minText, sz)
        let n = SKNode()
        for (i, l) in lines.enumerated() {
            let t = label(l, size: sz, font: font, color: color, stroke: stroke)
            t.position = CGPoint(x: 0, y: -CGFloat(i) * sz * 1.22)
            fit(t, width: width)
            n.addChild(t)
        }
        return n
    }

    /// `text` wrapped at `width`, capped at `maxLines`: past the cap whole sentences are dropped from the end
    /// (never a cut word, never "…"); only a single over-long sentence is cut at a line break.
    static func capped(_ text: String, font: String = number, size: CGFloat, width: CGFloat, maxLines: Int) -> [String] {
        let cap = max(1, maxLines)
        let all = wrap(text, font: font, size: size, width: width)
        guard all.count > cap else { return all }
        let parts = sentences(text)
        if parts.count > 1 {
            for k in stride(from: parts.count - 1, through: 1, by: -1) {
                let t = parts.prefix(k).joined().trimmingCharacters(in: .whitespaces)
                let l = wrap(t, font: font, size: size, width: width)
                if l.count <= cap { return l }
            }
        }
        return Array(all.prefix(cap))
    }

    /// Splits text after sentence ends (". ", "! ", "? ", and CJK 。！？).
    static func sentences(_ text: String) -> [String] {
        var out: [String] = [], cur = ""
        var pendingEnd = false
        for ch in text {
            if pendingEnd {
                pendingEnd = false
                if ch == " " { cur.append(ch); out.append(cur); cur = ""; continue }
            }
            cur.append(ch)
            if "。！？".contains(ch) { out.append(cur); cur = "" }
            else if ".!?".contains(ch) { pendingEnd = true }
        }
        if !cur.trimmingCharacters(in: .whitespaces).isEmpty { out.append(cur) }
        return out
    }

    /// Ready-made lines as a centered block (first line's centre at y = 0, lines go down), like `paragraph`.
    static func block(_ lines: [String], size: CGFloat, font: String = number, color: UIColor = cream, stroke: CGFloat = 2.5,
                      width: CGFloat) -> SKNode {
        let sz = max(minText, size)
        let n = SKNode()
        for (i, l) in lines.enumerated() {
            let t = label(l, size: sz, font: font, color: color, stroke: stroke)
            t.position = CGPoint(x: 0, y: -CGFloat(i) * sz * 1.22)
            fit(t, width: width)
            n.addChild(t)
        }
        return n
    }

    /// Shrink a label until it fits `width` (no truncation, text stays whole), but never below
    /// `minText`: text that is still too wide at 12 pt wraps onto more lines instead.
    static func fit(_ l: SKLabelNode, width: CGFloat) {
        l.setScale(1)
        guard width > 0 else { return }
        // A label wrapped by an earlier fit is measured again on one line.
        if l.preferredMaxLayoutWidth > 0 && l.numberOfLines == 0 && l.userData?["fitWrapped"] != nil {
            l.numberOfLines = 1; l.preferredMaxLayoutWidth = 0
            l.userData?["fitWrapped"] = nil
        }
        let w = l.frame.width
        guard w > width, w > 0 else { return }
        let floorK = min(1, minText / max(1, l.fontSize))
        let k = width / w
        if k >= floorK { l.setScale(k); return }
        l.setScale(floorK)
        l.lineBreakMode = .byWordWrapping
        l.numberOfLines = 0
        l.preferredMaxLayoutWidth = width / floorK
        if l.userData == nil { l.userData = [:] }
        l.userData?["fitWrapped"] = true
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
