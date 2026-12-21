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

    private static var resolvedCache: [String: String] = [:]
    static func resolved(_ font: String) -> String {
        if let r = resolvedCache[font] { return r }
        let r: String
        if let s = scriptFont, UIFont(name: s, size: 12) != nil { r = s }
        else { r = UIFont(name: font, size: 12) != nil ? font : "AvenirNext-Heavy" }
        resolvedCache[font] = r
        return r
    }

    /// R11: pure numbers ("720/720", "×3", "+12") keep the game's own digits in every language; in Japanese,
    /// Korean, Chinese and Thai they were drawn in the system font next to painted frames.
    private static let numberScalars = Set("0123456789/+-−×%.,: ".unicodeScalars)
    static func isNumeric(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy { numberScalars.contains($0) }
    }
    private static func own(_ font: String) -> String { UIFont(name: font, size: 12) != nil ? font : "AvenirNext-Heavy" }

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
        let name = scriptFont != nil && isNumeric(text) ? own(font) : resolved(font)
        l.text = text
        l.fontName = name
        l.fontSize = size
        l.fontColor = color
        if let o = l as? OutlinedLabel { o.outline(width: min(stroke * 0.5, size * 0.09), color: strokeColor) }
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
        // Never break inside a word ("HIEROPHA / NT", "Verkauf / t"): a word that cannot fit on its own line
        // shrinks below the usual floor instead, and a single word is never wrapped at all.
        let text = l.text ?? ""
        let words = text.split(whereSeparator: { $0 == " " || $0 == "\n" })
        if words.count <= 1 && text.count <= 18 && text.unicodeScalars.allSatisfy({ $0.value < 0x0E00 }) { l.setScale(k); return }   // one word; CJK/Thai sentences still wrap
        let longest = words.count <= 1 ? 0 : CGFloat(words.map(\.count).max() ?? 1) / CGFloat(max(1, text.count)) * w * 1.08
        let scale = min(floorK, width / max(1, longest))
        l.setScale(scale)
        l.lineBreakMode = .byWordWrapping
        l.numberOfLines = 0
        l.preferredMaxLayoutWidth = width / scale
        if l.userData == nil { l.userData = [:] }
        l.userData?["fitWrapped"] = true
    }
}

/// Outlined text drawn ONCE into cached textures (outline + white fill tinted by fontColor) and shown as two
/// sprites. The old version stacked 9 SKLabelNodes and re-rasterised all of them on every property change, which
/// cost hundreds of CoreText passes per hit and made the phone lag and heat up (Igor's playtest, Dec 19).
/// The label itself never draws glyphs (super.text stays nil); `frame` reports the text box like SKLabelNode did.
final class OutlinedLabel: SKLabelNode {
    private var _text: String?
    private var outlineWidth: CGFloat = 0
    private var outlineColor: UIColor = Theme.ink
    private let strokeSprite = SKSpriteNode()
    private let fillSprite = SKSpriteNode()
    private var dirty = false
    private var scheduled = false
    private var box = CGRect.zero        // text box relative to the node origin, unscaled

    private static let cache: NSCache<NSString, Pair> = { let c = NSCache<NSString, Pair>(); c.countLimit = 600; return c }()
    final class Pair { let fill: SKTexture; let stroke: SKTexture?; let size: CGSize; let pad: CGFloat; let ascent: CGFloat
        init(_ f: SKTexture, _ s: SKTexture?, _ z: CGSize, _ p: CGFloat, _ a: CGFloat) { fill = f; stroke = s; size = z; pad = p; ascent = a } }

    override init() {
        super.init()
        strokeSprite.zPosition = -0.1
        fillSprite.colorBlendFactor = 1
        addChild(strokeSprite); addChild(fillSprite)
    }
    required init?(coder: NSCoder) { fatalError() }

    override var text: String? { get { _text } set { if newValue != _text { _text = newValue; invalidate() } } }
    override var fontName: String? { didSet { if fontName != oldValue { invalidate() } } }
    override var fontSize: CGFloat { didSet { if fontSize != oldValue { invalidate() } } }
    override var fontColor: UIColor? { didSet { fillSprite.color = fontColor ?? .white } }
    override var horizontalAlignmentMode: SKLabelHorizontalAlignmentMode { didSet { invalidate() } }
    override var verticalAlignmentMode: SKLabelVerticalAlignmentMode { didSet { invalidate() } }
    override var numberOfLines: Int { didSet { if numberOfLines != oldValue { invalidate() } } }
    override var preferredMaxLayoutWidth: CGFloat { didSet { if preferredMaxLayoutWidth != oldValue { invalidate() } } }

    func outline(width: CGFloat, color: UIColor) {
        let w = width
        if w != outlineWidth || color != outlineColor { outlineWidth = w; outlineColor = color; invalidate() }
    }

    override var frame: CGRect {
        flush()
        return CGRect(x: position.x + box.minX * xScale, y: position.y + box.minY * yScale,
                      width: box.width * abs(xScale), height: box.height * abs(yScale))
    }

    private func invalidate() {
        dirty = true
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async { [weak self] in self?.scheduled = false; self?.flush() }
    }

    private func flush() {
        guard dirty else { return }
        dirty = false
        guard let t = _text, !t.isEmpty, let name = fontName,
              let font = UIFont(name: name, size: fontSize) ?? UIFont(name: "AvenirNext-Heavy", size: fontSize) else {
            strokeSprite.texture = nil; fillSprite.texture = nil; strokeSprite.size = .zero; fillSprite.size = .zero; box = .zero; return
        }
        let wrapW: CGFloat = (numberOfLines == 0 && preferredMaxLayoutWidth > 0) ? preferredMaxLayoutWidth : 0
        let align = horizontalAlignmentMode
        let key = "\(t)|\(name)|\(fontSize)|\(outlineWidth)|\(outlineColor.hashValue)|\(wrapW)|\(align.rawValue)" as NSString
        let p: Pair
        if let c = Self.cache.object(forKey: key) { p = c } else { p = Self.render(t, font, wrapW, align, outlineWidth, outlineColor); Self.cache.setObject(p, forKey: key) }
        fillSprite.texture = p.fill; fillSprite.size = p.size
        strokeSprite.texture = p.stroke; strokeSprite.size = p.stroke == nil ? .zero : p.size
        strokeSprite.isHidden = p.stroke == nil
        fillSprite.color = fontColor ?? .white
        let tw = p.size.width - 2 * p.pad, th = p.size.height - 2 * p.pad
        let bx: CGFloat
        switch horizontalAlignmentMode { case .left: bx = 0; case .right: bx = -tw; default: bx = -tw / 2 }
        let by: CGFloat
        switch verticalAlignmentMode {
        case .top: by = -th
        case .bottom: by = 0
        case .baseline: by = -(th - p.ascent)    // first line's baseline at y = 0
        default: by = -th / 2
        }
        box = CGRect(x: bx, y: by, width: tw, height: th)
        let c = CGPoint(x: bx + tw / 2, y: by + th / 2)
        fillSprite.position = c; strokeSprite.position = c
    }

    private static func render(_ t: String, _ font: UIFont, _ wrapW: CGFloat, _ align: SKLabelHorizontalAlignmentMode,
                               _ ow: CGFloat, _ oc: UIColor) -> Pair {
        let para = NSMutableParagraphStyle()
        para.alignment = align == .left ? .left : (align == .right ? .right : .center)
        para.lineBreakMode = .byWordWrapping
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: para, .foregroundColor: UIColor.white]
        let ns = t as NSString
        let maxW = wrapW > 0 ? wrapW : 10_000
        var r = ns.boundingRect(with: CGSize(width: maxW, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading],
                                attributes: attrs, context: nil)
        r.size = CGSize(width: ceil(r.width), height: ceil(r.height))
        let pad = ceil(ow) + 2
        let size = CGSize(width: r.width + 2 * pad, height: r.height + 2 * pad)
        let fmt = UIGraphicsImageRendererFormat.default()
        let textRect = CGRect(x: pad, y: pad, width: r.width, height: r.height)
        let fill = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in ns.draw(with: textRect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil) }
        var stroke: SKTexture? = nil
        if ow > 0 {
            // One stroked pass instead of 12 offset copies (R8 perf: every new number cost 13 text layouts).
            // strokeWidth is a percentage of the font size and straddles the glyph edge, so 2×ow shows ow outside.
            var sa = attrs; sa[.foregroundColor] = oc; sa[.strokeColor] = oc
            sa[.strokeWidth] = 200 * ow / max(1, font.pointSize)
            let img = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
                ctx.cgContext.setLineJoin(.round); ctx.cgContext.setLineCap(.round)
                ns.draw(with: textRect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: sa, context: nil)
            }
            stroke = SKTexture(image: img)
        }
        return Pair(SKTexture(image: fill), stroke, size, pad, ceil(font.ascender))
    }
}
