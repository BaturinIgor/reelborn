import SpriteKit
import ReelbornCore

/// A story event: illustration on the left, text and choices on the right.
/// After a choice the result (what actually changed) is shown before moving on.
final class EventScene: SKScene {
    var safe = UIEdgeInsets.zero
    let eventID: String
    private let stage = SKNode()
    private var u: CGFloat = 1
    private var buttons: [ButtonNode] = []
    private var done = false
    private var area = CGRect.zero

    private var run: RunState { Director.shared.run }

    init(event: String) { eventID = event; super.init(size: .zero) }
    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        backgroundColor = Theme.ink
        if stage.parent == nil { addChild(stage) }
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) { if stage.parent != nil, !done { layout() } }

    func layout() {
        guard size.width > 10 else { return }
        stage.removeAllChildren(); buttons = []
        let l = max(safe.left, 12), r = max(safe.right, 12)
        area = CGRect(x: l, y: max(safe.bottom, 8), width: size.width - l - r,
                      height: size.height - max(safe.bottom, 8) - max(safe.top, 8))
        u = min(area.height / 390, area.width / 760)
        let ev = Events.event(eventID)

        let bg = SKSpriteNode(texture: Art.first(["bg_map", "bg_menu"]))
        if let t = bg.texture {
            let k = max(size.width / t.size().width, size.height / t.size().height)
            bg.size = CGSize(width: t.size().width * k, height: t.size().height * k)
        }
        bg.position = CGPoint(x: size.width / 2, y: size.height / 2); bg.zPosition = -100
        stage.addChild(bg)
        let shade = SKSpriteNode(color: UIColor(white: 0, alpha: 0.6), size: size)
        shade.position = bg.position; shade.zPosition = -99
        stage.addChild(shade)

        // Illustration.
        let side = min(area.height - 16 * u, area.width * 0.46)
        let pic = Art.sprite(ev.art, side: side)
        pic.position = CGPoint(x: area.minX + side / 2 + 4 * u, y: area.midY)
        stage.addChild(pic)
        // HP and gold, so a choice that costs either can be weighed.
        let rowY = pic.position.y + side / 2 - 20 * u
        let shadeRow = SKShapeNode(rectOf: CGSize(width: 190 * u, height: 32 * u), cornerRadius: 10 * u)
        shadeRow.fillColor = UIColor(white: 0, alpha: 0.55); shadeRow.strokeColor = .clear
        shadeRow.position = CGPoint(x: pic.position.x - side / 2 + 103 * u, y: rowY); shadeRow.zPosition = 2
        stage.addChild(shadeRow)
        let heart = Art.sprite(Art.has("icon_heart") ? "icon_heart" : "icon_heal", side: 22 * u)
        heart.position = CGPoint(x: shadeRow.position.x - 80 * u, y: rowY); heart.zPosition = 3
        stage.addChild(heart)
        let hpL = Theme.label("\(run.hp)/\(run.maxHP)", size: 15 * u)
        hpL.horizontalAlignmentMode = .left; hpL.position = CGPoint(x: heart.position.x + 14 * u, y: rowY); hpL.zPosition = 3
        stage.addChild(hpL)
        let coin = Art.sprite("vfx_coin", side: 20 * u)
        coin.position = CGPoint(x: shadeRow.position.x + 30 * u, y: rowY); coin.zPosition = 3
        stage.addChild(coin)
        let goldL = Theme.label("\(run.gold)", size: 15 * u, color: Theme.gold)
        goldL.horizontalAlignmentMode = .left; goldL.position = CGPoint(x: coin.position.x + 13 * u, y: rowY); goldL.zPosition = 3
        stage.addChild(goldL)

        // Text column.
        let x0 = area.minX + side + 26 * u
        let colW = area.maxX - x0 - 6 * u
        let title = Theme.label(Loc.t("event.\(eventID).title"), size: 26 * u, font: Theme.title, color: Theme.gold)
        title.horizontalAlignmentMode = .left
        title.position = CGPoint(x: x0, y: area.maxY - 28 * u)
        Theme.fit(title, width: colW)
        stage.addChild(title)
        let story = Theme.label(Loc.t("event.\(eventID).text"), size: 14 * u, font: Theme.title, color: Theme.cream, stroke: 2.5)
        story.horizontalAlignmentMode = .left; story.verticalAlignmentMode = .top
        story.numberOfLines = 0; story.preferredMaxLayoutWidth = colW
        story.position = CGPoint(x: x0, y: title.position.y - 22 * u)
        story.name = "story"
        stage.addChild(story)

        let bh = 50 * u, gap = 10 * u
        var y = area.minY + bh / 2 + 4 * u + CGFloat(ev.choices.count - 1) * (bh + gap)
        for c in ev.choices {
            let b = ButtonNode(art: "btn_primary", disabledArt: "btn_disabled", size: CGSize(width: colW, height: bh))
            b.position = CGPoint(x: x0 + colW / 2, y: y)
            let name = Loc.t("event.\(eventID).\(c.id)") + (c.cost > 0 ? "  (" + Loc.t("out.cost", c.cost) + ")" : "")
            Theme.set(b.caption, name, size: 15 * u, font: Theme.title)
            b.caption.verticalAlignmentMode = .center
            b.caption.position = CGPoint(x: 0, y: c.outcomes.isEmpty ? 0 : 8 * u)
            Theme.fit(b.caption, width: colW * 0.86)
            if !c.outcomes.isEmpty {
                let sub = Theme.label(Describe.outcomes(c.outcomes), size: 11 * u, color: Theme.cream, stroke: 2.5)
                sub.position = CGPoint(x: 0, y: -10 * u); sub.zPosition = 1
                Theme.fit(sub, width: colW * 0.86)
                b.addChild(sub)
            }
            b.isEnabled = run.gold >= c.cost
            b.userData = ["id": c.id]
            let idx = buttons.count
            b.action = { [weak self] in self?.choose(idx) }
            stage.addChild(b)
            buttons.append(b)
            y -= bh + gap
        }
        if Director.shared.shot != nil {
            run(.wait(forDuration: 2.0)) { [weak self] in self?.choose(0) }
        }
    }

    private struct Snap { var gold, hp, maxHP, fate, bag, arcana, allies, curses: Int }
    private func snap() -> Snap {
        let r = run
        return Snap(gold: r.gold, hp: r.hp, maxHP: r.maxHP, fate: r.fate, bag: r.bag.count, arcana: r.arcana.count,
                    allies: r.allies.count, curses: r.bag.filter { Catalog.symbol($0.defID).isCurse }.count)
    }

    private func choose(_ k: Int) {
        guard !done else { return }
        let before = snap()
        let lastBag = Set(run.bag.map(\.id))
        Director.shared.run.choose(event: eventID, choice: k)
        guard run.screen != .event(eventID) else { return }   // could not afford
        done = true
        Haptics.tap()
        let after = snap()
        var parts: [String] = []
        if after.gold != before.gold { parts.append(Loc.t("out.gold", after.gold - before.gold)) }
        if after.maxHP != before.maxHP { parts.append(Loc.t("out.maxHP", after.maxHP - before.maxHP)) }
        else if after.hp != before.hp { parts.append(Loc.t("out.hp", after.hp - before.hp)) }
        if after.fate != before.fate { parts.append(Loc.t("out.fate", after.fate - before.fate)) }
        let newSyms = run.bag.filter { !lastBag.contains($0.id) }.map { Describe.name($0.defID) }
        parts += newSyms.map { "+ " + $0 }
        if after.curses < before.curses { parts.append(Loc.t("out.removeCurses", before.curses - after.curses)) }
        if after.arcana > before.arcana, let a = run.arcana.last { parts.append("+ " + Loc.t("arc.\(a.rawValue)")) }
        if after.allies > before.allies, let a = run.allies.last { parts.append("+ " + Loc.t("ally.\(a.id.rawValue)")) }
        if after.bag < before.bag, newSyms.isEmpty { parts.append(Loc.t("out.removeRandom")) }

        for b in buttons { b.run(.fadeOut(withDuration: 0.2)) }
        guard let first = buttons.first else { return }
        let x = first.position.x
        let res = Theme.label(parts.isEmpty ? Loc.t("out.nothing") : parts.joined(separator: "\n"), size: 17 * u,
                              font: Theme.title, color: Theme.gold)
        res.numberOfLines = 0; res.preferredMaxLayoutWidth = first.size.width
        res.position = CGPoint(x: x, y: area.midY - 10 * u)
        res.setScale(0.3); res.alpha = 0
        stage.addChild(res)
        res.run(.group([.fadeIn(withDuration: 0.2), .scale(to: 1, duration: 0.25)]))
        FX.burst(in: stage, at: res.position, count: 14, radius: 90 * u, size: 22 * u, z: 40)

        let next = ButtonNode(art: "btn_secondary", size: CGSize(width: 170 * u, height: 44 * u))
        Theme.set(next.caption, Loc.t("btn.continue"), size: 16 * u, font: Theme.title)
        next.caption.verticalAlignmentMode = .center
        next.position = CGPoint(x: x, y: area.minY + 26 * u)
        next.action = { Director.shared.route() }
        next.alpha = 0
        next.run(.sequence([.wait(forDuration: 0.4), .fadeIn(withDuration: 0.2)]))
        stage.addChild(next)
        buttons = [next]
        if Director.shared.shot != nil { run(.wait(forDuration: 1.6)) { Director.shared.route() } }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self) else { return }
        for b in buttons where b.contains(p) && b.alpha > 0.5 {
            guard b.isEnabled else { Haptics.tap(); return }
            b.press(); Sound.shared.play(.click); b.action?(); return
        }
    }
}
