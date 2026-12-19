import SpriteKit
import ReelbornCore

/// The hero's constellation: 10 stars joined by lines. Learned stars shine, the next one pulses.
final class ConstellationScene: MenuScene {
    override var showsRunBar: Bool { false }
    var hero: HeroID
    private var selected: String?
    init(hero: HeroID) { self.hero = hero; super.init(size: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override var backgroundArt: [String] { ["bg_constellation"] }
    override var titleKey: String { "stars.title" }

    static let icons = ["talent_k_lion", "talent_k_loot", "talent_k_crystal", "talent_k_attack_heal", "talent_k_block_heal",
                        "talent_k_sun_wheel", "talent_k_nudge", "talent_k_arcana"]
    /// Every hero draws its own figure (15 stars): knight a sword, witch a crescent, rogue a lightning cut,
    /// necromancer a spiral, alchemist a flask.
    static func shape(for hero: HeroID) -> [CGPoint] {
        let n = 15
        switch hero {
        case .knight:
            var pts: [CGPoint] = []
            for i in 0..<n {
                let t: CGFloat = CGFloat(i) / CGFloat(n - 1)
                let bump: CGFloat = i == 3 ? 0.16 : (i == 4 ? -0.16 : 0)
                pts.append(CGPoint(x: 0.06 + 0.88 * t, y: 0.18 + 0.62 * t + bump))
            }
            return pts
        case .witch:
            var pts: [CGPoint] = []
            for i in 0..<n {
                let t: Double = Double(i) / Double(n - 1)
                let deg: Double = 200.0 - 220.0 * t
                let a: Double = deg * Double.pi / 180.0
                let r: Double = 0.42 - 0.08 * abs(t - 0.5)
                let x: Double = 0.5 + cos(a) * r * 1.05
                let y: Double = 0.42 + sin(a) * r * 1.2
                pts.append(CGPoint(x: x, y: y))
            }
            return pts
        case .rogue:
            var pts: [CGPoint] = []
            for i in 0..<n {
                let t: CGFloat = CGFloat(i) / CGFloat(n - 1)
                let base: CGFloat = i % 2 == 0 ? 0.28 : 0.72
                pts.append(CGPoint(x: 0.05 + 0.9 * t, y: base + (t - 0.5) * 0.2))
            }
            return pts
        case .necromancer:
            var pts: [CGPoint] = []
            for i in 0..<n {
                let t: Double = Double(i) / Double(n - 1)
                let a: Double = 3.2 * Double.pi * t + Double.pi / 2
                let r: Double = 0.06 + 0.4 * t
                let x: Double = 0.5 + cos(a) * r * 1.1
                let y: Double = 0.5 + sin(a) * r * 1.05
                pts.append(CGPoint(x: x, y: y))
            }
            return pts
        case .alchemist:
            var p = [CGPoint(x: 0.5, y: 0.97), CGPoint(x: 0.5, y: 0.78)]
            for i in 0..<13 {
                let deg: Double = 110.0 + 320.0 * Double(i) / 12.0
                let a: Double = deg * Double.pi / 180.0
                let x: Double = 0.5 + cos(a) * 0.36
                let y: Double = 0.38 + sin(a) * 0.38
                p.append(CGPoint(x: x, y: y))
            }
            return p
        }
    }

    override func build() {
        let p = Store.profile
        let dust = Theme.label("\(p.stardust)", size: 18 * u, color: Theme.fate)
        dust.horizontalAlignmentMode = .left
        dust.position = CGPoint(x: area.maxX - 70 * u, y: area.maxY - 22 * u)
        stage.addChild(dust)
        let di = Art.sprite("icon_stardust", side: 28 * u)
        di.position = CGPoint(x: dust.position.x - 17 * u, y: dust.position.y)
        stage.addChild(di)

        // Hero tabs (unlocked only).
        let heroes = HeroID.allCases.filter { p.unlockedHeroes.contains($0) }
        for (i, h) in heroes.enumerated() {
            let b = ButtonNode(art: h == hero ? "btn_primary" : "btn_secondary", size: CGSize(width: 96 * u, height: 30 * u))
            Theme.set(b.caption, Loc.t("hero.\(h.rawValue)"), size: 12.5 * u, font: Theme.title)
            b.caption.verticalAlignmentMode = .center
            Theme.fit(b.caption, width: 84 * u)
            b.position = CGPoint(x: area.minX + 52 * u, y: area.maxY - 64 * u - CGFloat(i) * 36 * u)
            b.action = { [weak self] in self?.hero = h; self?.selected = nil; self?.layout() }
            stage.addChild(b); buttons.append(b)
        }

        let talents = Constellation.talents(for: hero)
        let box = CGRect(x: area.minX + 120 * u, y: area.minY + 90 * u, width: area.width - 140 * u, height: area.height - 150 * u)
        let shape = Self.shape(for: hero)
        func pos(_ i: Int) -> CGPoint { CGPoint(x: box.minX + shape[i].x * box.width, y: box.minY + shape[i].y * box.height) }
        for i in 1..<talents.count {
            let a = pos(i - 1), b = pos(i)
            let path = CGMutablePath(); path.move(to: a); path.addLine(to: b)
            let line = SKShapeNode(path: path)
            let lit = p.talents.contains(talents[i].id)
            line.strokeColor = lit ? Theme.gold : UIColor(white: 1, alpha: 0.25)
            line.lineWidth = (lit ? 2.5 : 1.5) * u
            line.glowWidth = lit ? 3 * u : 0
            line.zPosition = 1
            stage.addChild(line)
        }
        for (i, t) in talents.enumerated() {
            let learned = p.talents.contains(t.id)
            let open = !learned && (t.requires.map { p.talents.contains($0) } ?? true)
            let art = learned ? "talent_star_learned" : open ? "talent_star_available" : "talent_star_locked"
            let side = (Constellation.isMajor(i + 1) ? 60 : 46) * u
            let b = ButtonNode(art: art, size: CGSize(width: side, height: side))
            b.position = pos(i); b.zPosition = 3
            let ic = Art.sprite(Self.icons[i % Self.icons.count], side: side * 0.48); ic.zPosition = 1
            ic.alpha = learned || open ? 1 : 0.4
            b.addChild(ic)
            if open {
                b.run(.repeatForever(.sequence([.scale(to: 1.1, duration: 0.6), .scale(to: 1, duration: 0.6)])))
                if selected == nil { selected = t.id }
            }
            if t.id == selected {
                let ring = Art.sprite("vfx_spark", side: 90 * u); ring.blendMode = .add; ring.alpha = 0.7; ring.zPosition = -1
                b.addChild(ring)
            }
            b.action = { [weak self] in self?.selected = t.id; self?.layout() }
            stage.addChild(b); buttons.append(b)
        }

        // Info + buy.
        guard let id = selected, let t = talents.first(where: { $0.id == id }) else { return }
        let learned = p.talents.contains(t.id)
        let open = !learned && (t.requires.map { p.talents.contains($0) } ?? true)
        let info = Theme.label(Self.describe(t.bonus), size: 15 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        info.position = CGPoint(x: area.midX - 60 * u, y: area.minY + 44 * u)
        Theme.fit(info, width: area.width * 0.5)
        stage.addChild(info)
        let buy = ButtonNode(art: "btn_primary", disabledArt: "btn_disabled", size: CGSize(width: 170 * u, height: 42 * u))
        Theme.set(buy.caption, learned ? Loc.t("stars.learned") : Loc.t("stars.buy", t.cost), size: 16 * u, font: Theme.title)
        buy.caption.verticalAlignmentMode = .center
        buy.position = CGPoint(x: area.maxX - 100 * u, y: area.minY + 44 * u)
        buy.isEnabled = open && p.stardust >= t.cost
        buy.action = { [weak self] in
            guard let self else { return }
            if Store.profile.buy(talent: t.id, hero: self.hero) {
                Store.saveProfile()
                Haptics.hit(0.8); Sound.shared.play(.chime); Sound.shared.play(.sparkle)
                self.selected = nil
                self.layout()
                FX.bloom("vfx_rays", in: self.stage, at: CGPoint(x: self.area.midX, y: self.area.midY), side: 300 * self.u, z: 50, duration: 0.9, spin: 1)
            }
        }
        stage.addChild(buy); buttons.append(buy)
        let back = ButtonNode(art: "btn_secondary", size: CGSize(width: 110 * u, height: 36 * u))
        Theme.set(back.caption, Loc.t("btn.back"), size: 14 * u, font: Theme.title)
        Theme.fit(back.caption, width: back.size.width * 0.8)
        back.caption.verticalAlignmentMode = .center
        back.position = CGPoint(x: area.minX + 58 * u, y: area.minY + 20 * u)
        back.action = { Director.shared.present(HomeScene()) }
        stage.addChild(back); buttons.append(back)
    }

    static func describe(_ b: RunStartBonus) -> String {
        var p: [String] = []
        if b.maxHP > 0 { p.append(Loc.t("out.maxHP", b.maxHP)) }
        if b.gold > 0 { p.append(Loc.t("tal.gold", b.gold)) }
        if b.fate > 0 { p.append(Loc.t("tal.fate", b.fate)) }
        for s in b.extraSymbols { p.append(Loc.t("tal.symbol", Describe.name(s))) }
        if b.shopDiscount > 0 { p.append(Loc.t("tal.discount", Int(b.shopDiscount * 100))) }
        if b.restHealBonus > 0 { p.append(Loc.t("tal.rest", b.restHealBonus)) }
        if b.removeStarting > 0 { p.append(Loc.t("tal.remove", b.removeStarting)) }
        if b.allyLevel > 0 { p.append(Loc.t("tal.allylvl")) }
        if let a = b.ally { p.append(Loc.t("tal.ally", Loc.t("ally.\(a.rawValue)"))) }
        for a in b.arcana { p.append(Loc.t("tal.arcana", Loc.t("arc.\(a.rawValue)"))) }
        return p.joined(separator: ", ")
    }
}

/// Codex: everything met so far. Unseen entries are silhouettes. Tap one for details.
final class CodexScene: MenuScene {
    override var showsRunBar: Bool { false }
    enum Tab: Int { case symbols, enemies, arcana }
    private var tab = Tab.symbols
    private var detail: String?
    private weak var scroller: SKNode?
    private var scrollY: CGFloat = 0, scrollMax: CGFloat = 0
    private var gridRect = CGRect.zero
    private var dragStart: CGPoint?, dragY0: CGFloat = 0, dragged = false
    override var backgroundArt: [String] { ["bg_codex", "bg_menu"] }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self) else { return }
        dragged = false
        dragStart = gridRect.contains(p) ? p : nil
        dragY0 = scrollY
        scroller?.removeAction(forKey: "fling")
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let s0 = dragStart, let p = touches.first?.location(in: self) else { return }
        if abs(p.y - s0.y) > 8 { dragged = true }
        guard dragged else { return }
        // Rubber band past the ends.
        var y = dragY0 + (p.y - s0.y)
        if y < 0 { y *= 0.35 } else if y > scrollMax { y = scrollMax + (y - scrollMax) * 0.35 }
        scrollY = y
        scroller?.position.y = y
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if dragged {
            dragStart = nil; dragged = false
            let target = min(max(0, scrollY), scrollMax)
            if target != scrollY {
                scrollY = target
                let a = SKAction.moveTo(y: target, duration: 0.25); a.timingMode = .easeOut
                scroller?.run(a, withKey: "fling")
            }
            return
        }
        dragStart = nil
        // Tiles scrolled out of the window are clipped, so they must not catch taps either.
        if let p = touches.first?.location(in: self), !gridRect.contains(p) {
            let all = buttons
            buttons = all.filter { $0.parent !== scroller }
            super.touchesEnded(touches, with: event)
            buttons = all
            return
        }
        super.touchesEnded(touches, with: event)
    }
    override var titleKey: String { "codex.title" }

    override func build() {
        let p = Store.profile
        let tabs: [(Tab, String)] = [(.symbols, "codex.symbols"), (.enemies, "codex.enemies"), (.arcana, "codex.arcana")]
        for (i, (t, key)) in tabs.enumerated() {
            let b = ButtonNode(art: t == tab ? "btn_primary" : "btn_secondary", size: CGSize(width: 120 * u, height: 30 * u))
            Theme.set(b.caption, Loc.t(key), size: 13 * u, font: Theme.title)
            b.caption.verticalAlignmentMode = .center
            b.position = CGPoint(x: area.midX + CGFloat(i - 1) * 130 * u, y: area.maxY - 52 * u)
            b.action = { [weak self] in self?.tab = t; self?.detail = nil; self?.scrollY = 0; self?.layout() }
            stage.addChild(b); buttons.append(b)
        }
        var entries: [(id: String, art: String, seen: Bool)] = []
        switch tab {
        case .symbols:
            entries = Catalog.symbols.filter { !$0.isCurse || p.codexSymbols.contains($0.id) }.map { ($0.id, $0.art, p.codexSymbols.contains($0.id)) }
        case .enemies:
            entries = Bestiary.enemies.map { ($0.id, $0.art, p.codexEnemies.contains($0.id)) }
        case .arcana:
            entries = ArcanaID.allCases.map { ($0.rawValue, $0.art, p.codexArcana.contains($0)) }
        }
        let seen = entries.filter(\.seen).count
        let count = Theme.label("\(seen) / \(entries.count)", size: 14 * u, color: Theme.gold)
        count.position = CGPoint(x: area.maxX - 50 * u, y: area.maxY - 52 * u)
        stage.addChild(count)

        let detailW = area.width * 0.3
        let grid = CGRect(x: area.minX, y: area.minY + 46 * u, width: area.width - detailW - 10 * u, height: area.height - 120 * u)
        // Igor: big, even tiles in a vertical scroll instead of many tiny ones squeezed on one screen.
        let gap = 12 * u
        let tileW: CGFloat = tab == .arcana ? 84 * u : 96 * u
        let tileH: CGFloat = tab == .arcana ? tileW / 0.62 : tileW
        let cols = max(1, Int((grid.width + gap) / (tileW + gap)))
        let rows = Int(ceil(Double(entries.count) / Double(cols)))
        let blockW = CGFloat(cols) * (tileW + gap) - gap
        let contentH = CGFloat(rows) * (tileH + gap) - gap + 8 * u
        let crop = SKCropNode()
        let mask = SKSpriteNode(color: .white, size: grid.size)
        mask.position = CGPoint(x: grid.midX, y: grid.midY)
        crop.maskNode = mask
        crop.zPosition = 5
        stage.addChild(crop)
        let content = SKNode()
        crop.addChild(content)
        scroller = content
        scrollMax = max(0, contentH - grid.height)
        scrollY = min(max(0, scrollY), scrollMax)
        content.position = CGPoint(x: 0, y: scrollY)
        gridRect = grid
        let x0 = grid.midX - blockW / 2
        let y0 = grid.maxY - 4 * u
        let selected = detail ?? entries.first(where: \.seen)?.id
        for (i, e) in entries.enumerated() {
            let b = ButtonNode(art: tab == .enemies ? "machine_slot" : "", size: CGSize(width: tileW, height: tileH))
            b.position = CGPoint(x: x0 + tileW / 2 + CGFloat(i % cols) * (tileW + gap), y: y0 - tileH / 2 - CGFloat(i / cols) * (tileH + gap))
            let a = SKSpriteNode(texture: Art.first([e.art, "intent_unknown"]))
            let fill: CGFloat = tab == .enemies ? 0.84 : 1
            if let t = a.texture { let k = min(tileW * fill / t.size().width, tileH * fill / t.size().height); a.size = CGSize(width: t.size().width * k, height: t.size().height * k) }
            a.zPosition = 1
            if !e.seen { Self.silhouette(a) }
            b.addChild(a)
            if e.id == selected {
                let ring = Art.sprite(Art.has("tile_highlight") ? "tile_highlight" : "vfx_rays", side: 10)
                ring.size = CGSize(width: tileW * 1.14, height: tileH * 1.1)
                ring.blendMode = .add; ring.color = Theme.gold; ring.colorBlendFactor = 0.6; ring.zPosition = 2
                ring.run(.repeatForever(.sequence([.fadeAlpha(to: 1, duration: 0.6), .fadeAlpha(to: 0.5, duration: 0.6)])))
                b.addChild(ring)
            }
            b.action = { [weak self] in self?.detail = e.id; self?.layout() }
            content.addChild(b); buttons.append(b)
        }
        // Detail panel.
        if let d = detail ?? entries.first(where: \.seen)?.id, let e = entries.first(where: { $0.id == d }) {
            let x = area.maxX - detailW / 2
            let pic = SKSpriteNode(texture: Art.first([e.art]))
            if let t = pic.texture { let k = min(detailW * 0.7 / t.size().width, area.height * 0.4 / t.size().height); pic.size = CGSize(width: t.size().width * k, height: t.size().height * k) }
            pic.position = CGPoint(x: x, y: area.maxY - 80 * u - pic.size.height / 2)
            if !e.seen { Self.silhouette(pic) }
            stage.addChild(pic)
            let name: String
            var lines: [String] = []
            switch tab {
            case .symbols:
                name = Describe.name(e.id)
                if e.seen { let d = Catalog.symbol(e.id); lines = [Loc.t("rarity.\(d.rarity.rawValue)")] + Describe.lines(d) }
            case .enemies:
                name = Loc.t("enemy.\(e.id)")
                let lore = "lore.\(e.id)"
                if e.seen, Loc.t(lore) != lore { lines = [Loc.t(lore)] }
            case .arcana:
                name = Loc.t("arc.\(e.id)")
                let lore = "lore.arcana.\(e.id)"
                if e.seen { lines = [Loc.t("arcd.\(e.id)")] + (Loc.t(lore) != lore ? [Loc.t(lore)] : []) }
            }
            let n = Theme.label(e.seen ? name : "???", size: 17 * u, font: Theme.title, color: Theme.gold)
            n.position = CGPoint(x: x, y: pic.position.y - pic.size.height / 2 - 16 * u)
            Theme.fit(n, width: detailW)
            stage.addChild(n)
            var y = n.position.y - 22 * u
            for l in lines.prefix(6) {
                let t = Theme.paragraph(l, size: 13 * u, width: detailW, maxLines: 4)
                t.position = CGPoint(x: x, y: y); stage.addChild(t)
                y -= CGFloat(max(1, t.children.count)) * 15 * u + 6 * u
            }
        }
        let back = ButtonNode(art: "btn_secondary", size: CGSize(width: 110 * u, height: 36 * u))
        Theme.set(back.caption, Loc.t("btn.back"), size: 14 * u, font: Theme.title)
        Theme.fit(back.caption, width: back.size.width * 0.8)
        back.caption.verticalAlignmentMode = .center
        back.position = CGPoint(x: area.minX + 58 * u, y: area.minY + 20 * u)
        back.action = { Director.shared.present(HomeScene()) }
        stage.addChild(back); buttons.append(back)
    }

    /// An unseen entry: a dark silhouette with a pale rim (the same art, tinted), so the shape reads on the dark slot.
    private static func silhouette(_ s: SKSpriteNode) {
        let rim = SKSpriteNode(texture: s.texture, size: CGSize(width: s.size.width * 1.07, height: s.size.height * 1.07))
        rim.color = Theme.fate; rim.colorBlendFactor = 1; rim.alpha = 0.75; rim.blendMode = .add
        rim.zPosition = -0.5
        s.addChild(rim)
        s.color = UIColor(red: 0.24, green: 0.21, blue: 0.36, alpha: 1); s.colorBlendFactor = 1; s.alpha = 1
    }
}
