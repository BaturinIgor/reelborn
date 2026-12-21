import SpriteKit
import ReelbornCore

/// Three option cards laid out across the middle of the screen.
private func cardFrames(_ n: Int, in area: CGRect, u: CGFloat) -> [CGRect] {
    let top = area.maxY - 50 * u, bottom = area.minY + 52 * u
    let h = top - bottom
    let w = min(h * 0.78, (area.width - CGFloat(n - 1) * 16 * u) / CGFloat(n))
    let total = CGFloat(n) * w + CGFloat(n - 1) * 18 * u
    return (0..<n).map { CGRect(x: area.midX - total / 2 + CGFloat($0) * (w + 18 * u), y: bottom, width: w, height: h) }
}

final class RestScene: MenuScene {
    override var backgroundArt: [String] { ["bg_rest", "bg_act\(run.act)_battle"] }
    override var titleKey: String { "rest.title" }

    override func build() {
        let ally = run.allies.firstIndex { $0.level < 3 }
        let n = ally == nil ? 2 : 3
        let f = cardFrames(n, in: area, u: u)
        let heal = run.restHealAmount
        optionCard(icon: "icon_heal", title: Loc.t("rest.heal"), detail: Loc.t("rest.heal.d", heal), frame: f[0],
                   enabled: run.hp < run.maxHP) { [weak self] in
            guard let self else { return }
            Director.shared.run.rest(heal: true)
            self.finish(at: CGPoint(x: f[0].midX, y: f[0].midY), text: "+\(heal)", color: Theme.heal)
        }
        let canUp = run.bag.contains { $0.level < 2 && !$0.temporary && !Catalog.symbol($0.defID).isCurse }
        optionCard(icon: "icon_upgrade", title: Loc.t("rest.upgrade"), detail: Loc.t("rest.upgrade.d"), frame: f[1], enabled: canUp) { [weak self] in
            self?.pickSymbol(prompt: Loc.t("pick.upgrade"), filter: { $0.level < 2 && !Catalog.symbol($0.defID).isCurse }) { id in
                guard let self, let id else { return }
                Director.shared.run.rest(heal: false, upgrade: id)
                self.finish(at: CGPoint(x: f[1].midX, y: f[1].midY), text: Loc.t("lvl2"))
            }
        }
        if let a = ally {
            let al = run.allies[a]
            optionCard(icon: al.id.art, title: Loc.t("rest.train"), detail: Loc.t("rest.train.d", Loc.t("ally.\(al.id.rawValue)")), frame: f[2]) { [weak self] in
                Director.shared.run.rest(heal: false, trainAlly: a)
                self?.finish(at: CGPoint(x: f[2].midX, y: f[2].midY), text: "LV \(min(3, al.level + 1))")
            }
        }
        leaveButton { Director.shared.run.leaveNode(); Director.shared.route() }
        if Director.shared.shot != nil { run(.wait(forDuration: 1.8)) { [weak self] in self?.buttons.first(where: { $0.isEnabled })?.action?() } }
    }
}

final class ForgeScene: MenuScene {
    override var backgroundArt: [String] { ["bg_forge", "bg_act\(run.act)_battle"] }
    override var titleKey: String { "forge.title" }

    override func build() {
        let f = cardFrames(4, in: area, u: u)
        let canUp = run.bag.contains { $0.level < 2 && !$0.temporary && !Catalog.symbol($0.defID).isCurse }
        optionCard(icon: "icon_upgrade", title: Loc.t("forge.upgrade"), detail: Loc.t("rest.upgrade.d"), frame: f[0], enabled: canUp) { [weak self] in
            self?.pickSymbol(prompt: Loc.t("pick.upgrade"), filter: { $0.level < 2 && !Catalog.symbol($0.defID).isCurse }) { id in
                guard let self, let id else { return }
                Director.shared.run.forge(upgrade: id)
                self.finish(at: CGPoint(x: f[0].midX, y: f[0].midY), text: Loc.t("lvl2"))
            }
        }
        let c = run.cols, r = run.rows
        optionCard(icon: "icon_add_column", title: Loc.t("forge.column"),
                   detail: run.canExpandColumns ? Loc.t("forge.column.d", c, c + 1) + " " + Loc.t("forge.cost", RunState.growCost) : Loc.t("forge.max"),
                   frame: f[1], enabled: run.canExpandColumns) { [weak self] in
            Director.shared.run.forge(addColumn: true)
            self?.finish(at: CGPoint(x: f[1].midX, y: f[1].midY), text: "\(c + 1) × \(r)")
        }
        optionCard(icon: "icon_add_row", title: Loc.t("forge.row"),
                   detail: run.canExpandRows ? Loc.t("forge.row.d", r, r + 1) + " " + Loc.t("forge.cost", RunState.growCost) : Loc.t("forge.max"),
                   frame: f[2], enabled: run.canExpandRows) { [weak self] in
            Director.shared.run.forge(addRow: true)
            self?.finish(at: CGPoint(x: f[2].midX, y: f[2].midY), text: "\(c) × \(r + 1)")
        }
        optionCard(icon: Art.has("icon_reforge") ? "icon_reforge" : "icon_upgrade", title: Loc.t("forge.reforge"), detail: Loc.t("forge.reforge.d"),
                   frame: f[3], enabled: run.canReforgeAny) { [weak self] in
            self?.pickSymbol(prompt: Loc.t("pick.reforge"), filter: { [run = Director.shared.run] s in run.canReforge(s.id) }) { id in
                guard let self, let id else { return }
                Director.shared.run.forge(reforge: id)
                Sound.shared.play(.evolve)
                self.finish(at: CGPoint(x: f[3].midX, y: f[3].midY), text: Loc.t("forge.reforged"))
            }
        }
        leaveButton { Director.shared.run.leaveNode(); Director.shared.route() }
        if Director.shared.shot != nil { run(.wait(forDuration: 1.8)) { [weak self] in self?.buttons[1].action?() } }
    }
}

final class ShopScene: MenuScene {
    override var backgroundArt: [String] { ["bg_shop"] }
    override var titleKey: String { "shop.title" }
    private var itemNodes: [ButtonNode] = []

    override func build() {
        itemNodes = []
        let items = run.shop
        let n = max(1, items.count)
        let cols = min(n, n > 5 ? (n + 1) / 2 : n)
        let rows = Int(ceil(Double(n) / Double(cols)))
        // Room above each row for the price tag, which sits on the card's top edge (never over the title).
        let tagH = 26 * u
        let top = area.maxY - 44 * u - tagH / 2, bottom = area.minY + 50 * u
        let gap = 10 * u + tagH / 2
        let h = (top - bottom - CGFloat(rows - 1) * gap) / CGFloat(rows)
        // The panel art is landscape: cards may be wider than tall, which gives the text more room.
        let w = min(h * 1.25, (area.width - CGFloat(cols - 1) * 10 * u) / CGFloat(cols))
        let colGap = 10 * u
        let rowW = CGFloat(cols) * w + CGFloat(cols - 1) * colGap
        for (i, it) in items.enumerated() {
            // A shorter row (arcana, allies, services) spreads its cards over the full row width,
            // so their longer rules get wider cards and always fit.
            let row = i / cols, inRow = min(cols, n - row * cols)
            let rw = inRow < cols ? (rowW - CGFloat(inRow - 1) * colGap) / CGFloat(inRow) : w
            let fr = CGRect(x: area.midX - rowW / 2 + CGFloat(i - row * cols) * (rw + colGap),
                            y: top - CGFloat(row + 1) * h - CGFloat(row) * gap, width: rw, height: h)
            let (icon, title, detail) = describe(it.kind)
            let b = optionCard(icon: icon, title: title, detail: detail, frame: fr,
                               enabled: !it.sold && run.gold >= it.price && (it.kind != .remove || run.canRemoveSymbol)) { [weak self] in self?.buy(i) }
            // Price tag: the gold plaque (its own coin on the left) straddling the top edge.
            let tag = SKNode(); tag.zPosition = 3
            let price = Theme.label(it.sold ? Loc.t("shop.sold") : "\(it.price)", size: 15 * u,
                                    color: run.gold >= it.price || it.sold ? Theme.gold : Theme.damage, stroke: 3)
            price.verticalAlignmentMode = .center
            if Art.has("plaque_gold") {
                let plaque = Art.sprite("plaque_gold", height: tagH)
                tag.addChild(plaque)
                price.position = CGPoint(x: plaque.size.width * 0.1, y: 0)
                Theme.fit(price, width: plaque.size.width * 0.6)
            } else {
                let coin = Art.sprite("vfx_coin", side: 18 * u); coin.position = CGPoint(x: -14 * u, y: 0)
                tag.addChild(coin)
                price.horizontalAlignmentMode = .left; price.position = CGPoint(x: -3 * u, y: 0)
                if it.sold { coin.isHidden = true; price.horizontalAlignmentMode = .center; price.position = .zero }
            }
            tag.addChild(price)
            tag.position = CGPoint(x: 0, y: fr.height / 2)
            b.addChild(tag)
            itemNodes.append(b)
        }
        leaveButton { Director.shared.run.leaveNode(); Director.shared.route() }
        if Director.shared.shot != nil {
            run(.wait(forDuration: 2.0)) { [weak self] in
                guard let self else { return }
                if let k = self.run.shop.firstIndex(where: { !$0.sold && $0.price <= self.run.gold }) { self.buy(k) }
                self.run(.wait(forDuration: 1.5)) { Director.shared.run.leaveNode(); Director.shared.route() }
            }
        }
    }

    private func describe(_ k: ShopKind) -> (String, String, String) {
        switch k {
        case .symbol(let id):
            let d = Catalog.symbol(id)
            // R11: every rule, not only the first (the Anvil read as "1 block"); the card drops whole rules from the
            // end only when even its smallest icon leaves no room.
            return (d.art, Describe.name(id), Describe.lines(d).joined(separator: ". "))
        case .arcana(let a): return (a.art, Loc.t("arc.\(a.rawValue)"), Loc.t("arcd.\(a.rawValue)"))
        case .ally(let a): return (a.art, Loc.t("ally.\(a.rawValue)"), Loc.t("ally.desc", Loc.t("tag.\(a.comboTag.rawValue)")))
        case .heal(let h): return ("icon_heal", Loc.t("shop.heal"), Loc.t("shop.heal.d", h))
        case .remove: return ("icon_hex", Loc.t("shop.remove"), Loc.t("shop.remove.d"))
        }
    }

    private func buy(_ i: Int) {
        let item = run.shop[i]
        let at = itemNodes[safe: i]?.position ?? CGPoint(x: size.width / 2, y: size.height / 2)
        if case .remove = item.kind {
            pickSymbol(prompt: Loc.t("pick.remove"), filter: { [run] s in run.canRemove(s.id) }) { [weak self] id in
                guard let self, let id else { return }
                if Director.shared.run.buy(i, removing: id) { self.bought(at: at) }
            }
            return
        }
        if Director.shared.run.buy(i) { bought(at: at) }
    }

    private func bought(at p: CGPoint) {
        Haptics.hit(0.5); Sound.shared.play(.coins)
        FX.coins(in: stage, from: CGPoint(x: area.maxX - 60 * u, y: area.maxY - 22 * u), to: p, count: 6, side: 18 * u, land: {})
        FX.burst(in: stage, at: p, count: 12, radius: 70 * u, size: 20 * u, z: 41)
        run(.wait(forDuration: 0.5)) { [weak self] in self?.layout() }
    }
}

/// Treasure: a closed chest; tap it, it bursts open and the arcana card and gold fly out.
final class TreasureScene: MenuScene {
    let arcana: ArcanaID?
    let gold: Int
    private var opened = false
    private var chest: SKSpriteNode?

    init(arcana: ArcanaID?, gold: Int) { self.arcana = arcana; self.gold = gold; super.init(size: .zero) }
    required init?(coder: NSCoder) { fatalError() }

    override var backgroundArt: [String] { ["bg_act\(run.act)_battle"] }
    override var titleKey: String { "treasure.title" }

    override func build() {
        let side = min(area.height * 0.55, 240 * u)
        let c = Art.sprite(opened ? "chest_open" : "chest_closed", side: side)
        c.position = CGPoint(x: area.midX - 110 * u, y: area.midY - 10 * u)
        c.zPosition = 5
        stage.addChild(c)
        chest = c
        if !opened {
            c.run(.repeatForever(.sequence([.rotate(toAngle: 0.04, duration: 0.12), .rotate(toAngle: -0.04, duration: 0.12),
                                            .rotate(toAngle: 0, duration: 0.1), .wait(forDuration: 1.0)])))
            let tip = Theme.label(Loc.t("treasure.tap"), size: 15 * u, font: Theme.title, color: Theme.cream, stroke: 3)
            tip.position = CGPoint(x: area.midX, y: area.minY + 22 * u)
            tip.name = "tip"
            stage.addChild(tip)
            let b = ButtonNode(art: "btn_disabled", size: CGSize(width: side, height: side))
            b.alpha = 0.001
            b.position = c.position
            b.action = { [weak self] in self?.open() }
            stage.addChild(b)
            buttons.append(b)
            if Director.shared.shot != nil { run(.wait(forDuration: 1.2)) { [weak self] in self?.open() } }
        }
    }

    private func open() {
        guard !opened, let c = chest else { return }
        opened = true
        locked = true
        buttons.forEach { $0.removeFromParent() }; buttons = []
        stage.childNode(withName: "tip")?.removeFromParent()
        c.removeAllActions(); c.zRotation = 0
        c.texture = Art.tex("chest_open")
        Haptics.hit(1); Sound.shared.play(.open); Sound.shared.play(.coinRain); Sound.shared.play(.crit, volume: 0.6)
        FX.shake(stage, strength: 6 * u, duration: 0.3)
        FX.bloom("vfx_rays", in: stage, at: c.position, side: c.size.width * 2.4, z: 4, duration: 1.6, spin: 1.0, peak: 0.9)
        FX.burst(in: stage, at: c.position, count: 30, radius: 200 * u, size: 26 * u, z: 30)
        let goldText = Theme.label(Loc.t("reward.gold", gold), size: 24 * u, color: Theme.gold)
        goldText.position = CGPoint(x: c.position.x, y: c.position.y + c.size.height * 0.1)
        goldText.zPosition = 40; goldText.setScale(0.2)
        stage.addChild(goldText)
        goldText.run(.group([.scale(to: 1, duration: 0.3), .moveBy(x: arcana == nil ? 0 : -150 * u, y: 70 * u, duration: 0.4)]))
        if let a = arcana {
            let card = Art.arcanaCard(a, height: c.size.height * 0.95)
            card.position = c.position; card.zPosition = 35; card.setScale(0.1)
            stage.addChild(card)
            card.run(.group([.scale(to: 1, duration: 0.45), .moveBy(x: 150 * u, y: 20 * u, duration: 0.45)]))
            let name = Theme.label(Loc.t("arc.\(a.rawValue)"), size: 18 * u, font: Theme.title, color: Theme.fate)
            name.position = CGPoint(x: c.position.x + 150 * u + card.size.width * 0.5 + 100 * u, y: c.position.y + 40 * u)
            name.zPosition = 41; name.alpha = 0
            stage.addChild(name)
            name.run(.sequence([.wait(forDuration: 0.4), .fadeIn(withDuration: 0.2)]))
            let d = Theme.paragraph(Loc.t("arcd.\(a.rawValue)"), size: 13 * u, width: 170 * u, maxLines: 3)
            d.position = CGPoint(x: name.position.x, y: name.position.y - 24 * u)
            d.zPosition = 41; d.alpha = 0
            stage.addChild(d)
            d.run(.sequence([.wait(forDuration: 0.5), .fadeIn(withDuration: 0.2)]))
        }
        refreshTop()
        run(.wait(forDuration: Director.shared.shot != nil ? 1.6 : 0.9)) { [weak self] in
            guard let self else { return }
            self.locked = false
            let b = ButtonNode(art: "btn_secondary", size: CGSize(width: 150 * self.u, height: 40 * self.u))
            Theme.set(b.caption, Loc.t("btn.continue"), size: 16 * self.u, font: Theme.title)
            b.caption.verticalAlignmentMode = .center
            b.position = CGPoint(x: self.area.midX, y: self.area.minY + 22 * self.u)
            b.zPosition = 50
            b.action = { [weak self] in
                guard let self, !self.locked else { return }
                self.locked = true
                Director.shared.run.leaveNode(); Director.shared.route()
            }
            self.stage.addChild(b)
            self.buttons = [b]
            if Director.shared.shot != nil { b.action?() }
        }
    }
}

/// A squad fighter reached ★★★: pick one of its two classes (shown before the reward or map).
final class PromotionScene: MenuScene {
    override var backgroundArt: [String] { ["bg_act\(run.act)_battle"] }

    override func build() {
        guard let k = run.promotion, run.allies.indices.contains(k) else {
            // Never present a scene from inside build(): route on the next run-loop turn.
            Director.shared.run.promotion = nil
            DispatchQueue.main.async { Director.shared.route() }
            return
        }
        let al = run.allies[k]
        let name = Loc.t("ally.\(al.id.rawValue)")
        let title = Theme.label(Loc.t("promo.title", name), size: 24 * u, font: Theme.title, color: Theme.gold, stroke: 3)
        title.position = CGPoint(x: area.midX, y: area.maxY - 26 * u)
        title.zPosition = 10
        stage.addChild(title)
        let pair = [al.id.classes.0, al.id.classes.1]
        let f = cardFrames(2, in: area.insetBy(dx: 0, dy: 20 * u).offsetBy(dx: 0, dy: -18 * u), u: u)
        for (i, c) in pair.enumerated() {
            optionCard(icon: c.art, title: Loc.t("cls.\(c.rawValue)"), detail: Loc.t("cls.\(c.rawValue).d"), frame: f[i]) { [weak self] in
                guard let self else { return }
                Director.shared.run.promote(i)
                Sound.shared.play(.fanfare, volume: 0.8)
                FX.rune(in: self.stage, at: CGPoint(x: f[i].midX, y: f[i].midY), side: f[i].height * 0.8, z: 39)
                self.finish(at: CGPoint(x: f[i].midX, y: f[i].midY), text: Loc.t("cls.\(c.rawValue)"))
            }
        }
        Sound.shared.play(.sparkle)
        if Director.shared.shot != nil { run(.wait(forDuration: 1.8)) { [weak self] in self?.buttons.first?.action?() } }
    }
}
