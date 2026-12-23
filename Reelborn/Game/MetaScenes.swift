import SpriteKit
import ReelbornCore

/// The hero's constellation: 10 stars joined by lines. Learned stars shine, the next one pulses.
final class ConstellationScene: MenuScene {
    override var showsRunBar: Bool { false }
    var hero: HeroID
    private var selected: String?
    init(hero: HeroID) { self.hero = hero; super.init(size: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override var backgroundArt: [String] { ["bg_constellation_empty", "bg_constellation"] }
    override var titleKey: String { "stars.title" }

    static let icons = ["talent_k_lion", "talent_k_loot", "talent_k_crystal", "talent_k_attack_heal", "talent_k_block_heal",
                        "talent_k_sun_wheel", "talent_k_nudge", "talent_k_arcana"]
    /// Every hero draws its own figure (15 stars): knight a sword, witch a crescent, rogue a lightning cut,
    /// necromancer a spiral, alchemist a flask.
    static func shape(for hero: HeroID) -> [CGPoint] {
        func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        switch hero {
        case .knight: return [P(0.000, 0.500), P(0.105, 0.500), P(0.200, 0.970), P(0.310, 0.740), P(0.440, 0.740), P(0.570, 0.740), P(0.700, 0.740), P(0.830, 0.700), P(1.000, 0.500), P(0.830, 0.300), P(0.700, 0.260), P(0.570, 0.260), P(0.440, 0.260), P(0.310, 0.260), P(0.200, 0.030)]
        case .witch: return [P(0.590, 0.933), P(0.456, 0.997), P(0.315, 0.976), P(0.192, 0.872), P(0.109, 0.703), P(0.080, 0.500), P(0.109, 0.297), P(0.192, 0.128), P(0.315, 0.024), P(0.456, 0.003), P(0.590, 0.067), P(0.471, 0.254), P(0.426, 0.412), P(0.426, 0.588), P(0.471, 0.746)]
        case .rogue: return [P(0.020, 0.100), P(0.089, 0.900), P(0.157, 0.100), P(0.226, 0.900), P(0.294, 0.100), P(0.363, 0.900), P(0.431, 0.100), P(0.500, 0.900), P(0.569, 0.100), P(0.637, 0.900), P(0.706, 0.100), P(0.774, 0.900), P(0.843, 0.100), P(0.911, 0.900), P(0.980, 0.100)]
        case .necromancer: return [P(0.500, 0.560), P(0.367, 0.502), P(0.457, 0.309), P(0.596, 0.294), P(0.730, 0.383), P(0.760, 0.662), P(0.633, 0.806), P(0.495, 0.854), P(0.356, 0.843), P(0.219, 0.772), P(0.098, 0.603), P(0.104, 0.288), P(0.225, 0.117), P(0.361, 0.034), P(0.500, 0.000)]
        case .alchemist: return [P(0.400, 1.000), P(0.400, 0.770), P(0.242, 0.673), P(0.096, 0.532), P(0.051, 0.351), P(0.118, 0.174), P(0.282, 0.046), P(0.500, 0.000), P(0.718, 0.046), P(0.882, 0.174), P(0.949, 0.351), P(0.904, 0.532), P(0.758, 0.673), P(0.600, 0.770), P(0.600, 1.000)]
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

        // The background still shows the knight's figure; until the empty sky art (prompt 400) arrives, dim it
        // so every hero's own figure reads on its own (Igor: «созвездия намешаны и наложены»).
        if !Art.has("bg_constellation_empty") {
            let veil = SKSpriteNode(color: UIColor(red: 0.02, green: 0.03, blue: 0.08, alpha: 0.62), size: CGSize(width: area.width * 0.78, height: size.height))
            veil.position = CGPoint(x: area.midX + area.width * 0.06, y: size.height / 2); veil.zPosition = -98
            stage.addChild(veil)
        }

        // Hero tabs: every hero, always (grey, never hidden). A hero of the full game is grey with a padlock and
        // opens the purchase screen; a hero not met yet is grey until its runs are played (see the hero screen).
        for (i, h) in HeroID.allCases.enumerated() {
            let paid = !Purchase.shared.heroOpen(h)
            let met = p.unlockedHeroes.contains(h) || Purchase.shared.unlocked   // the purchase opens all five heroes
            let b = ButtonNode(art: h == hero ? "btn_primary" : "btn_secondary", disabledArt: "btn_disabled", size: CGSize(width: 108 * u, height: 30 * u))
            // Wide enough for «Necromancer» at 12 pt on the small phone (it was 9 pt there).
            Theme.set(b.caption, Loc.t("hero.\(h.rawValue)"), size: max(12.5 * u, 12.5), font: Theme.title)
            b.caption.verticalAlignmentMode = .center
            Theme.fit(b.caption, width: 90 * u)
            b.position = CGPoint(x: area.minX + 58 * u, y: area.maxY - 64 * u - CGFloat(i) * 36 * u)
            if paid {
                b.isDimmed = true
                let lock = Art.sprite("icon_locked", side: 18 * u)
                lock.position = CGPoint(x: 50 * u, y: 9 * u); lock.zPosition = 3
                b.addChild(lock)
                b.action = { [weak self] in
                    guard let self else { return }
                    let back = self.hero
                    Purchase.offer { Director.shared.present(ConstellationScene(hero: back)) }
                }
            } else if met {
                b.action = { [weak self] in self?.hero = h; self?.selected = nil; self?.layout() }
            } else {
                b.isEnabled = false
            }
            stage.addChild(b); buttons.append(b)
        }

        let talents = Constellation.talents(for: hero)
        let box = CGRect(x: area.minX + 140 * u, y: area.minY + 92 * u, width: area.width - 172 * u, height: area.height - 172 * u)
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
            let paid = !learned && !Purchase.shared.starOpen(i)   // free trial: first stars only
            let open = !learned && !paid && (t.requires.map { p.talents.contains($0) } ?? true)
            let art = learned ? "talent_star_learned" : open ? "talent_star_available" : "talent_star_locked"
            // Never overlap a neighbour, on any screen: size by the nearest star.
            let near = (0..<talents.count).filter { $0 != i }.map { hypot(pos($0).x - pos(i).x, pos($0).y - pos(i).y) }.min() ?? 100 * u
            let side = min((Constellation.isMajor(i + 1) ? 60 : 46) * u, near * 0.9)
            let b = ButtonNode(art: art, size: CGSize(width: side, height: side))
            b.position = pos(i); b.zPosition = 3
            let ic = Art.sprite(Self.icons[i % Self.icons.count], side: side * 0.48); ic.zPosition = 1
            ic.alpha = learned || open ? 1 : 0.4
            b.addChild(ic)
            if paid {
                // A star of the full game is told apart from a star that only waits for the one before it.
                let lock = Art.sprite("icon_locked", side: max(14 * u, side * 0.42))
                lock.position = CGPoint(x: side * 0.32, y: -side * 0.3); lock.zPosition = 2
                b.addChild(lock)
            }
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

        // Back is always there: it used to be built after the guard below, so with no star selected (all open
        // stars lit) the screen had no way out (R12 QA).
        let back = ButtonNode(art: "btn_secondary", size: CGSize(width: 110 * u, height: 36 * u))
        Theme.set(back.caption, Loc.t("btn.back"), size: 14 * u, font: Theme.title)
        Theme.fit(back.caption, width: back.size.width * 0.8)
        back.caption.verticalAlignmentMode = .center
        back.position = CGPoint(x: area.minX + 58 * u, y: area.minY + 20 * u)
        back.action = { Director.shared.present(HomeScene()) }
        stage.addChild(back); buttons.append(back)

        // Info + buy. With nothing chosen, the first star not yet lit is shown (in the trial: the first paid one).
        if selected == nil { selected = talents.first(where: { !p.talents.contains($0.id) })?.id }
        guard let id = selected, let t = talents.first(where: { $0.id == id }) else { return }
        let learned = p.talents.contains(t.id)
        let paid = !learned && !Purchase.shared.starOpen(talents.firstIndex(where: { $0.id == id }) ?? 0)
        let open = !learned && (t.requires.map { p.talents.contains($0) } ?? true)
        let info = Theme.label(Self.describe(t.bonus), size: 15 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        info.position = CGPoint(x: area.midX - 60 * u, y: area.minY + 44 * u)
        Theme.fit(info, width: area.width * 0.5)
        stage.addChild(info)
        let buy = ButtonNode(art: "btn_primary", disabledArt: "btn_disabled", size: CGSize(width: 170 * u, height: 42 * u))
        Theme.set(buy.caption, learned ? Loc.t("stars.learned") : paid ? Loc.t("unlock.full") : Loc.t("stars.buy", t.cost), size: 16 * u, font: Theme.title)
        Theme.fit(buy.caption, width: buy.size.width * 0.82)
        buy.caption.verticalAlignmentMode = .center
        buy.position = CGPoint(x: area.maxX - 100 * u, y: area.minY + 44 * u)
        buy.isEnabled = paid || (open && p.stardust >= t.cost)
        buy.action = { [weak self] in
            guard let self else { return }
            if paid { let h = self.hero; Purchase.offer { Director.shared.present(ConstellationScene(hero: h)) }; return }
            if Store.profile.buy(talent: t.id, hero: self.hero) {
                Store.saveProfile()
                Haptics.hit(0.8); Sound.shared.play(.chime); Sound.shared.play(.sparkle)
                self.selected = nil
                self.layout()
                FX.bloom("vfx_rays", in: self.stage, at: CGPoint(x: self.area.midX, y: self.area.midY), side: 300 * self.u, z: 50, duration: 0.9, spin: 1)
            }
        }
        stage.addChild(buy); buttons.append(buy)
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
            let b = ButtonNode(art: tab == .enemies ? "tile_frame" : "", size: CGSize(width: tileW, height: tileH))
            b.position = CGPoint(x: x0 + tileW / 2 + CGFloat(i % cols) * (tileW + gap), y: y0 - tileH / 2 - CGFloat(i / cols) * (tileH + gap))
            let a = SKSpriteNode(texture: Art.first([e.art, "intent_unknown"]))
            let fill: CGFloat = tab == .enemies ? 0.74 : 1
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
                else {
                    // 1.0.2: a card not met yet says how it is earned (it used to be a bare «???»).
                    let m = ["priestess": "highPriestess", "hanged_man": "hangedMan"][e.id] ?? e.id
                    if let ms = Milestone(rawValue: m), !Store.profile.milestones.contains(ms) { lines = [Loc.t("ach.d.\(m)")] }
                }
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
