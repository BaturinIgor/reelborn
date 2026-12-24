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
    private var hpBar: BarNode?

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
        let shade = SKSpriteNode(color: UIColor(white: 0, alpha: 0.3), size: size)
        shade.position = bg.position; shade.zPosition = -99
        stage.addChild(shade)

        let y = area.maxY - 22 * u
        let title = Theme.label(Loc.t(titleKey), size: 28 * u, font: Theme.title, color: Theme.gold)
        title.position = CGPoint(x: area.midX, y: y)
        stage.addChild(title)
        guard showsRunBar else { build(); animateIn = false; return }
        // R11: HP reads the same everywhere: the battle's heart plaque (rest, shop and forge showed a green gem).
        let hpW = 150 * u
        let hp = BarNode(width: hpW, tint: nil, style: .hero)
        hp.set(run.hp, max: run.maxHP, animated: false)
        hp.position = CGPoint(x: area.minX + 2 * u + hpW / 2, y: y)
        hp.zPosition = 1
        stage.addChild(hp); hpBar = hp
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
        if let b = hpBar, b.value != run.hp || b.maxValue != max(1, run.maxHP) { b.set(run.hp, max: run.maxHP, animated: true) }
        if let l = goldLabel { Theme.set(l, "\(run.gold)", size: 17 * u, color: Theme.gold) }
    }

    /// An option card: the title on top, the icon in the middle, the description at the bottom.
    /// The description is capped (whole sentences dropped first) so it never pushes into the title or
    /// shrinks the icon below a readable size. Returns the button (the whole card is tappable).
    @discardableResult
    func optionCard(icon: String, title: String, detail: String, frame: CGRect, enabled: Bool = true,
                    action: @escaping () -> Void) -> ButtonNode {
        let b = ButtonNode(art: "panel_small", size: frame.size)
        b.position = CGPoint(x: frame.midX, y: frame.midY)
        let h = frame.height, w = frame.width
        // Inside the inner panel, clear of the gold border ornament (and of a price tag on the top edge).
        let top = h / 2 - max(20 * u, h * 0.12), bottom = -h / 2 + max(18 * u, h * 0.11)
        let gap = 5 * u
        let t = Theme.label(title, size: 18 * u, font: Theme.title, color: Theme.gold)
        t.zPosition = 2
        // The frame's corner ornaments eat the sides of the title band.
        Theme.fit(t, width: w * 0.68)
        t.position = CGPoint(x: 0, y: top - t.frame.height / 2)
        b.addChild(t)
        let titleBottom = top - t.frame.height
        // The whole rule is always shown: the icon gives way first, then the text size (never under minText).
        var dw = w * 0.84
        var minIcon = max(34 * u, min(w, h) * 0.24)
        var dSize = max(Theme.minText, 11.5 * u)
        var lines = Theme.wrap(detail, font: Theme.number, size: dSize, width: dw)
        func capFor(_ icon: CGFloat, _ s: CGFloat) -> Int { max(1, Int((titleBottom - bottom - icon - gap * 2 - s * 0.1) / (s * 1.22))) }
        for (icon, s) in [(minIcon, dSize), (max(22 * u, minIcon * 0.6), dSize),
                          (max(22 * u, minIcon * 0.6), max(Theme.minText, dSize * 0.9)),
                          (18 * u, Theme.minText)] {
            let l = Theme.wrap(detail, font: Theme.number, size: s, width: dw)
            minIcon = icon; dSize = s; lines = l
            if l.count <= capFor(icon, s) { break }
        }
        if lines.count > capFor(minIcon, dSize) {
            // Small phone, long rule (R12: the SE shop dropped whole sentences): the text takes the card's full
            // face and the icon its smallest size before anything is cut.
            let wide = w * 0.92, tiny = 14 * u
            let l = Theme.wrap(detail, font: Theme.number, size: Theme.minText, width: wide)
            if l.count <= capFor(tiny, Theme.minText) { dw = wide; minIcon = tiny; dSize = Theme.minText; lines = l }
        }
        var cut = false
        if lines.count > capFor(minIcon, dSize) {
            lines = Theme.capped(detail, size: dSize, width: dw, maxLines: capFor(minIcon, dSize))
            cut = true
        }
        let lineH = dSize * 1.22
        let d = Theme.block(lines, size: dSize, width: dw)
        let n = CGFloat(max(1, lines.count))
        d.position = CGPoint(x: 0, y: bottom + (n - 1) * lineH + dSize * 0.55); d.zPosition = 2
        b.addChild(d)
        let descTop = bottom + (n - 1) * lineH + dSize * 1.15
        let iconTop = titleBottom - gap, iconBottom = descTop + gap
        let side = max(minIcon, min(w * 0.6, iconTop - iconBottom))
        let ic = Art.sprite(icon, side: side)
        ic.position = CGPoint(x: 0, y: (iconTop + iconBottom) / 2); ic.zPosition = 1
        b.addChild(ic)
        b.isEnabled = enabled
        if !enabled {
            // A card you can't take reads as greyed out all over, not just its plaque.
            // Text stays readable (R9 iPad player: dimmed names could not be read); the art greys out.
            // R10: at alpha 0.45 the frame and the art all but vanished (the shop showed bare text over the shelves).
            // The plate keeps full alpha (the button already darkens it); the art greys out but stays visible.
            for c in b.children where c !== b.caption {
                if c === b.children.first { continue }   // the plate
                c.alpha = c is SKLabelNode ? 0.85 : 0.7
                if let sp = c as? SKSpriteNode { sp.color = .darkGray; sp.colorBlendFactor = 0.6 }
            }
        }
        if cut {
            // R15: a rule that lost sentences must say so (the shop's Dagger read only «2 damage»): "?" opens the
            // whole text, as on reward cards. It works on a greyed card too.
            let side = max(30 * u, min(w, h) * 0.2)
            let q = SKSpriteNode(texture: Art.tex("btn_round"), size: CGSize(width: side, height: side))
            q.name = "info"
            q.userData = ["icon": icon, "title": title, "detail": detail]
            q.position = CGPoint(x: w / 2 - side * 0.4, y: -h / 2 + side * 0.4)
            q.zPosition = 8
            let ql = Theme.label("?", size: side * 0.55, font: Theme.title, color: Theme.cream, stroke: 3)
            ql.verticalAlignmentMode = .center
            ql.zPosition = 1
            q.addChild(ql)
            b.addChild(q)
        }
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

    /// Time of the last button that fired: a second tap inside the scene cross-fade (0.45 s) is a double tap
    /// and is ignored, so Start, Continue or Yes can never route twice.
    private var lastFire: TimeInterval = 0

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !locked, let touch = touches.first else { return }
        let p = touch.location(in: self)
        if let pk = picker { pk.tap(touch.location(in: pk)); return }
        if childNode(withName: "symbolInfo") != nil { return }
        for b in buttons {
            guard let q = b.childNode(withName: "info") as? SKSpriteNode, let d = q.userData else { continue }
            let qp = convert(q.position, from: b)
            if hypot(p.x - qp.x, p.y - qp.y) <= max(22 * u, q.size.width * 0.75) {
                RuleInfoCard.show(icon: d["icon"] as? String ?? "", title: d["title"] as? String ?? "",
                                  detail: d["detail"] as? String ?? "", in: self, u: u)
                return
            }
        }
        for b in buttons.reversed() {
            guard let parent = b.parent, b.contains(parent.convert(p, from: self)) else { continue }
            guard b.isEnabled else { Haptics.tap(); return }
            let now = CACurrentMediaTime()
            guard now - lastFire > 0.5 else { return }
            lastFire = now
            b.press(); Haptics.tap(); Sound.shared.play(.click); b.action?(); return
        }
    }
}

/// Full-screen overlay: the bag as a grid of tiles; tap one to choose it.
final class BagPicker: SKNode {
    private var tiles: [(SKSpriteNode, Int)] = []
    private var infoTiles: [(SKSpriteNode, String, Int)] = []
    private let cancel: ButtonNode
    private let done: (Int?) -> Void

    private let viewOnly: Bool
    private let u: CGFloat

    /// `viewOnly`: shows the bag stacked by symbol (tap = symbol card) and the run's arcana; only Back closes it.
    init(bag: [SymbolInstance], filter: (SymbolInstance) -> Bool, prompt: String, size: CGSize, area: CGRect, u: CGFloat,
         viewOnly: Bool = false, arcana: [ArcanaID] = [], done: @escaping (Int?) -> Void) {
        self.done = done
        self.viewOnly = viewOnly
        self.u = u
        cancel = ButtonNode(art: "btn_secondary", size: CGSize(width: 140 * u, height: 38 * u))
        super.init()
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.78), size: size)
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        addChild(dim)
        let t = Theme.label(prompt, size: 20 * u, font: Theme.title, color: Theme.gold)
        t.position = CGPoint(x: area.midX, y: area.maxY - 22 * u)
        addChild(t)
        var items = bag.filter { !$0.temporary }.sorted { ($0.defID, $0.id) < ($1.defID, $1.id) }
        // View mode: identical symbols stack into one tile with ×N, a name under it; a tap opens its card.
        var counts: [Int: Int] = [:]
        if viewOnly {
            var seen: [String: Int] = [:]
            var stacked: [SymbolInstance] = []
            for s in items {
                let k = "\(s.defID)#\(s.level)"
                if let first = seen[k] { counts[first, default: 1] += 1 } else { seen[k] = s.id; counts[s.id] = 1; stacked.append(s) }
            }
            items = stacked.sorted { (counts[$0.id] ?? 1, $1.defID) > (counts[$1.id] ?? 1, $0.defID) }
            let hint = Theme.label(Loc.t("bag.hint"), size: max(Theme.minText, 12 * u), color: Theme.dim, stroke: 2)
            hint.position = CGPoint(x: area.midX, y: area.maxY - 42 * u)
            Theme.fit(hint, width: area.width * 0.9)
            addChild(hint)
        }
        let gridTop = area.maxY - (viewOnly ? 58 : 48) * u, gridBottom = area.minY + (arcana.isEmpty ? 50 : 112) * u
        // The run's arcana, as small cards above Back.
        let cardH = 52 * u, cardW = cardH * 0.62
        let rowArc = CGFloat(arcana.count) * (cardW + 6 * u) - 6 * u
        for (i, a) in arcana.enumerated() {
            let c = Art.arcanaCard(a, height: cardH)
            c.position = CGPoint(x: area.midX - rowArc / 2 + cardW / 2 + CGFloat(i) * (cardW + 6 * u), y: area.minY + 50 * u + cardH / 2)
            addChild(c)
        }
        let n = max(1, items.count)
        var side: CGFloat = (viewOnly ? 76 : 64) * u
        let labelH: CGFloat = viewOnly ? 16 * u : 0
        let gapX: CGFloat = (viewOnly ? 14 : 6) * u
        var cols = 1
        while true {
            cols = max(1, Int((area.width + gapX) / (side + gapX)))
            let rows = Int(ceil(Double(n) / Double(cols)))
            if CGFloat(rows) * (side + labelH + 6 * u) <= gridTop - gridBottom || side < 30 * u { break }
            side -= 2 * u
        }
        let rowW = CGFloat(min(cols, n)) * (side + gapX) - gapX
        for (i, s) in items.enumerated() {
            let ok = filter(s)
            let tile = SKSpriteNode(texture: Art.tex(Art.has("tile_frame") ? "tile_frame" : "machine_slot"), size: CGSize(width: side, height: side))
            tile.position = CGPoint(x: area.midX - rowW / 2 + side / 2 + CGFloat(i % cols) * (side + gapX),
                                    y: gridTop - side / 2 - CGFloat(i / cols) * (side + labelH + 6 * u))
            let art = Art.sprite(Catalog.symbol(s.defID).art, side: side * 0.72)
            art.zPosition = 1
            tile.addChild(art)
            if s.level > 1 {
                let star = Art.sprite("map_star", side: side * 0.34)
                star.position = CGPoint(x: side * 0.32, y: side * 0.32); star.zPosition = 2
                tile.addChild(star)
            }
            if viewOnly {
                let c = counts[s.id] ?? 1
                if c > 1 {
                    let badge = Art.sprite("count_badge", side: side * 0.42)
                    badge.position = CGPoint(x: -side * 0.32, y: side * 0.32); badge.zPosition = 3
                    let bl = Theme.label("×\(c)", size: max(Theme.minText, side * 0.2), font: Theme.number, color: Theme.cream, stroke: 2)
                    bl.verticalAlignmentMode = .center; bl.zPosition = 1
                    badge.addChild(bl)
                    tile.addChild(badge)
                }
                let d = Catalog.symbol(s.defID)
                let nm = Theme.label(Describe.name(s.defID), size: max(Theme.minText, 12 * u), font: Theme.title,
                                     color: Describe.rarityColor(d.rarity), stroke: 2)
                nm.verticalAlignmentMode = .center
                nm.position = CGPoint(x: 0, y: -side / 2 - labelH / 2 - 1 * u); nm.zPosition = 2
                Theme.fit(nm, width: side + gapX - 2 * u)
                tile.addChild(nm)
                infoTiles.append((tile, s.defID, counts[s.id] ?? 1))
            }
            tile.alpha = (ok || viewOnly) ? 1 : 0.3
            addChild(tile)
            if ok && !viewOnly { tiles.append((tile, s.id)) }
        }
        Theme.set(cancel.caption, Loc.t(viewOnly ? "btn.back" : "btn.cancel"), size: 15 * u, font: Theme.title)
        cancel.caption.verticalAlignmentMode = .center
        cancel.position = CGPoint(x: area.midX, y: area.minY + 22 * u)
        addChild(cancel)
    }
    required init?(coder: NSCoder) { fatalError() }

    func tap(_ p: CGPoint) {
        if let sc = scene, sc.childNode(withName: "symbolInfo") != nil { return }
        if cancel.contains(p) { cancel.press(); done(nil); return }
        if viewOnly {
            if let hit = infoTiles.first(where: { $0.0.frame.insetBy(dx: -4, dy: -10).contains(p) }), let sc = scene {
                Haptics.tap()
                SymbolInfoCard.show(hit.1, count: hit.2 > 1 ? hit.2 : nil, in: sc, u: u)
            }
            return
        }
        if let id = tiles.first(where: { $0.0.contains(p) })?.1 { Haptics.tap(); done(id) }
    }

    func pickFirst() { done(tiles.first?.1) }
}
