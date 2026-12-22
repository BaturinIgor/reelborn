import SpriteKit
import ReelbornCore

/// The act map: 13 floors left to right on the act's wide painted map, swiped sideways. Paths never cross;
/// the walked path glows, the next steps pulse, the star marks where you stand.
final class MapScene: SKScene {
    var safe = UIEdgeInsets.zero
    private let stage = SKNode()
    /// Scrolls left and right under the fixed top bar.
    private let world = SKNode()
    private var worldW: CGFloat = 0
    private var maxScroll: CGFloat = 0
    /// Acts whose «boss first, then back to the start» fly-over already played.
    private static var introShownStore = Set<Int>()
    private var introShown: Set<Int> { get { Self.introShownStore } set { Self.introShownStore = newValue } }
    private var dragStartX: CGFloat = 0, worldX0: CGFloat = 0, dragged = false, lastX: CGFloat = 0, velocity: CGFloat = 0, lastT: TimeInterval = 0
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

        // The act's own wide map scrolls under a fixed top bar; the old full-screen map stays as a backdrop.
        let back = SKSpriteNode(texture: Art.first(["bg_map", "bg_menu"]))
        if let t = back.texture {
            let k = max(size.width / t.size().width, size.height / t.size().height)
            back.size = CGSize(width: t.size().width * k, height: t.size().height * k)
        }
        back.position = CGPoint(x: size.width / 2, y: size.height / 2)
        back.zPosition = -300
        stage.addChild(back)
        world.removeAllChildren(); world.removeAllActions()
        if world.parent == nil { stage.addChild(world) }
        world.zPosition = -60
        // A dark band keeps the top bar readable over the scrolling map.
        let band = SKSpriteNode(color: UIColor(white: 0, alpha: 0.42), size: CGSize(width: size.width, height: size.height - area.maxY + 52 * min(area.height / 390, area.width / 760)))
        band.anchorPoint = CGPoint(x: 0.5, y: 1)
        band.position = CGPoint(x: size.width / 2, y: size.height); band.zPosition = -1
        stage.addChild(band)

        // Top bar: act title centre, HP left, gold right.
        let topH = 40 * u
        let title = Theme.label(String(format: Loc.t("act"), run.act), size: 24 * u, font: Theme.title, color: Theme.gold)
        title.position = CGPoint(x: area.midX, y: area.maxY - topH / 2)
        title.verticalAlignmentMode = .center
        stage.addChild(title)
        // R11: HP reads the same everywhere: the battle's heart plaque (it was a green gem here and a heart in battle).
        let hpW = 150 * u
        let hp = BarNode(width: hpW, tint: nil, style: .hero)
        hp.set(run.hp, max: run.maxHP, animated: false)
        hp.position = CGPoint(x: area.minX + 2 * u + hpW / 2, y: title.position.y)
        hp.zPosition = 1
        stage.addChild(hp)
        // Pause (same button as in battle): Resume, Settings, Abandon run.
        let ps = 34 * u
        let pb = ButtonNode.pause(side: ps, u: u)
        pb.position = CGPoint(x: hp.position.x + hpW / 2 + 12 * u + ps / 2, y: title.position.y)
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

        // Map: floors at an even step left to right, lanes evenly spaced, no jitter. Wider than the screen: swipe.
        let top = area.maxY - topH - 6 * u, bottom = area.minY + 26 * u
        // The first column stays clear of the notch side; before the first step the hero stands at the gate left of it.
        let atStart = run.position == nil
        let step = 112 * u, margin = max(70 * u, l + 40 * u) + (atStart ? 60 * u : 0)
        let floors = ActMap.floors
        worldW = margin * 2 + step * CGFloat(floors) + 40 * u
        let laneH = (top - bottom) / CGFloat(ActMap.width)
        func pos(_ n: MapNode) -> CGPoint {
            if n.kind == .boss { return CGPoint(x: margin + step * CGFloat(floors) + 30 * u, y: (top + bottom) / 2) }
            return CGPoint(x: margin + step * CGFloat(n.floor), y: bottom + (CGFloat(n.col) + 0.5) * laneH)
        }
        // The act's painted map fills the whole scroll width.
        let wide = SKSpriteNode(texture: Art.first(["map_act\(run.act)_wide", "map_act1_wide", "bg_map"]))
        if let t = wide.texture {
            let k = max(worldW / t.size().width, size.height / t.size().height)
            wide.size = CGSize(width: t.size().width * k, height: t.size().height * k)
        }
        wide.position = CGPoint(x: worldW / 2, y: size.height / 2)
        wide.zPosition = -100
        world.addChild(wide)
        let shade = SKSpriteNode(color: UIColor(white: 0, alpha: 0.32), size: CGSize(width: worldW + 4, height: size.height))
        shade.position = wide.position; shade.zPosition = -99
        world.addChild(shade)

        let here = run.position
        let avail = Set(run.availableNodes.map(\.id))
        let cur = run.currentFloor
        let trail = run.trail
        // Everything still reachable from where you stand: shown bright; dead branches fade.
        var reach = Set<Int>(avail)
        var frontier = Array(avail)
        while let id = frontier.popLast() {
            for n in run.map.node(id).next where !reach.contains(n) { reach.insert(n); frontier.append(n) }
        }
        var walked = Set<String>()
        for (a, b) in zip(trail, trail.dropFirst()) { walked.insert("\(a)-\(b)") }

        // Paths: soft S-curves, one shape per look (three draw calls in all).
        // R11 declutter: only the step you can take now is a bright gold road; everything further ahead is a thin quiet line.
        let dim = CGMutablePath(), open = CGMutablePath(), lit = CGMutablePath(), far = CGMutablePath()
        for n in run.map.nodes {
            let a = pos(n)
            for id in n.next {
                let b = pos(run.map.node(id))
                let path: CGMutablePath
                if walked.contains("\(n.id)-\(id)") { path = lit }
                else if n.id == here && avail.contains(id) { path = open }
                else if (n.id == here || (here == nil && n.floor == 0) || reach.contains(n.id)) && reach.contains(id) { path = far }
                else if here == nil { path = dim }
                else { continue }   // a branch you can no longer take is not drawn at all (Igor: «без херни»)
                let mx = (a.x + b.x) / 2
                path.move(to: a)
                path.addCurve(to: b, control1: CGPoint(x: mx, y: a.y), control2: CGPoint(x: mx, y: b.y))
            }
        }
        func stroke(_ p: CGPath, _ c: UIColor, _ w: CGFloat, _ z: CGFloat) {
            let sh = SKShapeNode(path: p)
            sh.strokeColor = c; sh.lineWidth = w; sh.lineCap = .round
            sh.isAntialiased = true; sh.zPosition = z
            world.addChild(sh)
        }
        stroke(dim, UIColor(white: 0.75, alpha: 0.22), 2 * u, 1)
        stroke(far, Theme.gold.withAlphaComponent(0.36), 2 * u, 1.2)
        stroke(open, UIColor(red: 0.55, green: 0.42, blue: 0.2, alpha: 0.55), 6 * u, 1.5)
        stroke(open, Theme.gold.withAlphaComponent(0.85), 2.4 * u, 1.6)
        stroke(lit, UIColor(red: 1, green: 0.8, blue: 0.35, alpha: 0.35), 9 * u, 1.7)
        stroke(lit, UIColor(red: 1, green: 0.93, blue: 0.7, alpha: 1), 3.2 * u, 1.8)
        // Little lights run from where you stand toward each place you can go next: the map points the way.
        let moteArt = Art.has("particle_mote") ? "particle_mote" : "vfx_spark"
        if Art.has(moteArt), !UIAccessibility.isReduceMotionEnabled {
            let fromNodes = here.map { [run.map.node($0)] } ?? run.map.nodes.filter { $0.floor == 0 }
            var k = 0
            for n in fromNodes {
                for id in n.next where avail.contains(id) || here == nil {
                    guard k < 3, !Director.shared.calm else { break }   // running lights are decoration: none on a hot phone
                    let a = pos(n), b = pos(run.map.node(id)), mx = (a.x + b.x) / 2
                    let p = CGMutablePath(); p.move(to: a)
                    p.addCurve(to: b, control1: CGPoint(x: mx, y: a.y), control2: CGPoint(x: mx, y: b.y))
                    let m = Art.sprite(moteArt, side: 18 * u)
                    m.blendMode = .add; m.color = Theme.gold; m.colorBlendFactor = 0.5
                    m.position = a; m.zPosition = 1.9; m.alpha = 0
                    world.addChild(m)
                    let go = SKAction.follow(p, asOffset: false, orientToPath: false, duration: 1.4)
                    go.timingMode = .easeInEaseOut
                    m.run(.sequence([.wait(forDuration: 0.35 * Double(k)), .repeatForever(.sequence([
                        .move(to: a, duration: 0), .fadeAlpha(to: 0.9, duration: 0.2),
                        .group([go, .sequence([.wait(forDuration: 1.1), .fadeOut(withDuration: 0.3)])]),
                        .wait(forDuration: 0.9)]))]))
                    k += 1
                }
            }
        }

        // Nodes. R11 declutter: the places you can go now are bigger and glow; places further ahead are subdued;
        // branches you can no longer take stay off the map (Igor: «без херни»).
        let visited = Set(trail)
        // All the next steps glow from ONE layer with ONE pulse action (each node used to run two endless actions).
        let glowLayer = SKNode()
        glowLayer.zPosition = 4
        world.addChild(glowLayer)
        for n in run.map.nodes {
            let isNext = avail.contains(n.id)
            let side = (n.kind == .boss ? 96 : (isNext ? 58 : 50)) * u
            let s = Art.sprite(Self.art(n.kind), side: side)
            s.position = pos(n)
            s.zPosition = 5
            s.name = "node"
            s.userData = ["id": n.id]
            if visited.contains(n.id) { s.alpha = n.id == here ? 1 : 0.7 }
            else if n.kind != .boss && !reach.contains(n.id) && !(here == nil && n.floor == 0) {
                if here != nil { continue }   // dead node: hidden, so only your road and what lies ahead remain
                s.alpha = 0.38
            } else if !isNext && n.kind != .boss {
                s.color = .black; s.colorBlendFactor = 0.34   // further ahead: solid, but quieter than the next step
            }
            if isNext {
                let glow = Art.sprite("vfx_spark", side: side * 1.9)
                glow.blendMode = .add; glow.position = s.position
                glowLayer.addChild(glow)
            }
            if n.kind == .boss {
                // tile_highlight is a .jpg on black: additive, or it draws as a black square (R11).
                let ring = Art.sprite(Art.has("tile_highlight") ? "tile_highlight" : "vfx_spark", side: side * 1.35)
                ring.blendMode = .add
                ring.zPosition = -1; ring.alpha = 0.7
                if !Director.shared.calm { ring.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 18))) }
                s.addChild(ring)
            }
            world.addChild(s)
            nodeSprites[n.id] = s
        }
        if !glowLayer.children.isEmpty {
            glowLayer.alpha = 0.6
            // On a hot phone the glow simply stays lit.
            if Director.shared.calm { glowLayer.alpha = 0.8 } else {
            glowLayer.run(.repeatForever(.sequence([.fadeAlpha(to: 0.9, duration: 0.6), .fadeAlpha(to: 0.45, duration: 0.6)])))
            }
        }
        // "You are here": the hero's own small figure. On the node they stand on (it used to float above it and ran
        // into the top bar); before the first step, at the gate left of the first column (R11: no marker at all there).
        let heroArt = run.hero.rawValue
        let tokenArt = Art.has("\(heroArt)_master") ? "\(heroArt)_master" : (Art.has("hero_\(heroArt)_master") ? "hero_\(heroArt)_master" : "map_star")
        let token = tokenArt == "map_star" ? Art.sprite(tokenArt, side: 30 * u) : Art.sprite(tokenArt, height: 50 * u)
        if token.size.width > 50 * u { token.size = CGSize(width: 50 * u, height: token.size.height * 50 * u / token.size.width) }
        var tokenAt: CGPoint?
        if let h = here, let s = nodeSprites[h] {
            tokenAt = CGPoint(x: s.position.x, y: s.position.y + 8 * u)
        } else if here == nil {
            tokenAt = CGPoint(x: margin - 38 * u - token.size.width / 2, y: (top + bottom) / 2)
        }
        if let at = tokenAt {
            token.position = at
            token.zPosition = 8
            if !Director.shared.calm {
            token.run(.repeatForever(.sequence([.moveBy(x: 0, y: 4 * u, duration: 0.7), .moveBy(x: 0, y: -4 * u, duration: 0.7)])))
            }
            world.addChild(token)
        }
        if here == nil {
            let tip = Theme.label(Loc.t("map_tip"), size: 15 * u, font: Theme.title, color: Theme.cream, stroke: 3)
            tip.position = CGPoint(x: area.midX, y: area.minY + 8 * u)
            tip.name = "map_tip"   // steps back while a place's scroll is open (R13: the scroll's roller cut it)
            stage.addChild(tip)
        }

        // Camera: on a fresh act it shows the boss first, then glides back to the start;
        // later it sits on the step you are about to take.
        maxScroll = max(0, worldW - size.width)
        let focusX = (here.map { pos(run.map.node($0)).x } ?? margin) + step * 0.9
        let target = clampX(size.width * 0.42 - focusX)
        if here == nil && Director.shared.shot == nil && !introShown.contains(run.act) {
            introShown.insert(run.act)
            world.position.x = clampX(-maxScroll)
            world.run(.sequence([.wait(forDuration: 0.6), {
                let m = SKAction.moveTo(x: target, duration: 1.6); m.timingMode = .easeInEaseOut; return m }()]))
        } else {
            world.position.x = target
        }
    }

    private func clampX(_ x: CGFloat) -> CGFloat { min(0, max(-maxScroll, x)) }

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

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, pauseMenu == nil, bagView == nil else { return }
        let p = t.location(in: self)
        dragStartX = p.x; lastX = p.x; lastT = t.timestamp; velocity = 0
        worldX0 = world.position.x; dragged = false
        world.removeAllActions()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, pauseMenu == nil, bagView == nil, !busy else { return }
        let p = t.location(in: self)
        if !dragged && abs(p.x - dragStartX) > 8 * u { dragged = true; closeTooltip() }
        guard dragged else { return }
        var x = worldX0 + p.x - dragStartX
        if x > 0 { x *= 0.35 } else if x < -maxScroll { x = -maxScroll + (x + maxScroll) * 0.35 }
        world.position.x = x
        let dt = max(t.timestamp - lastT, 0.001)
        velocity = velocity * 0.4 + (p.x - lastX) / CGFloat(dt) * 0.6
        lastX = p.x; lastT = t.timestamp
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if dragged { dragged = false; let m = SKAction.moveTo(x: clampX(world.position.x), duration: 0.3); m.timingMode = .easeOut; world.run(m) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self) else { return }
        if let m = pauseMenu { m.tap(p); return }
        if let v = bagView { v.tap(v.convert(p, from: self)); return }
        if dragged {
            dragged = false
            // A flick keeps gliding, then settles inside the map.
            let target = clampX(world.position.x + velocity * 0.28)
            let m = SKAction.moveTo(x: target, duration: 0.45); m.timingMode = .easeOut
            world.run(m)
            return
        }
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
        let w = convert(p, to: world)
        let hit = nodeSprites.filter { hypot($0.value.position.x - w.x, $0.value.position.y - w.y) < 34 * u }
            .min { hypot($0.value.position.x - w.x, $0.value.position.y - w.y) < hypot($1.value.position.x - w.x, $1.value.position.y - w.y) }
        guard let id = hit?.key, let s = hit?.value else { closeTooltip(); return }
        if selected == id && avail(id) { go(to: id, s); return }
        showTooltip(id, s)
    }

    private func closeTooltip() {
        tooltip?.run(.sequence([.fadeOut(withDuration: 0.12), .removeFromParent()]))
        tooltip = nil; selected = nil
        stage.childNode(withName: "map_tip")?.run(.fadeAlpha(to: 1, duration: 0.12))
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
        let lines = Theme.wrap(Loc.t("node.\(kind.rawValue).d"), font: Theme.number, size: ts, width: w * 0.72)
        // The scroll's dark cloth fills only the middle ~62% of its height (rollers and torn edges around it),
        // so the content is laid out inside that band, in light ink (Igor: dark text on the dark scroll was invisible).
        let content = 26 * u + CGFloat(lines.count) * ts * 1.25 + (canGo ? 46 * u : 6 * u)
        let h = content / 0.62
        let tip = SKNode()
        tip.zPosition = 60
        let bg = Art.has("tooltip_scroll") ? Art.sprite("tooltip_scroll", width: w) : SKSpriteNode(color: UIColor(white: 0, alpha: 0.75), size: .zero)
        bg.size = CGSize(width: w, height: h)
        tip.addChild(bg)
        let top = content / 2
        let title = Theme.label(Loc.t("node.\(kind.rawValue)"), size: 17 * u, font: Theme.title, color: Theme.gold, stroke: 3)
        title.verticalAlignmentMode = .center
        title.position = CGPoint(x: 0, y: top - 11 * u)
        Theme.fit(title, width: w * 0.72)
        title.zPosition = 1
        tip.addChild(title)
        let body = Theme.block(lines, size: ts, color: Theme.cream, stroke: 2, width: w * 0.72)
        body.position = CGPoint(x: 0, y: top - 26 * u - ts * 0.5)
        body.zPosition = 1
        tip.addChild(body)
        if canGo {
            let goBtn = ButtonNode(art: "btn_primary", size: CGSize(width: 120 * u, height: 36 * u))
            goBtn.setCaption(Loc.t("map.go"), size: 15 * u)
            goBtn.name = "go"
            goBtn.position = CGPoint(x: 0, y: -top + 20 * u)
            goBtn.zPosition = 2
            tip.addChild(goBtn)
        }
        // Beside the node, kept on screen.
        let sp = convert(s.position, from: world)
        var x = sp.x + (sp.x > area.midX ? -1 : 1) * (w / 2 + s.size.width * 0.6)
        x = min(max(x, area.minX + w / 2), area.maxX - w / 2)
        var y = sp.y
        y = min(max(y, area.minY + h / 2 + 4 * u), area.maxY - h / 2 - 50 * u)
        tip.position = CGPoint(x: x, y: y)
        tip.alpha = 0; tip.setScale(0.9)
        stage.addChild(tip)
        tip.run(.group([.fadeIn(withDuration: 0.12), .scale(to: 1, duration: 0.12)]))
        tooltip = tip
        stage.childNode(withName: "map_tip")?.run(.fadeAlpha(to: 0, duration: 0.12))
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
        // CI: "map" shows a node's scroll, "pause" the pause menu and then the abandon question.
        if Director.shared.shot == "map" {
            run(.wait(forDuration: 1.2)) { [weak self] in
                guard let self, let n = self.run.availableNodes.first, let s = self.nodeSprites[n.id] else { return }
                self.showTooltip(n.id, s)
            }
            return
        }
        if Director.shared.shot == "pause" {
            run(.wait(forDuration: 1.0)) { [weak self] in self?.openPause() }
            run(.wait(forDuration: 3.5)) { [weak self] in self?.pauseMenu?.askAbandonForShot() }
            return
        }
        run(.wait(forDuration: 1.5)) { [weak self] in
            guard let self, let n = self.run.availableNodes.first(where: { $0.kind == .fight }) ?? self.run.availableNodes.first else { return }
            Director.shared.enter(n.id)
        }
    }
}
