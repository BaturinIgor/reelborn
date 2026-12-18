import SpriteKit
import ReelbornCore

/// Shared frame for the non-battle stops (rest, forge, shop): background, title, HP and gold,
/// big option cards, a Leave button and a bag picker overlay.
class MenuScene: SKScene, SafeScene {
    var safe = UIEdgeInsets.zero
    let stage = SKNode()
    var u: CGFloat = 1
    var area = CGRect.zero
    var buttons: [ButtonNode] = []
    var locked = false
    /// Cards fly in on the first layout only (not when the screen refreshes after a purchase).
    var animateIn = true
    private var picker: BagPicker?
    private var goldLabel: OutlinedLabel?
    private var hpLabel: OutlinedLabel?

    var run: RunState { Director.shared.run }

    /// Subclasses: background art and title key.
    var backgroundArt: [String] { ["bg_menu"] }
    var titleKey: String { "" }
    /// HP and gold in the top bar (off on title, meta and end screens).
    var showsRunBar: Bool { true }
    func build() {}

    override func didMove(to view: SKView) {
        backgroundColor = Theme.ink
        if stage.parent == nil { addChild(stage) }
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) { if stage.parent != nil, picker == nil { layout() } }

    func layout() {
        guard size.width > 10 else { return }
        stage.removeAllChildren(); buttons = []
        let l = max(safe.left, 12), r = max(safe.right, 12)
        area = CGRect(x: l, y: max(safe.bottom, 8), width: size.width - l - r,
                      height: size.height - max(safe.bottom, 8) - max(safe.top, 8))
        u = min(area.height / 390, area.width / 760)
        let bg = SKSpriteNode(texture: Art.first(backgroundArt + ["bg_menu"]))
        if let t = bg.texture {
            let k = max(size.width / t.size().width, size.height / t.size().height)
            bg.size = CGSize(width: t.size().width * k, height: t.size().height * k)
        }
        bg.position = CGPoint(x: size.width / 2, y: size.height / 2); bg.zPosition = -100
        stage.addChild(bg)
        let shade = SKSpriteNode(color: UIColor(white: 0, alpha: 0.45), size: size)
        shade.position = bg.position; shade.zPosition = -99
        stage.addChild(shade)

        let y = area.maxY - 22 * u
        let title = Theme.label(Loc.t(titleKey), size: 28 * u, font: Theme.title, color: Theme.gold)
        title.position = CGPoint(x: area.midX, y: y)
        stage.addChild(title)
        guard showsRunBar else { build(); animateIn = false; return }
        let heart = Art.sprite(Art.has("icon_heart") ? "icon_heart" : "icon_heal", side: 26 * u)
        heart.position = CGPoint(x: area.minX + 16 * u, y: y)
        stage.addChild(heart)
        let hp = Theme.label("", size: 17 * u)
        hp.horizontalAlignmentMode = .left
        hp.position = CGPoint(x: heart.position.x + 18 * u, y: y)
        stage.addChild(hp); hpLabel = hp
        let coin = Art.sprite("vfx_coin", side: 24 * u)
        coin.position = CGPoint(x: area.maxX - 70 * u, y: y)
        stage.addChild(coin)
        let gold = Theme.label("", size: 17 * u, color: Theme.gold)
        gold.horizontalAlignmentMode = .left
        gold.position = CGPoint(x: coin.position.x + 16 * u, y: y)
        stage.addChild(gold); goldLabel = gold
        refreshTop()
        build()
        animateIn = false
    }

    func refreshTop() {
        if let l = hpLabel { Theme.set(l, "\(run.hp)/\(run.maxHP)", size: 17 * u) }
        if let l = goldLabel { Theme.set(l, "\(run.gold)", size: 17 * u, color: Theme.gold) }
    }

    /// A tall option card: icon, title, a description that always fits whole. Returns the button (whole card is tappable).
    @discardableResult
    func optionCard(icon: String, title: String, detail: String, frame: CGRect, enabled: Bool = true,
                    action: @escaping () -> Void) -> ButtonNode {
        let b = ButtonNode(art: "panel_small", size: frame.size)
        b.position = CGPoint(x: frame.midX, y: frame.midY)
        // Bottom up: the description always fits whole, the title sits above it, the icon takes what is left.
        let h = frame.height, dSize = 11.5 * u
        let d = Theme.paragraph(detail, size: dSize, width: frame.width * 0.8, maxLines: 3)
        let lineCount = CGFloat(max(1, d.children.count))
        let used = (d.children.first as? SKLabelNode)?.fontSize ?? dSize
        let lineH = used * 1.22
        // Inside the inner panel, clear of the gold border ornament.
        let bottom = -h / 2 + max(24 * u, h * 0.15)
        d.position = CGPoint(x: 0, y: bottom + (lineCount - 1) * lineH + used * 0.55); d.zPosition = 2
        b.addChild(d)
        let t = Theme.label(title, size: 18 * u, font: Theme.title, color: Theme.gold)
        let titleY = d.position.y + used * 0.6 + 12 * u
        t.position = CGPoint(x: 0, y: titleY); t.zPosition = 2
        Theme.fit(t, width: frame.width * 0.84)
        b.addChild(t)
        let iconBottom = titleY + 11 * u, iconTop = h / 2 - 26 * u
        let side = max(24 * u, min(frame.width * 0.6, iconTop - iconBottom))
        let ic = Art.sprite(icon, side: side)
        ic.position = CGPoint(x: 0, y: (iconTop + iconBottom) / 2); ic.zPosition = 1
        b.addChild(ic)
        b.isEnabled = enabled
        b.action = action
        stage.addChild(b)
        buttons.append(b)
        guard animateIn else { return b }
        b.alpha = 0; b.setScale(0.85)
        b.run(.sequence([.wait(forDuration: 0.05 * Double(buttons.count)), .group([.fadeIn(withDuration: 0.2), .scale(to: 1, duration: 0.22)])]))
        return b
    }

    func leaveButton(_ action: @escaping () -> Void) {
        let b = ButtonNode(art: "btn_secondary", size: CGSize(width: 150 * u, height: 40 * u))
        Theme.set(b.caption, Loc.t("btn.leave"), size: 16 * u, font: Theme.title)
        b.caption.verticalAlignmentMode = .center
        b.position = CGPoint(x: area.midX, y: area.minY + 22 * u)
        b.zPosition = 5
        // One tap only: a double tap must never route twice.
        b.action = { [weak self] in
            guard let self, !self.locked else { return }
            self.locked = true
            action()
        }
        stage.addChild(b)
        buttons.append(b)
    }

    /// Celebrate, then go to the next screen.
    func finish(at p: CGPoint, text: String? = nil, color: UIColor = Theme.gold) {
        locked = true
        Haptics.hit(0.6); Sound.shared.play(.sparkle)
        FX.bloom("vfx_rays", in: stage, at: p, side: 260 * u, z: 40, duration: 0.8, spin: 0.9)
        FX.burst(in: stage, at: p, count: 18, radius: 120 * u, size: 24 * u, z: 41)
        if let text { FX.shout(text, in: stage, at: p, size: 30 * u, color: color, hold: 0.4, maxWidth: area.width * 0.8) }
        refreshTop()
        run(.wait(forDuration: 1.1)) { Director.shared.route() }
    }

    func pickSymbol(prompt: String, filter: @escaping (SymbolInstance) -> Bool, done: @escaping (Int?) -> Void) {
        let p = BagPicker(bag: run.bag, filter: filter, prompt: prompt, size: size, area: area, u: u) { [weak self] id in
            self?.picker?.removeFromParent(); self?.picker = nil
            done(id)
        }
        p.zPosition = 200
        stage.addChild(p)
        picker = p
        if Director.shared.shot != nil {
            run(.wait(forDuration: 1.5)) { p.pickFirst() }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !locked, let p = touches.first?.location(in: self) else { return }
        if let pk = picker { pk.tap(touches.first!.location(in: pk)); return }
        for b in buttons.reversed() where b.parent != nil && b.contains(b.parent!.convert(p, from: self)) {
            guard b.isEnabled else { Haptics.tap(); return }
            b.press(); Haptics.tap(); Sound.shared.play(.click); b.action?(); return
        }
    }
}

/// Full-screen overlay: the bag as a grid of tiles; tap one to choose it.
final class BagPicker: SKNode {
    private var tiles: [(SKSpriteNode, Int)] = []
    private let cancel: ButtonNode
    private let done: (Int?) -> Void

    init(bag: [SymbolInstance], filter: (SymbolInstance) -> Bool, prompt: String, size: CGSize, area: CGRect, u: CGFloat,
         done: @escaping (Int?) -> Void) {
        self.done = done
        cancel = ButtonNode(art: "btn_secondary", size: CGSize(width: 140 * u, height: 38 * u))
        super.init()
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.78), size: size)
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        addChild(dim)
        let t = Theme.label(prompt, size: 20 * u, font: Theme.title, color: Theme.gold)
        t.position = CGPoint(x: area.midX, y: area.maxY - 22 * u)
        addChild(t)
        let items = bag.filter { !$0.temporary }.sorted { ($0.defID, $0.id) < ($1.defID, $1.id) }
        let gridTop = area.maxY - 48 * u, gridBottom = area.minY + 50 * u
        let n = max(1, items.count)
        var side: CGFloat = 64 * u
        var cols = 1
        while true {
            cols = max(1, Int((area.width + 6 * u) / (side + 6 * u)))
            let rows = Int(ceil(Double(n) / Double(cols)))
            if CGFloat(rows) * (side + 6 * u) <= gridTop - gridBottom || side < 30 * u { break }
            side -= 2 * u
        }
        let rowW = CGFloat(min(cols, n)) * (side + 6 * u) - 6 * u
        for (i, s) in items.enumerated() {
            let ok = filter(s)
            let tile = SKSpriteNode(texture: Art.tex("machine_slot"), size: CGSize(width: side, height: side))
            tile.position = CGPoint(x: area.midX - rowW / 2 + side / 2 + CGFloat(i % cols) * (side + 6 * u),
                                    y: gridTop - side / 2 - CGFloat(i / cols) * (side + 6 * u))
            let art = Art.sprite(Catalog.symbol(s.defID).art, side: side * 0.82)
            art.zPosition = 1
            tile.addChild(art)
            if s.level > 1 {
                let star = Art.sprite("map_star", side: side * 0.34)
                star.position = CGPoint(x: side * 0.32, y: side * 0.32); star.zPosition = 2
                tile.addChild(star)
            }
            tile.alpha = ok ? 1 : 0.3
            addChild(tile)
            if ok { tiles.append((tile, s.id)) }
        }
        Theme.set(cancel.caption, Loc.t("btn.cancel"), size: 15 * u, font: Theme.title)
        cancel.caption.verticalAlignmentMode = .center
        cancel.position = CGPoint(x: area.midX, y: area.minY + 22 * u)
        addChild(cancel)
    }
    required init?(coder: NSCoder) { fatalError() }

    func tap(_ p: CGPoint) {
        if cancel.contains(p) { cancel.press(); done(nil); return }
        if let id = tiles.first(where: { $0.0.contains(p) })?.1 { Haptics.tap(); done(id) }
    }

    func pickFirst() { done(tiles.first?.1) }
}
