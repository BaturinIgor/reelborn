import SpriteKit
import ReelbornCore

/// The act map: 13 floors left to right, up to 4 lanes. Dotted paths join nodes;
/// the nodes you can enter next pulse, the star marks where you stand.
final class MapScene: SKScene {
    var safe = UIEdgeInsets.zero
    private let stage = SKNode()
    private var nodeSprites: [Int: SKSpriteNode] = [:]
    /// Node whose tooltip is open; a second tap on an open, reachable node goes there.
    private var selected: Int?
    private weak var tooltip: SKNode?
    private var u: CGFloat = 1
    private var busy = false
    private var pauseButton: ButtonNode?
    private var pauseMenu: PauseMenu?
    private var bagButton: ButtonNode?
    private var bagView: BagPicker?
    private var area = CGRect.zero

    private var run: RunState { Director.shared.run }

    override func didMove(to view: SKView) {
        backgroundColor = Theme.ink
        if stage.parent == nil { addChild(stage) }
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) { if stage.parent != nil { layout() } }

    static func art(_ k: NodeKind) -> String {
        switch k {
        case .shop: return "icon_shop"
        case .treasure: return Art.has("node_chest") ? "node_chest" : "node_treasure_gold"
        default: return k.art
        }
    }

    func layout() {
        guard size.width > 10 else { return }
        stage.removeAllChildren(); nodeSprites = [:]; selected = nil
        pauseMenu?.removeFromParent(); pauseMenu = nil
        let l = max(safe.left, 12), r = max(safe.right, 12)
        area = CGRect(x: l, y: max(safe.bottom, 8), width: size.width - l - r,
                          height: size.height - max(safe.bottom, 8) - max(safe.top, 8))
        u = min(area.height / 390, area.width / 760)

        let bg = SKSpriteNode(texture: Art.first(["bg_map", "bg_menu"]))
        if let t = bg.texture {
            let k = max(size.width / t.size().width, size.height / t.size().height)
            bg.size = CGSize(width: t.size().width * k, height: t.size().height * k)
        }
        bg.position = CGPoint(x: size.width / 2, y: size.height / 2)
        bg.zPosition = -100
        stage.addChild(bg)
        let shade = SKSpriteNode(color: UIColor(white: 0, alpha: 0.28), size: size)
        shade.position = bg.position; shade.zPosition = -99
        stage.addChild(shade)

        // Top bar: act title centre, HP left, gold right.
        let topH = 40 * u
        let title = Theme.label(String(format: Loc.t("act"), run.act), size: 24 * u, font: Theme.title, color: Theme.gold)
        title.position = CGPoint(x: area.midX, y: area.maxY - topH / 2)
        title.verticalAlignmentMode = .center
        stage.addChild(title)
        let heart = Art.sprite(Art.has("icon_heart") ? "icon_heart" : "icon_heal", side: 26 * u)
        heart.position = CGPoint(x: area.minX + 16 * u, y: title.position.y)
        stage.addChild(heart)
        let hp = Theme.label("\(run.hp)/\(run.maxHP)", size: 17 * u)
        hp.horizontalAlignmentMode = .left; hp.verticalAlignmentMode = .center
        hp.position = CGPoint(x: heart.position.x + 18 * u, y: title.position.y)
        stage.addChild(hp)
        // Pause (same button as in battle): Resume, Settings, Abandon run.
        let ps = 34 * u
        let pb = ButtonNode.pause(side: ps, u: u)
        pb.position = CGPoint(x: hp.position.x + max(hp.frame.width, 60 * u) + 14 * u + ps / 2, y: title.position.y)
        pb.zPosition = 20
        pb.action = { [weak self] in self?.openPause() }
        stage.addChild(pb)
        pauseButton = pb
        // Your bag and arcana, any time between fights.
        let bb = ButtonNode(art: Art.has("btn_round") ? "btn_round" : "btn_secondary", size: CGSize(width: ps, height: ps))
        let bi = Art.sprite("icon_codex", side: ps * 0.6); bi.zPosition = 1; bb.addChild(bi)
        bb.position = CGPoint(x: pb.position.x + ps + 8 * u, y: pb.position.y)
        bb.zPosition = 20
        bb.action = { [weak self] in self?.openBag() }
        stage.addChild(bb)
        bagButton = bb
        let gold = Theme.label("\(run.gold)", size: 17 * u, color: Theme.gold)
        gold.horizontalAlignmentMode = .right; gold.verticalAlignmentMode = .center
        gold.position = CGPoint(x: area.maxX - 4 * u, y: title.position.y)
        stage.addChild(gold)
        let coin = Art.sprite("vfx_coin", side: 24 * u)
        coin.position = CGPoint(x: gold.position.x - gold.frame.width - 16 * u, y: title.position.y)
        stage.addChild(coin)

        // Map grid.
        let box = CGRect(x: area.minX + 20 * u, y: area.minY + 14 * u, width: area.width - 40 * u, height: area.height - topH - 24 * u)
        // One extra column for the boss so it never sits on top of the last campfire.
        let floors = CGFloat(ActMap.floors + 1), lanes = CGFloat(ActMap.width)
        func pos(_ n: MapNode) -> CGPoint {
            if n.kind == .boss { return CGPoint(x: box.maxX - box.width / floors / 2, y: box.midY) }
            var g = SeededRNG(seed: UInt64(n.id * 7919 + run.act * 104729))
            let jx = (CGFloat(g.next() % 100) / 100 - 0.5) * box.width / floors * 0.35
            let jy = (CGFloat(g.next() % 100) / 100 - 0.5) * box.height / lanes * 0.35
            return CGPoint(x: box.minX + (CGFloat(n.floor) + 0.5) * box.width / floors + jx,
                           y: box.minY + (CGFloat(n.col) + 0.5) * box.height / lanes + jy)
        }
        let here = run.position
        let avail = Set(run.availableNodes.map(\.id))
        let cur = run.currentFloor

        // Paths as rows of dots.
        let dot = Art.tex("map_dot_small")
        for n in run.map.nodes {
            let a = pos(n)
            for id in n.next {
                let m = run.map.node(id), b = pos(m)
                let live = n.id == here
                let past = n.floor < cur && m.floor <= cur
                let len = hypot(b.x - a.x, b.y - a.y)
                let gap = 9 * u, steps = max(1, Int(len / gap))
                for i in 1..<steps {
                    let t = CGFloat(i) / CGFloat(steps)
                    let d = SKSpriteNode(texture: dot, size: CGSize(width: 5 * u, height: 5 * u))
                    d.position = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                    d.alpha = live ? 1 : (past ? 0.25 : 0.5)
                    if live { d.setScale(1.3) }
                    d.zPosition = 1
                    stage.addChild(d)
                }
            }
        }

        // Nodes.
        for n in run.map.nodes {
            let side = (n.kind == .boss ? 80 : 48) * u
            let s = Art.sprite(Self.art(n.kind), side: side)
            s.position = pos(n)
            s.zPosition = 5
            s.name = "node"
            s.userData = ["id": n.id]
            if n.floor < cur || (n.floor == cur && n.id != here) { s.alpha = 0.4 }
            if avail.contains(n.id) {
                let glow = Art.sprite("vfx_spark", side: side * 1.9)
                glow.blendMode = .add; glow.alpha = 0.55; glow.zPosition = -1
                s.addChild(glow)
                glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.85, duration: 0.6), .fadeAlpha(to: 0.4, duration: 0.6)])))
                s.run(.repeatForever(.sequence([.scale(to: 1.12, duration: 0.6), .scale(to: 1.0, duration: 0.6)])))
            }
            stage.addChild(s)
            nodeSprites[n.id] = s
        }
        if let h = here, let s = nodeSprites[h] {
            let star = Art.sprite("map_star", side: 30 * u)
            star.position = CGPoint(x: s.position.x, y: s.position.y + 30 * u)
            star.zPosition = 8
            star.run(.repeatForever(.sequence([.moveBy(x: 0, y: 4 * u, duration: 0.7), .moveBy(x: 0, y: -4 * u, duration: 0.7)])))
            stage.addChild(star)
        }
        if here == nil {
            let tip = Theme.label(Loc.t("map_tip"), size: 14 * u, font: Theme.title, color: Theme.cream, stroke: 3)
            tip.position = CGPoint(x: box.minX + box.width / floors * 1.4, y: area.minY + 14 * u)
            tip.horizontalAlignmentMode = .left
            stage.addChild(tip)
        }
    }

    private func openBag() {
        guard bagView == nil, pauseMenu == nil, !busy else { return }
        let n = run.bag.filter { !$0.temporary }.count
        let v = BagPicker(bag: run.bag, filter: { _ in false }, prompt: Loc.t("map.bag", n), size: size, area: area, u: u,
                          viewOnly: true, arcana: run.arcana) { [weak self] _ in
            self?.bagView?.removeFromParent(); self?.bagView = nil
        }
        v.zPosition = 300
        addChild(v)
        bagView = v
    }

    private func openPause() {
        guard pauseMenu == nil, !busy else { return }
        let m = PauseMenu(size: size, area: area, u: u, resume: { [weak self] in
            self?.pauseMenu?.removeFromParent(); self?.pauseMenu = nil
        }, settings: { [weak self] in
            self?.busy = true
            let s = SettingsScene(); s.back = { Director.shared.route() }
            Director.shared.present(s)
        }, abandon: { [weak self] in
            self?.busy = true
            Director.shared.abandonRun()
        })
        m.zPosition = 300
        addChild(m)
        pauseMenu = m
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self) else { return }
        if let m = pauseMenu { m.tap(p); return }
        if let v = bagView { v.tap(v.convert(p, from: self)); return }
        guard !busy else { return }
        if let bb = bagButton, bb.contains(p) {
            bb.press(); Haptics.tap(); Sound.shared.play(.page); bb.action?(); return
        }
        if let pb = pauseButton, pb.contains(p) {
            pb.press(); Haptics.tap(); Sound.shared.play(.click); pb.action?(); return
        }
        if let tip = tooltip, let goBtn = tip.childNode(withName: "go") as? ButtonNode,
           goBtn.contains(convert(p, to: tip)), let id = selected, let s = nodeSprites[id] {
            goBtn.press(); go(to: id, s); return
        }
        let hit = nodeSprites.filter { hypot($0.value.position.x - p.x, $0.value.position.y - p.y) < 30 * u }
            .min { hypot($0.value.position.x - p.x, $0.value.position.y - p.y) < hypot($1.value.position.x - p.x, $1.value.position.y - p.y) }
        guard let id = hit?.key, let s = hit?.value else { closeTooltip(); return }
        if selected == id && avail(id) { go(to: id, s); return }
        showTooltip(id, s)
    }

    private func closeTooltip() {
        tooltip?.run(.sequence([.fadeOut(withDuration: 0.12), .removeFromParent()]))
        tooltip = nil; selected = nil
    }

    /// What a place on the map gives, on a scroll next to it; a reachable one gets a «Go» button.
    private func showTooltip(_ id: Int, _ s: SKSpriteNode) {
        tooltip?.removeFromParent()
        selected = id
        Haptics.tap(); Sound.shared.play(.page, volume: 0.5)
        let kind = run.map.node(id).kind
        let canGo = avail(id)
        let w = 250 * u
        let ts = max(Theme.minText, 13 * u)
        let lines = Theme.wrap(Loc.t("node.\(kind.rawValue).d"), font: Theme.number, size: ts, width: w * 0.8)
        let h = 46 * u + CGFloat(lines.count) * ts * 1.25 + (canGo ? 44 * u : 8 * u)
        let tip = SKNode()
        tip.zPosition = 60
        let bg = Art.has("tooltip_scroll") ? Art.sprite("tooltip_scroll", width: w) : SKSpriteNode(color: UIColor(white: 0, alpha: 0.75), size: .zero)
        bg.size = CGSize(width: w, height: h)
        tip.addChild(bg)
        let title = Theme.label(Loc.t("node.\(kind.rawValue)"), size: 17 * u, font: Theme.title, color: Theme.ink, stroke: 0)
        title.verticalAlignmentMode = .center
        title.position = CGPoint(x: 0, y: h / 2 - 22 * u)
        Theme.fit(title, width: w * 0.8)
        tip.addChild(title)
        let body = Theme.block(lines, size: ts, color: Theme.ink, stroke: 0, width: w * 0.8)
        body.position = CGPoint(x: 0, y: h / 2 - 40 * u - ts * 0.5)
        tip.addChild(body)
        if canGo {
            let goBtn = ButtonNode(art: "btn_primary", size: CGSize(width: 120 * u, height: 36 * u))
            goBtn.setCaption(Loc.t("map.go"), size: 15 * u)
            goBtn.name = "go"
            goBtn.position = CGPoint(x: 0, y: -h / 2 + 24 * u)
            tip.addChild(goBtn)
        }
        // Beside the node, kept on screen.
        var x = s.position.x + (s.position.x > area.midX ? -1 : 1) * (w / 2 + s.size.width * 0.6)
        x = min(max(x, area.minX + w / 2), area.maxX - w / 2)
        var y = s.position.y
        y = min(max(y, area.minY + h / 2 + 4 * u), area.maxY - h / 2 - 50 * u)
        tip.position = CGPoint(x: x, y: y)
        tip.alpha = 0; tip.setScale(0.9)
        stage.addChild(tip)
        tip.run(.group([.fadeIn(withDuration: 0.12), .scale(to: 1, duration: 0.12)]))
        tooltip = tip
    }

    private func go(to id: Int, _ s: SKSpriteNode) {
        tooltip?.removeFromParent(); tooltip = nil
        busy = true
        Haptics.tap(); Sound.shared.play(.click)
        s.removeAllActions()
        s.run(.sequence([.scale(to: 1.35, duration: 0.12), .scale(to: 1.0, duration: 0.1), .wait(forDuration: 0.15)])) {
            Director.shared.enter(id)
        }
    }

    private func avail(_ id: Int) -> Bool { run.availableNodes.contains { $0.id == id } }

    /// CI: pick the first fight automatically after a beat.
    func autoPick() {
        run(.wait(forDuration: 1.5)) { [weak self] in
            guard let self, let n = self.run.availableNodes.first(where: { $0.kind == .fight }) ?? self.run.availableNodes.first else { return }
            Director.shared.enter(n.id)
        }
    }
}
