import SpriteKit

/// A tappable sprite with an optional caption. Presses scale down a little; disabled = greyed (not hidden).
final class ButtonNode: SKSpriteNode {
    var action: (() -> Void)?
    let caption = OutlinedLabel()
    var isEnabled = true { didSet { refresh() } }
    private var art: String
    private var artDisabled: String?

    init(art: String, disabledArt: String? = nil, size: CGSize) {
        self.art = art; self.artDisabled = disabledArt
        super.init(texture: Art.tex(art), color: .clear, size: size)
        caption.zPosition = 1
        addChild(caption)
    }
    required init?(coder: NSCoder) { fatalError() }

    func setCaption(_ text: String, size: CGFloat, color: UIColor = Theme.cream) {
        Theme.set(caption, text, size: size, font: Theme.title, color: color)
        caption.verticalAlignmentMode = .center
        caption.position = CGPoint(x: 0, y: self.size.height * 0.03)
        Theme.fit(caption, width: self.size.width * 0.78)
    }

    private func refresh() {
        if !isEnabled, let d = artDisabled, let t = Art.tex(d) { texture = t }
        else { texture = Art.tex(art) }
        colorBlendFactor = isEnabled ? 0 : 0.55
        color = .black
        caption.alpha = isEnabled ? 1 : 0.55
    }

    func press() {
        removeAction(forKey: "press")
        run(.sequence([.scale(to: 0.92, duration: 0.06), .scale(to: 1, duration: 0.14)]), withKey: "press")
    }
}

/// A framed value bar: Igor's frame art with a fill cropped from the right as the value drops.
/// `.hero` is the heart plaque, `.enemy` the skull bar, `.classic` the first hpbar art.
final class BarNode: SKNode {
    enum Style {
        case classic, hero, enemy
        /// frame art, fill art, inner slot (x0, x1, y0, y1 as fractions of the frame, y from the top)
        var parts: (String, String, CGRect) {
            switch self {
            case .hero: return ("plaque_hp", "hpbar_fill_red", CGRect(x: 0.25, y: 0.33, width: 0.665, height: 0.34))
            case .enemy: return ("hpbar_enemy_frame", "hpbar_fill_red", CGRect(x: 0.13, y: 0.39, width: 0.74, height: 0.22))
            case .classic: return ("hpbar_frame", "hpbar_fill", CGRect(x: 0.047, y: 0.2, width: 1138.0 / 1256, height: 0.6))
            }
        }
    }
    private let frameSprite: SKSpriteNode
    private let fill: SKSpriteNode
    private let crop = SKCropNode()
    private let mask: SKSpriteNode
    let text = OutlinedLabel()
    private let width: CGFloat
    private let height: CGFloat
    private let slotH: CGFloat
    private let textX: CGFloat
    private(set) var value = 0
    private(set) var maxValue = 1
    private let showText: Bool
    private let textBelow: Bool

    init(width: CGFloat, tint: UIColor? = nil, showText: Bool = true, style: Style = .classic) {
        let st: Style = Art.has(style.parts.0) && Art.has(style.parts.1) ? style : .classic
        let (frameArt, fillArt, slot) = st.parts
        self.width = width; self.showText = showText
        textBelow = st == .enemy
        frameSprite = Art.sprite(frameArt, width: width)
        height = frameSprite.size.height
        let fw = width * slot.width
        let fh = height * slot.height
        slotH = fh
        let cx = -width / 2 + width * (slot.minX + slot.width / 2)
        let cy = height / 2 - height * (slot.minY + slot.height / 2)
        textX = cx
        fill = Art.sprite(fillArt, width: fw)
        if st != .classic { fill.size = CGSize(width: fw, height: fh) }
        fill.position = CGPoint(x: cx, y: cy)
        if let tint, st == .classic { fill.color = tint; fill.colorBlendFactor = 0.85 }
        mask = SKSpriteNode(color: .white, size: CGSize(width: fw, height: fill.size.height * 1.2))
        mask.anchorPoint = CGPoint(x: 0, y: 0.5)
        mask.position = CGPoint(x: cx - fw / 2, y: cy)
        super.init()
        crop.maskNode = mask
        crop.addChild(fill)
        crop.zPosition = st == .classic ? 0 : 2
        frameSprite.zPosition = 1
        addChild(crop)
        addChild(frameSprite)
        text.zPosition = 3
        text.position = CGPoint(x: cx, y: cy)
        addChild(text)
    }
    required init?(coder: NSCoder) { fatalError() }

    func set(_ v: Int, max m: Int, animated: Bool) {
        value = v; maxValue = max(1, m)
        let k = CGFloat(max(0, min(v, maxValue))) / CGFloat(maxValue)
        mask.removeAllActions()
        if animated { mask.run(.scaleX(to: max(0.001, k), duration: 0.28)) } else { mask.xScale = max(0.001, k) }
        if showText {
            // The enemy frame is too thin to hold readable digits, so they sit just under it.
            let size = textBelow ? max(13, height * 0.95) : max(slotH * 0.95, height * 0.3)
            Theme.set(text, "\(max(0, v))/\(maxValue)", size: size, color: Theme.cream, stroke: 3)
            text.verticalAlignmentMode = .center
            if textBelow { text.position = CGPoint(x: textX, y: -height / 2 - size * 0.55) }
        }
    }
}

/// Igor's top bar art, rebuilt at any width: fixed end caps and centre crest, the plain segment repeated between.
final class TopBarNode: SKNode {
    init(width: CGFloat, height: CGFloat) {
        super.init()
        guard Art.has("topbar_l"), let l = Art.tex("topbar_l"), let r = Art.tex("topbar_r"),
              let c = Art.tex("topbar_c"), let seg = Art.tex("topbar_seg") else { return }
        func w(_ t: SKTexture) -> CGFloat { height * t.size().width / max(1, t.size().height) }
        let lw = w(l), rw = w(r), cw = w(c), sw = w(seg)
        func put(_ t: SKTexture, x: CGFloat, width: CGFloat, z: CGFloat = 0) {
            let n = SKSpriteNode(texture: t, size: CGSize(width: width, height: height))
            n.position = CGPoint(x: x, y: 0); n.zPosition = z
            addChild(n)
        }
        put(l, x: -width / 2 + lw / 2, width: lw, z: 1)
        put(r, x: width / 2 - rw / 2, width: rw, z: 1)
        put(c, x: 0, width: cw, z: 1)
        // two gaps: left cap -> centre, centre -> right cap
        for (a, b) in [(-width / 2 + lw, -cw / 2), (cw / 2, width / 2 - rw)] where b > a {
            let gap = b - a
            let n = max(1, Int((gap / sw).rounded()))
            let each = gap / CGFloat(n)
            for i in 0..<n { put(seg, x: a + each * (CGFloat(i) + 0.5), width: each + 1) }
        }
    }
    required init?(coder: NSCoder) { fatalError() }
}
