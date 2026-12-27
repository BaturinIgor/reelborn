import SpriteKit
import ReelbornCore

/// After a won fight: gold (and arcana / ally) fly in on their own, then the player picks one of
/// three symbols for the bag, or skips.
final class RewardScene: SKScene {
    var safe = UIEdgeInsets.zero
    private let stage = SKNode()
    private var u: CGFloat = 1
    private var cards: [(SKSpriteNode, String)] = []
    private var skip: ButtonNode?
    private var picked = false
    private var arcanaNodes: [(SKNode, ArcanaID)] = []
    private var arcanaPick: ArcanaID?
    private var arcanaHint = false

    private var run: RunState { Director.shared.run }

    override func didMove(to view: SKView) {
        backgroundColor = Theme.ink
        if stage.parent == nil { addChild(stage) }
        layout()
        intro()
    }

    override func didChangeSize(_ oldSize: CGSize) { if stage.parent != nil, !cards.isEmpty { layout() } }

    func layout() {
        guard size.width > 10, let offer = run.reward else { return }
        stage.removeAllChildren(); cards = []; arcanaNodes = []; arcanaHint = false
        let l = max(safe.left, 12), r = max(safe.right, 12)
        let area = CGRect(x: l, y: max(safe.bottom, 8), width: size.width - l - r,
                          height: size.height - max(safe.bottom, 8) - max(safe.top, 8))
        u = min(area.height / 390, area.width / 760)

        let bg = SKSpriteNode(texture: Art.first(["bg_act\(run.act)_battle", "bg_act1_battle"]))
        if let t = bg.texture {
            let k = max(size.width / t.size().width, size.height / t.size().height)
            bg.size = CGSize(width: t.size().width * k, height: t.size().height * k)
        }
        bg.position = CGPoint(x: size.width / 2, y: size.height / 2); bg.zPosition = -100
        stage.addChild(bg)
        let shade = SKSpriteNode(color: UIColor(white: 0, alpha: 0.55), size: size)
        shade.position = bg.position; shade.zPosition = -99
        stage.addChild(shade)

        let title = Theme.label(Loc.t("reward.title"), size: 30 * u, font: Theme.title, color: Theme.gold)
        title.position = CGPoint(x: area.midX, y: area.maxY - 24 * u)
        title.name = "title"
        stage.addChild(title)

        // Loot row: gold, arcana, ally (already granted when the player continues).
        var loot: [SKNode] = []
        let goldNode = SKNode()
        let coin = Art.sprite("vfx_coin", side: 30 * u); coin.position = CGPoint(x: -26 * u, y: 0)
        goldNode.addChild(coin)
        let gl = Theme.label(Loc.t("reward.gold", offer.gold), size: 18 * u, color: Theme.gold)
        gl.horizontalAlignmentMode = .left; gl.position = CGPoint(x: -6 * u, y: 0)
        goldNode.addChild(gl)
        loot.append(goldNode)
        if let a = offer.arcana, offer.arcanaAlt != nil, arcanaChosen {
            // Picked on the big choice screen: show only the kept card in the loot row.
            let x = arcanaPick ?? a
            let n = SKNode()
            let card = Art.sprite(x.art, height: 64 * u); card.position = CGPoint(x: -40 * u, y: 0)
            n.addChild(card)
            let t = Theme.label(Loc.t("arc.\(x.rawValue)"), size: 15 * u, font: Theme.title, color: Theme.fate)
            t.horizontalAlignmentMode = .left; t.position = CGPoint(x: -14 * u, y: 10 * u); n.addChild(t)
            Theme.fit(t, width: 150 * u)
            let d = Theme.label(Loc.t("arcd.\(x.rawValue)"), size: 12 * u, color: Theme.cream, stroke: 2.5)
            d.horizontalAlignmentMode = .left; d.position = CGPoint(x: -14 * u, y: -10 * u); n.addChild(d)
            // R10: "Wheel of Fortun|" ran under the first card; both lines stay in the loot column, above the cards.
            Theme.fit(t, width: 150 * u)
            Theme.fit(d, width: 150 * u)
            n.zPosition = 6
            loot.append(n)
        } else if let a = offer.arcana, let b = offer.arcanaAlt {
            // Two arcana: tap one to keep it (the first is chosen until the player picks the other).
            for (i, x) in [a, b].enumerated() {
                let n = SKNode()
                let card = Art.sprite(x.art, height: 64 * u); card.position = CGPoint(x: -40 * u, y: 0)
                n.addChild(card)
                let t = Theme.label(Loc.t("arc.\(x.rawValue)"), size: 14 * u, font: Theme.title, color: Theme.fate)
                t.horizontalAlignmentMode = .left; t.position = CGPoint(x: -14 * u, y: 10 * u); n.addChild(t)
                Theme.fit(t, width: 130 * u)
                let d = Theme.label(Loc.t("arcd.\(x.rawValue)"), size: 12 * u, color: Theme.cream, stroke: 2.5)
                d.horizontalAlignmentMode = .left; d.position = CGPoint(x: -14 * u, y: -10 * u); n.addChild(d)
                Theme.fit(d, width: 130 * u)
                // Selection ring behind the kept card (Igor's gold frame), so "chosen" reads at a glance.
                let ring = Art.sprite("tile_highlight", side: 86 * u)
                ring.blendMode = .add; ring.position = card.position; ring.zPosition = -1; ring.name = "ring"
                ring.alpha = i == 0 ? 1 : 0
                n.addChild(ring)
                n.alpha = i == 0 ? 1 : 0.6
                n.userData = ["a": n.alpha]
                arcanaNodes.append((n, x))
                loot.append(n)
            }
            arcanaPick = a
            arcanaHint = true
        } else if let a = offer.arcana {
            let n = SKNode()
            let card = Art.sprite(a.art, height: 64 * u); card.position = CGPoint(x: -40 * u, y: 0)
            n.addChild(card)
            let t = Theme.label(Loc.t("arc.\(a.rawValue)"), size: 15 * u, font: Theme.title, color: Theme.fate)
            t.horizontalAlignmentMode = .left; t.position = CGPoint(x: -14 * u, y: 10 * u); n.addChild(t)
            let d = Theme.label(Loc.t("arcd.\(a.rawValue)"), size: 11 * u, color: Theme.cream, stroke: 2.5)
            d.horizontalAlignmentMode = .left; d.position = CGPoint(x: -14 * u, y: -10 * u); n.addChild(d)
            // R10: "Wheel of Fortun|" ran under the first card; both lines stay in the loot column, above the cards.
            Theme.fit(t, width: 150 * u)
            Theme.fit(d, width: 150 * u)
            n.zPosition = 6
            loot.append(n)
        }
        if let al = offer.ally {
            let n = SKNode()
            let p = Art.sprite(al.art, height: 64 * u); p.position = CGPoint(x: -36 * u, y: 0); n.addChild(p)
            let t = Theme.label(Loc.t("ally.\(al.rawValue)"), size: 15 * u, font: Theme.title, color: Theme.heal)
            t.horizontalAlignmentMode = .left; t.position = CGPoint(x: -6 * u, y: 0); n.addChild(t)
            loot.append(n)
        }
        // Loot sits in a column on the left, so the symbol cards get the full height (they were ~119 pt wide and
        // their text didn't fit: Igor's playtest).
        let lootX = area.minX + min(110 * u, area.width * 0.13)
        let cardsMidX = area.minX + area.width * 0.6
        title.position.x = cardsMidX
        let lootY = title.position.y - 50 * u
        let lootStep = min(86 * u, (area.height - 90 * u) / CGFloat(max(1, loot.count)))
        for (i, n) in loot.enumerated() {
            n.position = CGPoint(x: lootX, y: area.maxY - 70 * u - CGFloat(i) * lootStep)
            n.name = "loot"
            stage.addChild(n)
        }
        if arcanaHint, !arcanaChosen, let a = offer.arcana, let b = offer.arcanaAlt {
            buildArcanaChoice(a, b, area: area)
        }
        if arcanaHint, !arcanaChosen, let f = arcanaNodes.first?.0, let l = arcanaNodes.last?.0 {
            let hint = Theme.label(Loc.t("reward.arcana_pick"), size: 13 * u, font: Theme.title, color: Theme.fate, stroke: 3)
            hint.position = CGPoint(x: lootX + 20 * u, y: l.position.y - 46 * u)
            _ = f
            hint.zPosition = 3
            Theme.fit(hint, width: 260 * u)
            stage.addChild(hint)
            hint.run(.repeatForever(.sequence([.fadeAlpha(to: 0.6, duration: 0.7), .fadeAlpha(to: 1, duration: 0.7)])))
        }

        // Symbol cards.
        let pick = Theme.label(Loc.t("reward.pick"), size: 15 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        pick.position = CGPoint(x: cardsMidX, y: title.position.y - 34 * u)
        stage.addChild(pick)
        let skipH = 44 * u
        let cardTop = pick.position.y - 14 * u
        let cardH = cardTop - (area.minY + skipH + 14 * u)
        let tarot = Art.has("card_reward")
        let cardW = min(cardH * (tarot ? 0.616 : 0.72), area.width * 0.72 / 3.4)
        let gap = cardW * 0.18
        let total = CGFloat(offer.symbols.count) * cardW + CGFloat(max(0, offer.symbols.count - 1)) * gap
        // R13: a loot line level with the cards ended under the first card («Wheel of Fortun|» on the elite reward).
        // Now that the cards' left edge is known, every such line is narrowed to the room it really has.
        let cardsLeft = cardsMidX - total / 2
        for n in loot {
            for case let l as SKLabelNode in n.children where l.horizontalAlignmentMode == .left {
                guard n.position.y + l.position.y - 10 * u < cardTop else { continue }
                let avail = cardsLeft - (n.position.x + l.position.x) - 8 * u
                let w = l.frame.width
                if avail > 20 * u, w > avail { let k = avail / w; l.xScale *= k; l.yScale *= k }
            }
        }
        for (i, id) in offer.symbols.enumerated() {
            let c = makeCard(id, size: CGSize(width: cardW, height: tarot ? min(cardH, cardW / 0.616) : cardH))
            c.position = CGPoint(x: cardsMidX - total / 2 + cardW / 2 + CGFloat(i) * (cardW + gap), y: cardTop - cardH / 2)
            c.zPosition = 10
            stage.addChild(c)
            cards.append((c, id))
            // "?" opens the full symbol card: every rule at a readable size.
            let side = max(30 * u, cardW * 0.2)
            let q = SKSpriteNode(texture: Art.tex("btn_round"), size: CGSize(width: side, height: side))
            q.name = "info"
            q.position = CGPoint(x: cardW / 2 - side * 0.35, y: c.size.height / 2 - side * 0.35)
            q.zPosition = 8
            let ql = Theme.label("?", size: side * 0.55, font: Theme.title, color: Theme.cream, stroke: 3)
            ql.verticalAlignmentMode = .center
            ql.zPosition = 1
            q.addChild(ql)
            q.run(.repeatForever(.sequence([.scale(to: 1.08, duration: 0.7), .scale(to: 1, duration: 0.7)])))
            c.addChild(q)
        }

        let skip = ButtonNode(art: "btn_secondary", size: CGSize(width: 150 * u, height: skipH))
        Theme.set(skip.caption, Loc.t("reward.skip"), size: 16 * u, font: Theme.title)
        skip.caption.verticalAlignmentMode = .center
        skip.position = CGPoint(x: cardsMidX, y: area.minY + skipH / 2 + 2 * u)
        skip.zPosition = 20
        skip.action = { [weak self] in self?.choose(nil) }
        stage.addChild(skip)
        self.skip = skip
    }

    private func makeCard(_ id: String, size: CGSize) -> SKSpriteNode {
        let d = Catalog.symbol(id)
        if Art.has("card_reward") { return makeTarotCard(id, d: d, size: size) }
        let card = SKSpriteNode(texture: Art.first(["panel_small", "panel_large"]), size: size)
        let art = Art.sprite(d.art, side: size.width * 0.62)
        art.position = CGPoint(x: 0, y: size.height * 0.2)
        art.zPosition = 2
        card.addChild(art)
        let name = Theme.label(Describe.name(id), size: 15 * u, font: Theme.title, color: Describe.rarityColor(d.rarity), stroke: 3)
        name.position = CGPoint(x: 0, y: -size.height * 0.1)
        name.zPosition = 3
        Theme.fit(name, width: size.width * 0.86)
        card.addChild(name)
        let rarity = Theme.label(Loc.t("rarity.\(d.rarity.rawValue)"), size: 10 * u, color: Theme.dim, stroke: 2)
        rarity.position = CGPoint(x: 0, y: -size.height * 0.1 - 15 * u)
        rarity.zPosition = 3
        card.addChild(rarity)
        let ts = max(Theme.minText, 11 * u), tw = size.width * 0.84
        let top = -size.height * 0.1 - 33 * u, bottom = -size.height * 0.46
        let cap = max(1, Int((top - bottom) / (ts * 1.22)))
        let t = Theme.block(Self.cardLines(Describe.lines(d), size: ts, width: tw, cap: cap), size: ts, width: tw)
        t.position = CGPoint(x: 0, y: top)
        t.zPosition = 3
        card.addChild(t)
        return card
    }

    /// Igor's tarot reward card: symbol in the ring, effect text under it, name on the ribbon, rarity at the foot.
    private func makeTarotCard(_ id: String, d: SymbolDef, size: CGSize) -> SKSpriteNode {
        let rare = d.rarity >= .rare && Art.has("card_reward_rare")
        let card = SKSpriteNode(texture: Art.tex(rare ? "card_reward_rare" : "card_reward"), size: size)
        let h = size.height, w = size.width
        // Effect text: under the ring and above the name ribbon; what does not fit there goes to the foot
        // (the rarity line gives way, the name colour already shows it). The ribbon is never covered.
        // A symbol with many rules gets a smaller picture and more text room: a rule is never dropped.
        let ts = max(Theme.minText, 10.5 * u), lineH = ts * 1.22
        var tw = w * 0.8
        let footTop = -h * 0.29
        var footBottom = -h * 0.44
        var footCap = max(0, Int((footTop - footBottom) / lineH))
        let rules = Describe.lines(d)
        var artSide = w * 0.42, artY = h * 0.2, upperTop = -h * 0.01
        // Smaller picture first, then wider text, then a deeper foot: a rule is never dropped.
        let tiers: [(Double, Double, Double, Double, Double)] = [
            (0.42, 0.2, -0.01, 0.8, 0.44), (0.32, 0.225, 0.07, 0.8, 0.44),
            (0.25, 0.245, 0.125, 0.8, 0.44), (0.25, 0.245, 0.125, 0.9, 0.47)]
        func setTier(_ k: Int) -> (needed: Int, upperCap: Int) {
            let (sd, ay, ut, tf, fb) = tiers[k]
            artSide = w * CGFloat(sd); artY = h * CGFloat(ay); upperTop = h * CGFloat(ut)
            tw = w * CGFloat(tf); footBottom = -h * CGFloat(fb)
            footCap = max(0, Int((footTop - footBottom) / lineH))
            let needed = rules.reduce(0) { $0 + Theme.wrap($1, font: Theme.number, size: ts, width: tw).count }
            return (needed, max(1, Int((upperTop + h * 0.19) / lineH)))
        }
        // R11 (the Anvil): first try to keep every rule above the ribbon, so the rarity line stays at the foot;
        // the picture gives way for that. Only a symbol too wordy for any picture size spills under the ribbon.
        var pick = -1
        for k in tiers.indices {
            let t = setTier(k)
            if t.needed <= t.upperCap { pick = k; break }
        }
        if pick < 0 {
            pick = tiers.count - 1
            for k in tiers.indices {
                let t = setTier(k)
                let (a, b) = Self.splitRules(rules, size: ts, width: tw, upperCap: t.upperCap, footCap: footCap)
                if a.count + b.count >= t.needed { pick = k; break }
            }
        }
        _ = setTier(pick)
        let art = Art.sprite(d.art, side: artSide)
        art.position = CGPoint(x: 0, y: artY)
        art.zPosition = 2
        card.addChild(art)
        if rare {
            let glow = Art.sprite("vfx_rays", side: artSide * 2.1)
            glow.blendMode = .add; glow.alpha = 0.45; glow.position = art.position; glow.zPosition = 1
            glow.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 14)))
            card.addChild(glow)
        }
        let upperCap = max(1, Int((upperTop + h * 0.19) / lineH))
        // Whole rules stay on one side of the ribbon: a rule never starts above it and ends below it.
        let (upper, foot) = Self.splitRules(Describe.lines(d), size: ts, width: tw, upperCap: upperCap, footCap: footCap)
        let up = Theme.block(upper, size: ts, width: tw)
        up.position = CGPoint(x: 0, y: upperTop - ts * 0.6)
        up.zPosition = 3
        card.addChild(up)
        if !foot.isEmpty {
            let fb = Theme.block(foot, size: ts, width: tw)
            fb.position = CGPoint(x: 0, y: footTop - ts * 0.6)
            fb.zPosition = 3
            card.addChild(fb)
        }
        let name = Theme.label(Describe.name(id), size: 14 * u, font: Theme.title, color: Describe.rarityColor(d.rarity), stroke: 3)
        name.verticalAlignmentMode = .center
        name.position = CGPoint(x: 0, y: -h * 0.235)
        name.zPosition = 4
        Theme.fit(name, width: w * 0.62)
        card.addChild(name)
        if foot.isEmpty {
            let rarity = Theme.label(Loc.t("rarity.\(d.rarity.rawValue)"), size: 10 * u, color: Theme.dim, stroke: 2)
            rarity.verticalAlignmentMode = .center
            rarity.position = CGPoint(x: 0, y: -h * 0.36)
            rarity.zPosition = 3
            Theme.fit(rarity, width: w * 0.8)
            card.addChild(rarity)
        }
        return card
    }

    /// Every rule line of a symbol, wrapped, at most `cap` lines: whole rules are dropped from the end first,
    /// and a rule is only cut (at a line break) when the first one alone is too long.
    private static func cardLines(_ rules: [String], size: CGFloat, width: CGFloat, cap: Int) -> [String] {
        var out: [String] = []
        for (i, r) in rules.enumerated() {
            let l = Theme.wrap(r, font: Theme.number, size: size, width: width)
            if out.count + l.count > cap {
                if i == 0 { out = Theme.capped(r, size: size, width: width, maxLines: cap) }
                break
            }
            out += l
        }
        return out
    }

    /// Rules in order: as many whole rules above the ribbon as fit, the rest whole below it.
    /// Only when one rule alone is taller than both areas is it cut (at a line break).
    private static func splitRules(_ rules: [String], size: CGFloat, width: CGFloat, upperCap: Int, footCap: Int) -> ([String], [String]) {
        var upper: [String] = [], foot: [String] = [], below = false
        for r in rules {
            let l = Theme.wrap(r, font: Theme.number, size: size, width: width)
            if !below, upper.count + l.count <= upperCap { upper += l; continue }
            below = true
            if foot.count + l.count <= footCap { foot += l; continue }
            if upper.isEmpty && foot.isEmpty {
                let all = Array(l.prefix(upperCap + footCap))
                return (Array(all.prefix(upperCap)), Array(all.dropFirst(upperCap)))
            }
            break
        }
        return (upper, foot)
    }

    private func intro() {
        for (i, (c, id)) in cards.enumerated() {
            let to = c.position
            c.position = CGPoint(x: to.x, y: to.y - 60 * u); c.alpha = 0
            // Each card lands with a flash in its rarity colour; rare and better get a bigger one and a sting.
            let r = Catalog.symbol(id).rarity
            let land = SKAction.run { [weak self] in
                guard let self, r >= .uncommon else { return }
                let col = Describe.rarityColor(r)
                FX.bloom("vfx_rays", in: self.stage, at: to, side: c.size.width * (r >= .rare ? 2.2 : 1.5), z: c.zPosition - 1,
                         duration: r >= .rare ? 1.0 : 0.6, spin: 0.8, peak: r >= .rare ? 0.8 : 0.5)
                FX.burst(in: self.stage, at: to, count: r >= .rare ? 14 : 7, radius: c.size.width * 0.8, size: 14 * self.u, z: c.zPosition + 1, color: col)
                if r >= .rare { Sound.shared.play(.crit, volume: 0.7); Haptics.hit(0.6) } else { Sound.shared.play(.sparkle, volume: 0.5, pitch: 1.1) }
            }
            c.run(.sequence([.wait(forDuration: 0.25 + Double(i) * 0.12 + (r >= .rare ? 0.15 : 0)),
                             .group([.fadeIn(withDuration: 0.25), .move(to: to, duration: 0.3)]), land,
                             .scale(to: r >= .rare ? 1.1 : 1.04, duration: 0.07), .scale(to: 1, duration: 0.12)]))
            c.run(.repeatForever(.sequence([.wait(forDuration: 1.2 + Double(i) * 0.3),
                                             .scale(to: 1.03, duration: 0.35), .scale(to: 1, duration: 0.35)])))
        }
        stage.enumerateChildNodes(withName: "loot") { n, _ in
            let target = (n.userData?["a"] as? CGFloat) ?? 1
            n.setScale(0.2); n.alpha = 0
            n.run(.group([.fadeAlpha(to: target, duration: 0.2), .scale(to: 1, duration: 0.3)]))
        }
        Haptics.tick()
        if Director.shared.shot != nil {
            run(.wait(forDuration: 1.3)) { Director.shared.snapshot("ready") }   // store shot: all three cards have landed
            run(.wait(forDuration: 2.0)) { [weak self] in self?.choose(self?.cards.first?.1) }
        }
    }

    private var arcanaChosen = false
    private var choiceLayer: SKNode?
    private var choiceCards: [(SKNode, ArcanaID)] = []

    /// Elites and bosses: a full-screen "keep one" moment with two big tarot cards, before the symbol pick.
    private func buildArcanaChoice(_ a: ArcanaID, _ b: ArcanaID, area: CGRect) {
        let layer = SKNode(); layer.zPosition = 200
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.94), size: CGSize(width: size.width * 1.2, height: size.height * 1.2))
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        layer.addChild(dim)
        let head = Theme.label(Loc.t("reward.arcana_pick"), size: 26 * u, font: Theme.title, color: Theme.gold, stroke: 4)
        head.position = CGPoint(x: area.midX, y: area.maxY - 30 * u)
        Theme.fit(head, width: area.width * 0.8)
        layer.addChild(head)
        let cardH = area.height * 0.5
        choiceCards = []
        for (i, x) in [a, b].enumerated() {
            let n = SKNode()
            n.position = CGPoint(x: area.midX + (i == 0 ? -1 : 1) * area.width * 0.22, y: area.midY + 22 * u)
            let rays = Art.sprite("vfx_rays", side: cardH * 1.3)
            rays.blendMode = .add; rays.alpha = 0.3
            rays.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 18)))
            n.addChild(rays)
            let card = Art.arcanaCard(x, height: cardH); card.zPosition = 1; card.name = "card"
            n.addChild(card)
            let name = Theme.label(Loc.t("arc.\(x.rawValue)"), size: 19 * u, font: Theme.title, color: Theme.fate, stroke: 3)
            name.position = CGPoint(x: 0, y: -cardH / 2 - 20 * u); name.zPosition = 2
            Theme.fit(name, width: area.width * 0.38)
            n.addChild(name)
            let d = Theme.paragraph(Loc.t("arcd.\(x.rawValue)"), size: 13 * u, color: Theme.cream, stroke: 2.5,
                                    width: area.width * 0.38, maxLines: 3)
            d.position = CGPoint(x: 0, y: -cardH / 2 - 42 * u); d.zPosition = 2
            n.addChild(d)
            n.alpha = 0; n.setScale(0.7)
            n.run(.sequence([.wait(forDuration: 0.15 + Double(i) * 0.15),
                             .group([.fadeIn(withDuration: 0.25), .scale(to: 1, duration: 0.3)])]))
            card.run(.repeatForever(.sequence([.moveBy(x: 0, y: 4 * u, duration: 1.1 + Double(i) * 0.2),
                                               .moveBy(x: 0, y: -4 * u, duration: 1.1 + Double(i) * 0.2)])))
            layer.addChild(n)
            choiceCards.append((n, x))
        }
        stage.addChild(layer)
        choiceLayer = layer
        if Director.shared.shot != nil {
            run(.wait(forDuration: 1.4)) { [weak self] in self?.keepArcana(a) }
        }
    }

    private func keepArcana(_ x: ArcanaID) {
        guard let layer = choiceLayer, !arcanaChosen else { return }
        arcanaChosen = true
        arcanaPick = x
        Haptics.hit(0.6); Sound.shared.play(.fateFull, volume: 0.7)
        for (n, a) in choiceCards {
            if a == x {
                n.run(.sequence([.scale(to: 1.15, duration: 0.15), .scale(to: 1.05, duration: 0.15)]))
                FX.burst(in: layer, at: n.position, count: 16, radius: 120 * u, size: 26 * u, z: 5)
            } else {
                n.run(.group([.fadeAlpha(to: 0.15, duration: 0.25), .scale(to: 0.85, duration: 0.25)]))
            }
        }
        layer.run(.sequence([.wait(forDuration: 0.7), .fadeOut(withDuration: 0.25), .run { [weak self] in
            self?.choiceLayer = nil
            self?.layout()
        }]))
    }

    private func pickArcana(_ a: ArcanaID) {
        guard arcanaPick != a else { return }
        arcanaPick = a
        Haptics.tap(); Sound.shared.play(.page)
        for (n, x) in arcanaNodes {
            let on = x == a
            n.childNode(withName: "ring")?.run(.fadeAlpha(to: on ? 1 : 0, duration: 0.15))
            n.run(.group([.fadeAlpha(to: on ? 1 : 0.6, duration: 0.15),
                          .sequence([.scale(to: on ? 1.12 : 0.95, duration: 0.1), .scale(to: on ? 1 : 0.95, duration: 0.1)])]))
        }
    }

    private func choose(_ id: String?) {
        guard !picked else { return }
        picked = true
        Haptics.tap(); Sound.shared.play(.open, volume: 0.8)
        if let id, let c = cards.first(where: { $0.1 == id })?.0 {
            FX.bloom("vfx_rays", in: stage, at: c.position, side: c.size.width * 2.2, z: 5, duration: 0.7, spin: 0.8)
            c.run(.sequence([.scale(to: 1.15, duration: 0.12), .group([.scale(to: 0.3, duration: 0.35), .fadeOut(withDuration: 0.35),
                                                                       .move(to: CGPoint(x: size.width / 2, y: 0), duration: 0.35)])]))
            for (o, oid) in cards where oid != id { o.run(.fadeAlpha(to: 0.2, duration: 0.2)) }
        }
        run(.wait(forDuration: 0.6)) {
            Director.shared.run.takeReward(symbol: id, arcana: self.arcanaPick)
            Director.shared.route()
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !picked, let p = touches.first?.location(in: self) else { return }
        if choiceLayer != nil {
            if let hit = choiceCards.first(where: { $0.0.calculateAccumulatedFrame().contains(p) }) { keepArcana(hit.1) }
            return
        }
        if let skip, skip.contains(p) { skip.press(); skip.action?(); return }
        if let hit = arcanaNodes.first(where: { $0.0.calculateAccumulatedFrame().insetBy(dx: -8 * u, dy: -8 * u).contains(p) }) {
            pickArcana(hit.1); return
        }
        if childNode(withName: "symbolInfo") != nil { return }
        for (c, id) in cards {
            guard let q = c.childNode(withName: "info") as? SKSpriteNode else { continue }
            let qp = convert(q.position, from: c)
            let r = max(22 * u, q.size.width * 0.75)
            if hypot(p.x - qp.x, p.y - qp.y) <= r {
                SymbolInfoCard.show(id, in: self, u: u)
                return
            }
        }
        if let id = cards.first(where: { $0.0.contains(p) })?.1 { choose(id) }
    }
}
