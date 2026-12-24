import SpriteKit
import ReelbornCore

/// A tappable sprite with an optional caption. Presses scale down a little; disabled = greyed (not hidden).
final class ButtonNode: SKSpriteNode {
    var action: (() -> Void)?
    let caption = OutlinedLabel()
    var isEnabled = true { didSet { refresh() } }
    /// Greyed like a disabled button, yet still tappable: a locked thing that leads to the purchase screen.
    var isDimmed = false { didSet { refresh() } }
    private var art: String
    private var artDisabled: String?
    /// The art lives on a child plate, 9-sliced when the button is wider than the art: stretching the whole picture
    /// smeared the gem and ornaments 3× wide and made captions look squashed (Igor's playtest, event buttons).
    private let plate = SKSpriteNode()

    init(art: String, disabledArt: String? = nil, size: CGSize) {
        self.art = art; self.artDisabled = disabledArt
        super.init(texture: nil, color: .clear, size: size)
        plate.zPosition = 0
        addChild(plate)
        caption.zPosition = 1
        addChild(caption)
        applyArt(art)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func applyArt(_ name: String) {
        guard let t = Art.tex(name) else { plate.texture = nil; return }
        plate.texture = t
        let ts = t.size()
        guard ts.width > 0, ts.height > 0 else { return }
        let aspect = ts.width / ts.height
        let want = size.width / max(1, size.height)
        // SKSpriteNode.size includes the current scale: reset it first, or a second applyArt (isEnabled → refresh)
        // shrank the plate to its unstretched width (event buttons drew far narrower than their text).
        plate.xScale = 1; plate.yScale = 1
        if want > aspect * 1.15 {
            // Natural-aspect plate scaled to the height, then stretched in x through the centre slice only.
            let base = CGSize(width: size.height * aspect, height: size.height)
            plate.size = base
            plate.centerRect = CGRect(x: 0.33, y: 0.3, width: 0.34, height: 0.4)
            plate.xScale = size.width / base.width; plate.yScale = 1
        } else if want < aspect / 1.15 {
            // Taller than the art (multi-line event choices): keep the frame thickness, stretch only the gold face.
            // Before, the whole picture stretched and text ran over the thick border (Igor: text not visible).
            let base = CGSize(width: size.width, height: size.width / aspect)
            plate.size = base
            plate.centerRect = CGRect(x: 0.33, y: 0.3, width: 0.34, height: 0.4)
            plate.xScale = 1; plate.yScale = size.height / base.height
        } else {
            plate.centerRect = CGRect(x: 0, y: 0, width: 1, height: 1)
            plate.xScale = 1; plate.yScale = 1
            plate.size = size
        }
    }

    func setCaption(_ text: String, size: CGFloat, color: UIColor? = nil) {
        // Dark ink on the gold plate reads far better than cream on gold (2.8:1 → 6:1 contrast).
        let onGold = art == "btn_primary"
        Theme.set(caption, text, size: size, font: Theme.title, color: color ?? (onGold ? Theme.ink : Theme.cream), stroke: onGold && color == nil ? 0 : 4)
        caption.verticalAlignmentMode = .center
        caption.position = CGPoint(x: 0, y: self.size.height * 0.03)
        Theme.fit(caption, width: self.size.width * 0.78)
    }

    private func refresh() {
        if !isEnabled, let d = artDisabled, Art.has(d) { applyArt(d) } else { applyArt(art) }
        let grey = !isEnabled || isDimmed
        plate.colorBlendFactor = grey ? 0.55 : 0
        plate.color = .black
        caption.alpha = grey ? 0.55 : 1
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
    let width: CGFloat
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
            // Big boss numbers ("81100/81100") ran past the frame and under its skull cap: keep them inside the frame.
            text.setScale(1)
            let room = width * 0.74
            if text.frame.width > room { text.setScale(max(12 / size, room / text.frame.width)) }   // never under 12 pt
            // Igor (playtest 2): under the bar the digits sat low, over the enemy's head. Now they ride on the bar itself.
            if textBelow { text.position = CGPoint(x: textX, y: 0); text.zPosition = 3 }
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

extension ButtonNode {
    /// The round pause button (battle and map): two cream bars on btn_round.
    static func pause(side: CGFloat, u: CGFloat) -> ButtonNode {
        let b = ButtonNode(art: Art.has("btn_round") ? "btn_round" : "btn_secondary", size: CGSize(width: side, height: side))
        let bars = SKNode()
        for dx in [-5.0, 5.0] {
            let r = SKSpriteNode(color: Theme.cream, size: CGSize(width: 4 * u, height: 15 * u))
            r.position = CGPoint(x: CGFloat(dx) * u * side / (40 * u), y: 0)
            r.yScale = side / (40 * u)
            bars.addChild(r)
        }
        bars.zPosition = 1
        b.addChild(bars)
        return b
    }
}

/// Full-screen pause overlay in the battle's look: Resume, Settings, Abandon run (asks Yes/No first).
/// Add it to the scene at the origin and pass scene-space taps to `tap`.
final class PauseMenu: SKNode {
    private var buttons: [ButtonNode] = []
    private var question: SKNode?
    private let screen: CGSize
    private let u: CGFloat
    private let panel: SKSpriteNode
    private let resume: () -> Void
    private let settings: () -> Void
    private let abandon: () -> Void
    private var fired = false

    init(size: CGSize, area: CGRect, u: CGFloat, resume: @escaping () -> Void, settings: @escaping () -> Void,
         abandon: @escaping () -> Void) {
        screen = size; self.u = u; self.resume = resume; self.settings = settings; self.abandon = abandon
        panel = Art.has("panel_dialog") ? Art.sprite("panel_dialog", height: min(area.height * 0.8, 320 * u))
            : SKSpriteNode(color: Theme.ink, size: CGSize(width: 360 * u, height: 300 * u))
        super.init()
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.65), size: size)
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        addChild(dim)
        panel.position = dim.position
        addChild(panel)
        let title = Theme.label(Loc.t("pause.title"), size: 26 * u, font: Theme.title, color: Theme.gold)
        title.position = CGPoint(x: dim.position.x, y: dim.position.y + panel.size.height * 0.26)
        Theme.fit(title, width: panel.size.width * 0.7)
        addChild(title)
        showMain()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func clear() {
        buttons.forEach { $0.removeFromParent() }; buttons = []
        question?.removeFromParent(); question = nil
    }

    private func showMain() {
        clear()
        let c = CGPoint(x: screen.width / 2, y: screen.height / 2)
        let items: [(String, () -> Void)] = [
            ("pause.resume", { [weak self] in self?.fire { self?.resume() } }),
            ("settings.title", { [weak self] in self?.fire { self?.settings() } }),
            ("pause.abandon", { [weak self] in self?.askAbandon() }),
        ]
        for (i, it) in items.enumerated() {
            // Every choice is a clear gold plate (navy buttons on the navy panel read as plain text).
            let b = ButtonNode(art: "btn_primary", size: CGSize(width: min(260 * u, panel.size.width * 0.72), height: 54 * u))
            b.setCaption(Loc.t(it.0), size: 19 * u)
            b.position = CGPoint(x: c.x, y: c.y + panel.size.height * 0.14 - CGFloat(i) * 64 * u)
            b.action = it.1
            addChild(b); buttons.append(b)
        }
    }

    func askAbandonForShot() { askAbandon() }

    private func askAbandon() {
        clear()
        let c = CGPoint(x: screen.width / 2, y: screen.height / 2)
        let q = Theme.paragraph(Loc.t("pause.abandon_q"), size: 16 * u, font: Theme.title, color: Theme.cream,
                                width: min(300 * u, panel.size.width * 0.8), maxLines: 3)
        q.position = CGPoint(x: c.x, y: c.y + 26 * u)
        addChild(q); question = q
        for (i, key) in ["confirm.yes", "confirm.no"].enumerated() {
            let b = ButtonNode(art: i == 0 ? "btn_secondary" : "btn_primary", size: CGSize(width: 130 * u, height: 44 * u))
            b.setCaption(Loc.t(key), size: 17 * u)
            b.position = CGPoint(x: c.x + (i == 0 ? -75 : 75) * u, y: c.y - 50 * u)
            b.action = i == 0 ? { [weak self] in self?.fire { self?.abandon() } } : { [weak self] in self?.showMain() }
            addChild(b); buttons.append(b)
        }
    }

    /// Leaving actions run once (a double tap never routes twice).
    private func fire(_ f: () -> Void) {
        guard !fired else { return }
        fired = true
        f()
    }

    func tap(_ p: CGPoint) {
        guard let b = buttons.first(where: { $0.contains(p) }) else { return }
        b.press(); Haptics.tap(); Sound.shared.play(.click)
        b.action?()
    }
}

/// Full description of one symbol, opened by "?" on reward cards, a tap on a bag tile, or long-press on the reel
/// (Igor: "I need to understand what each symbol means and what it gives me"). Any tap closes it.
/// The whole text of an option card whose rule did not fit on its face (shop, forge, campfire): same look as SymbolInfoCard.
final class RuleInfoCard: SKNode {
    static func show(icon: String, title: String, detail: String, in scene: SKScene, u: CGFloat) {
        scene.childNode(withName: "symbolInfo")?.removeFromParent()
        let n = RuleInfoCard(icon: icon, title: title, detail: detail, scene: scene, u: u)
        n.name = "symbolInfo"
        scene.addChild(n)
        n.alpha = 0; n.setScale(0.92)
        n.run(.group([.fadeIn(withDuration: 0.15), .scale(to: 1, duration: 0.15)]))
        Sound.shared.play(.page, volume: 0.6)
    }

    private init(icon: String, title: String, detail: String, scene: SKScene, u: CGFloat) {
        super.init()
        isUserInteractionEnabled = true
        zPosition = 900
        let size = scene.size
        position = CGPoint(x: size.width / 2, y: size.height / 2)
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.72), size: CGSize(width: size.width * 2, height: size.height * 2))
        addChild(dim)
        let pw = min(size.width * 0.72, 560 * u), ph = min(size.height * 0.84, 330 * u)
        let panel = Art.has("panel_dialog") ? Art.sprite("panel_dialog", width: pw) : SKSpriteNode(color: .darkGray, size: CGSize(width: pw, height: ph))
        panel.size = CGSize(width: pw, height: ph)
        addChild(panel)
        let artSide = min(ph * 0.5, pw * 0.28)
        let art = Art.sprite(icon, side: artSide)
        art.position = CGPoint(x: -pw / 2 + pw * 0.08 + artSide / 2, y: ph * 0.08)
        art.zPosition = 2
        addChild(art)
        let tx = art.position.x + artSide / 2 + pw * 0.05
        let tw = pw / 2 - tx - pw * 0.08
        var y = ph / 2 - ph * 0.17
        let name = Theme.label(title, size: 24 * u, font: Theme.title, color: Theme.gold, stroke: 4)
        name.horizontalAlignmentMode = .left; name.position = CGPoint(x: tx, y: y); name.zPosition = 2
        Theme.fit(name, width: tw); addChild(name)
        y -= 34 * u
        let ts = max(Theme.minText, 15 * u)
        for line in Theme.wrap(detail, font: Theme.number, size: ts, width: tw) {
            guard y > -ph / 2 + ph * 0.12 else { break }
            let l = Theme.label(line, size: ts, color: Theme.cream, stroke: 3)
            l.horizontalAlignmentMode = .left; l.position = CGPoint(x: tx, y: y); l.zPosition = 2
            addChild(l)
            y -= ts * 1.3
        }
        let close = Theme.label(Loc.t("tap"), size: 13 * u, font: Theme.title, color: Theme.dim, stroke: 2.5)
        close.position = CGPoint(x: 0, y: -ph / 2 + ph * 0.07); close.zPosition = 2
        addChild(close)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        isUserInteractionEnabled = false
        run(.sequence([.fadeOut(withDuration: 0.12), .removeFromParent()]))
    }
}

final class SymbolInfoCard: SKNode {
    static func show(_ id: String, count: Int? = nil, in scene: SKScene, u: CGFloat) {
        scene.childNode(withName: "symbolInfo")?.removeFromParent()
        let n = SymbolInfoCard(id, count: count, scene: scene, u: u)
        n.name = "symbolInfo"
        scene.addChild(n)
        n.alpha = 0; n.setScale(0.92)
        n.run(.group([.fadeIn(withDuration: 0.15), .scale(to: 1, duration: 0.15)]))
        Sound.shared.play(.page, volume: 0.6)
    }

    private init(_ id: String, count: Int?, scene: SKScene, u: CGFloat) {
        super.init()
        isUserInteractionEnabled = true
        zPosition = 900
        let size = scene.size
        position = CGPoint(x: size.width / 2, y: size.height / 2)
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.72), size: CGSize(width: size.width * 2, height: size.height * 2))
        addChild(dim)
        let d = Catalog.symbol(id)
        let pw = min(size.width * 0.72, 560 * u), ph = min(size.height * 0.84, 330 * u)
        let panel = Art.has("panel_dialog") ? Art.sprite("panel_dialog", width: pw) : SKSpriteNode(color: .darkGray, size: CGSize(width: pw, height: ph))
        panel.size = CGSize(width: pw, height: ph)
        addChild(panel)
        let artSide = min(ph * 0.5, pw * 0.28)
        let art = Art.sprite(d.art, side: artSide)
        art.position = CGPoint(x: -pw / 2 + pw * 0.08 + artSide / 2, y: ph * 0.08)
        art.zPosition = 2
        addChild(art)
        let tx = art.position.x + artSide / 2 + pw * 0.05
        let tw = pw / 2 - tx - pw * 0.08
        var y = ph / 2 - ph * 0.17
        let name = Theme.label(Describe.name(id), size: 24 * u, font: Theme.title, color: Describe.rarityColor(d.rarity), stroke: 4)
        name.horizontalAlignmentMode = .left; name.position = CGPoint(x: tx, y: y); name.zPosition = 2
        Theme.fit(name, width: tw); addChild(name)
        y -= 26 * u
        var meta = Loc.t("rarity.\(d.rarity.rawValue)")
        if let count, count > 0 { meta += " · ×\(count)" }
        let m = Theme.label(meta, size: 14 * u, font: Theme.title, color: Theme.dim, stroke: 2.5)
        m.horizontalAlignmentMode = .left; m.position = CGPoint(x: tx, y: y); m.zPosition = 2
        Theme.fit(m, width: tw); addChild(m)
        y -= 28 * u
        let ts = max(Theme.minText, 15 * u)
        for r in Describe.lines(d) {
            for line in Theme.wrap(r, font: Theme.number, size: ts, width: tw) {
                guard y > -ph / 2 + ph * 0.12 else { break }
                let l = Theme.label(line, size: ts, color: Theme.cream, stroke: 3)
                l.horizontalAlignmentMode = .left; l.position = CGPoint(x: tx, y: y); l.zPosition = 2
                addChild(l)
                y -= ts * 1.3
            }
            y -= ts * 0.3
        }
        let close = Theme.label(Loc.t("tap"), size: 13 * u, font: Theme.title, color: Theme.dim, stroke: 2.5)
        close.position = CGPoint(x: 0, y: -ph / 2 + ph * 0.07); close.zPosition = 2
        addChild(close)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        isUserInteractionEnabled = false
        run(.sequence([.fadeOut(withDuration: 0.12), .removeFromParent()]))
    }
}
