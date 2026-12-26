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
    /// 1.0.2: on a small phone a long story over long choices did not fit, and the choices were squeezed to 9 pt.
    /// When even the tight layout does not fit, the picture gives way in steps (down to 72%), which widens the text
    /// column, and the screen is laid out again.
    private var picScale: CGFloat = 1

    private var run: RunState { Director.shared.run }

    init(event: String) { eventID = event; super.init(size: .zero) }
    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        backgroundColor = Theme.ink
        if stage.parent == nil { addChild(stage) }
        layout()
    }

    override func didChangeSize(_ oldSize: CGSize) { if stage.parent != nil, !done { layout() } }

    /// Odds written under the plates (tight layout): they leave with the plates when a choice is made.
    private var underLabels: [SKNode] = []

    func layout() { picScale = 1; layoutPass() }

    private func layoutPass() {
        guard size.width > 10 else { return }
        stage.removeAllChildren(); buttons = []; underLabels = []
        let l = max(safe.left, 12), r = max(safe.right, 12)
        area = CGRect(x: l, y: max(safe.bottom, 8), width: size.width - l - r,
                      height: size.height - max(safe.bottom, 8) - max(safe.top, 8))
        u = min(area.height / 390, area.width / 760)
        let ev = Events.event(eventID)

        let bg = SKSpriteNode(texture: Art.first(["bg_event", "bg_map", "bg_menu"]))   // art 430: the fortune-teller's corner
        if let t = bg.texture {
            let k = max(size.width / t.size().width, size.height / t.size().height)
            bg.size = CGSize(width: t.size().width * k, height: t.size().height * k)
        }
        bg.position = CGPoint(x: size.width / 2, y: size.height / 2); bg.zPosition = -100
        stage.addChild(bg)
        let shade = SKSpriteNode(color: UIColor(white: 0, alpha: Art.has("bg_event") ? 0.3 : 0.42), size: size)   // the painted room is calm in the middle and needs less shade than the map
        shade.position = bg.position; shade.zPosition = -99
        stage.addChild(shade)

        // Illustration.
        let side = min(area.height - 16 * u, area.width * 0.46) * picScale
        let pic = Art.sprite(Art.has(ev.art) ? ev.art : (Events.standIn[ev.id] ?? "bg_map"), side: side)
        pic.position = CGPoint(x: area.minX + side / 2 + 4 * u, y: area.midY)
        stage.addChild(pic)
        // HP and gold, so a choice that costs either can be weighed (the battle plaques, refreshed after a choice).
        let rowY = pic.position.y + side / 2 - 22 * u
        let bar = BarNode(width: 150 * u, tint: nil, style: .hero)
        bar.set(run.hp, max: run.maxHP, animated: false)
        bar.position = CGPoint(x: pic.position.x - side / 2 + 8 * u + 75 * u, y: rowY); bar.zPosition = 3
        stage.addChild(bar)
        hpBar = bar
        let barH = bar.calculateAccumulatedFrame().height
        if Art.has("plaque_gold") {
            let plaque = Art.sprite("plaque_gold", height: barH * 0.95)
            plaque.position = CGPoint(x: bar.position.x + 75 * u + 6 * u + plaque.size.width / 2, y: rowY); plaque.zPosition = 3
            stage.addChild(plaque)
            let gl = Theme.label("", size: plaque.size.height * 0.42, color: Theme.gold, stroke: 3)
            gl.position = CGPoint(x: plaque.position.x + plaque.size.width * 0.1, y: rowY); gl.zPosition = 4
            stage.addChild(gl)
            goldL = gl; goldW = plaque.size.width * 0.6
        } else {
            let coin = Art.sprite("vfx_coin", side: 20 * u)
            coin.position = CGPoint(x: bar.position.x + 95 * u, y: rowY); coin.zPosition = 3
            stage.addChild(coin)
            let gl = Theme.label("", size: 15 * u, color: Theme.gold)
            gl.horizontalAlignmentMode = .left; gl.position = CGPoint(x: coin.position.x + 13 * u, y: rowY); gl.zPosition = 3
            stage.addChild(gl)
            goldL = gl; goldW = 80 * u
        }
        refreshRow(animated: false)

        // Text column.
        let x0 = area.minX + side + 26 * u
        let colW = area.maxX - x0 - 6 * u
        let title = Theme.label(Loc.t("event.\(eventID).title"), size: 26 * u, font: Theme.title, color: Theme.gold)
        title.horizontalAlignmentMode = .left
        title.position = CGPoint(x: x0, y: area.maxY - 28 * u)
        Theme.fit(title, width: colW)
        stage.addChild(title)
        let story = Theme.label(Loc.t(eventID == "sphinx" && run.sphinxRiddle > 0 ? "event.sphinx.text\(run.sphinxRiddle)" : "event.\(eventID).text"), size: 14 * u, font: Theme.title, color: Theme.cream, stroke: 2.5)
        story.horizontalAlignmentMode = .left; story.verticalAlignmentMode = .top
        story.numberOfLines = 0; story.preferredMaxLayoutWidth = colW
        story.position = CGPoint(x: x0, y: title.position.y - 22 * u)
        story.name = "story"
        stage.addChild(story)

        // Title line + odds lines. A long odds line breaks at its " · " (success / else), never mid-word.
        // R11: every button is as tall as ITS OWN lines need. The gold face of btn_primary (512×193 art) is only
        // x 0.318…0.875 and y 0.26…0.70 of the plate, and the end caps grow with the plate's height, so a taller
        // plate has a narrower face. Before, all buttons shared one height sized for 56% of it and the honest-odds
        // line («Else: a curse») sat on the bottom gold rail in en/ru/th/ja.
        let capS = max(Theme.minText, 16 * u), subS = max(Theme.minText, 12.5 * u)
        let capPitch = capS * 1.15, subPitch = subS * 1.22
        let artAspect: CGFloat = 512.0 / 193.0
        func faceWidth(_ h: CGFloat) -> CGFloat { max(40 * u, colW - 0.443 * artAspect * h - 10 * u) }
        // Taller than colW / 3.1 the plate would leave its 9-slice mode and smear the gem, so that is the cap.
        let hMin = 58 * u, hMax = max(hMin, colW / 3.1)
        func plan(_ c: EventChoice, compact: Bool = false) -> (h: CGFloat, cap: [String], sub: [String], block: CGFloat) {
            let name = Loc.t("event.\(eventID).\(c.id)") + (c.cost > 0 ? "  (" + Loc.t("out.cost", c.cost) + ")" : "")
            // A riddle's answers keep their outcome hidden: knowing the story is the edge.
            let odds: String? = c.outcomes.isEmpty ? nil : (c.id.hasPrefix("answer_") ? Loc.t("event.riddle") : Describe.outcomes(c.outcomes))
            var h = hMin
            while true {
                // Every part is wrapped with the real font at this height's face width, so the plate is sized by the
                // lines actually drawn. 0.92: the small-caps glyphs draw a little wider than the measured string.
                let tw = faceWidth(h) * 0.92
                let cap = Array(Theme.wrap(name, font: Theme.title, size: capS, width: tw).prefix(2))
                var sub: [String] = []
                if let odds {
                    var parts = [odds]
                    if Theme.wrap(odds, font: Theme.title, size: subS, width: tw).count > 1 {
                        for sep in [" · ", " ・", "・"] where odds.contains(sep) {
                            parts = odds.components(separatedBy: sep).map { $0.trimmingCharacters(in: .whitespaces) }
                            break
                        }
                    }
                    // Compact (small phone): the odds stay on one line, fitted to the face, never under 12 pt.
                    sub = compact ? [odds] : parts.flatMap { Theme.wrap($0, font: Theme.title, size: subS, width: tw) }
                }
                let block = capPitch * CGFloat(max(1, cap.count)) + subPitch * CGFloat(sub.count)
                if block <= h * 0.42 || h >= hMax { return (h, cap, sub, block) }
                h = min(hMax, h + 6 * u)
            }
        }
        var plans = ev.choices.map { plan($0) }
        // The stack must also fit under the story text (on a phone the buttons covered the title).
        let storyBottom = story.position.y - story.frame.height - 8 * u
        let n = CGFloat(ev.choices.count)
        let room = storyBottom - area.minY - 4 * u
        var gap = 8 * u
        var total: CGFloat = 0
        for pl in plans { total += pl.h }
        if total + gap * (n - 1) > room { gap = 4 * u }
        if total + gap * (n - 1) > room {
            // Too tall for the small phone: one-line odds first (the squeeze below drew them at 9 pt on SE, R12).
            plans = ev.choices.map { plan($0, compact: true) }
            total = 0
            for pl in plans { total += pl.h }
        }
        // 1.0.2: still too tall (SE, long odds): the odds leave the plates. Each plate keeps only its title and the
        // odds are written under it across the whole column, at full size (they used to be squeezed to 9 pt).
        // R14: the same when the stack fits but ONE plate is capped and would shrink its own text (Star Well and the
        // Grave on SE drew at 9 pt with room to spare).
        func shrinks(_ ps: [(h: CGFloat, cap: [String], sub: [String], block: CGFloat)]) -> Bool { ps.contains { $0.block > $0.h * 0.435 } }
        var under: [[String]] = Array(repeating: [], count: plans.count)
        if total + gap * (n - 1) > room || shrinks(plans) {
            var t: CGFloat = 0
            let allOdds = ev.choices.map { c -> String? in c.outcomes.isEmpty ? nil : (c.id.hasPrefix("answer_") ? Loc.t("event.riddle") : Describe.outcomes(c.outcomes)) }
            var tightPlans = plans, tightUnder = under
            for (i, c) in ev.choices.enumerated() {
                let name = Loc.t("event.\(eventID).\(c.id)") + (c.cost > 0 ? "  (" + Loc.t("out.cost", c.cost) + ")" : "")
                // R15: the Sphinx has a fourth, paid choice, so «all odds equal» never held and the hint was counted
                // three times (10 pt text). In the tight layout a riddle's answers carry no line: the story asks the riddle.
                let odds: String? = c.id.hasPrefix("answer_") ? nil : allOdds[i]
                let cap = Array(Theme.wrap(name, font: Theme.title, size: capS, width: faceWidth(hMin) * 0.92).prefix(2))
                let block = capPitch * CGFloat(max(1, cap.count))
                // Tall enough for a two-line title to sit on the face at full size.
                let h = min(hMax, max(hMin, block / 0.42))
                tightPlans[i] = (h, cap, [], block)
                tightUnder[i] = odds.map { Theme.wrap($0, font: Theme.title, size: subS, width: colW * 0.94) } ?? []
                t += h + CGFloat(tightUnder[i].count) * subPitch + (tightUnder[i].isEmpty ? 0 : 2 * u)
            }
            if t + 7 * u * (n - 1) <= room && !shrinks(tightPlans) { plans = tightPlans; under = tightUnder; total = t; gap = 7 * u }
        }
        // Still no room at full text size: the picture gives way and everything is laid out again.
        if (total + gap * (n - 1) > room || shrinks(plans)) && picScale > 0.73 {
            picScale = max(0.72, picScale - 0.14)
            layoutPass()
            return
        }
        if total + gap * (n - 1) > room, total > 0 {
            // Still too tall (a long story over long choices): every plate gives up the same share and its text
            // squeezes onto the face (below) instead of running under the story.
            let f = max(0.5, (room - gap * (n - 1)) / total)
            for i in plans.indices { plans[i].h *= f }
            total *= f
        }
        var y = area.minY + 4 * u + total + gap * (n - 1)   // top edge of the stack
        for (ci, c) in ev.choices.enumerated() {
            let pl = plans[ci]
            let bh = pl.h
            let b = ButtonNode(art: "btn_primary", disabledArt: "btn_disabled", size: CGSize(width: colW, height: bh))
            b.position = CGPoint(x: x0 + colW / 2, y: y - bh / 2)
            // The face's centre: right of the plate's centre (the gem cap is the wider one) and a touch above it.
            let textW = faceWidth(bh), textX = 0.0965 * artAspect * bh, faceY = bh * 0.018
            let cl = pl.cap
            Theme.set(b.caption, cl.joined(separator: "\n"), size: capS, font: Theme.title, color: Theme.ink, stroke: 0)
            b.caption.numberOfLines = 0
            b.caption.verticalAlignmentMode = .center
            let sl = pl.sub
            let capH = capPitch * CGFloat(max(1, cl.count))
            let block = pl.block
            b.caption.position = CGPoint(x: textX, y: faceY + block / 2 - capH / 2)
            Theme.fit(b.caption, width: textW)
            for (i, t) in sl.enumerated() {
                let sub = Theme.label(t, size: subS, font: Theme.title, color: UIColor(red: 0.30, green: 0.12, blue: 0.08, alpha: 1), stroke: 0)
                sub.verticalAlignmentMode = .center
                sub.position = CGPoint(x: textX, y: faceY + block / 2 - capH - (CGFloat(i) + 0.5) * subPitch); sub.zPosition = 1
                Theme.fit(sub, width: textW)
                b.addChild(sub)
            }
            // Odds written under the plate (tight layout).
            for (i, t) in under[ci].enumerated() {
                let l = Theme.label(t, size: subS, font: Theme.title, color: Theme.cream, stroke: 2.5)
                l.verticalAlignmentMode = .center
                l.position = CGPoint(x: x0 + colW / 2, y: y - bh - 2 * u - (CGFloat(i) + 0.5) * subPitch); l.zPosition = 2
                Theme.fit(l, width: colW)
                stage.addChild(l); underLabels.append(l)
            }
            // A capped (short) plate squeezes its text block onto the face instead of letting it spill.
            let k = min(1, bh * 0.435 / max(1, block))
            if k < 1 {
                for node in [b.caption as SKNode] + b.children.filter({ $0 is SKLabelNode && $0 !== b.caption }) {
                    node.position.y = faceY + (node.position.y - faceY) * k; node.xScale *= k; node.yScale *= k
                }
            }
            b.isEnabled = run.canChoose(event: eventID, choice: buttons.count)
            b.userData = ["id": c.id]
            let idx = buttons.count
            b.action = { [weak self] in self?.choose(idx) }
            stage.addChild(b)
            buttons.append(b)
            y -= bh + gap + (under[ci].isEmpty ? 0 : CGFloat(under[ci].count) * subPitch + 2 * u)
        }
        if Director.shared.shot != nil {
            run(.wait(forDuration: 2.0)) { [weak self] in self?.choose(0) }
        }
    }

    private var hpBar: BarNode?
    private var goldL: OutlinedLabel?
    private var goldW: CGFloat = 80
    private var leaving = false

    private func refreshRow(animated: Bool) {
        hpBar?.set(run.hp, max: run.maxHP, animated: animated)
        if let g = goldL {
            let size = g.fontSize
            Theme.set(g, "\(run.gold)", size: size, color: Theme.gold, stroke: 3)
            g.verticalAlignmentMode = .center
            Theme.fit(g, width: goldW)
        }
    }

    private struct Snap { var gold, hp, maxHP, fate, bag, arcana, allies, curses, levels: Int }
    private func snap() -> Snap {
        let r = run
        return Snap(gold: r.gold, hp: r.hp, maxHP: r.maxHP, fate: r.fate, bag: r.bag.count, arcana: r.arcana.count,
                    allies: r.allies.count, curses: r.bag.filter { Catalog.symbol($0.defID).isCurse }.count,
                    levels: 0)
    }

    private func choose(_ k: Int) {
        guard !done else { return }
        let before = snap()
        let lastBag = Set(run.bag.map(\.id))
        let beforeBag = run.bag
        Director.shared.run.choose(event: eventID, choice: k)
        guard run.screen != .event(eventID) else { return }   // could not afford
        done = true
        Store.saveRun(Director.shared.run)   // R16: a roll (the Sphinx, the well) cannot be retried by closing the game
        Haptics.tap()
        let after = snap()
        // Each change on its own line: losses in red, gains in gold.
        var parts: [(String, Bool)] = []
        if after.gold != before.gold { parts.append((Loc.t("out.gold", after.gold - before.gold), after.gold < before.gold)) }
        if after.maxHP != before.maxHP { parts.append((Loc.t("out.maxHP", after.maxHP - before.maxHP), after.maxHP < before.maxHP)) }
        else if after.hp != before.hp { parts.append((Loc.t("out.hp", after.hp - before.hp), after.hp < before.hp)) }
        if after.fate != before.fate { parts.append((Loc.t("out.fate", after.fate - before.fate), after.fate < before.fate)) }
        let newSyms = run.bag.filter { !lastBag.contains($0.id) }
        parts += newSyms.map { ("+ " + Describe.name($0.defID), Catalog.symbol($0.defID).isCurse) }
        if after.curses < before.curses { parts.append((Loc.t("out.removeCurses", before.curses - after.curses), false)) }
        if after.arcana > before.arcana, let a = run.arcana.last { parts.append(("+ " + Loc.t("arc.\(a.rawValue)"), false)) }
        if after.allies > before.allies, let a = run.allies.last { parts.append(("+ " + Loc.t("ally.\(a.id.rawValue)"), false)) }
        // Upgrades: only symbols that were already in the bag (a new symbol is not an upgrade).
        let oldLevels = Dictionary(beforeBag.map { ($0.id, $0.level) }, uniquingKeysWith: { a, _ in a })
        let upgraded = run.bag.filter { s in oldLevels[s.id].map { s.level > $0 } ?? false }.count
        if upgraded > 0 { parts.append((Loc.t("out.upgraded", upgraded), false)) }
        if after.bag < before.bag, newSyms.isEmpty { parts.append((Loc.t("out.removeRandom"), true)) }
        if parts.isEmpty { parts.append((Loc.t("out.nothing"), false)) }
        // A line of story after the choice: what the world says back.
        let choiceID = Events.event(eventID).choices[k].id
        var flavourKey = "event.\(eventID).\(choiceID).after"
        if eventID == "sphinx", choiceID.hasPrefix("answer_") {
            flavourKey = after.arcana > before.arcana ? "event.sphinx.right" : "event.sphinx.wrong"
        }
        let flavour = Loc.t(flavourKey) == flavourKey ? nil : Loc.t(flavourKey)
        let anyLoss = parts.contains { $0.1 }
        let anyGain = parts.contains { !$0.1 } && !(parts.count == 1 && parts[0].0 == Loc.t("out.nothing"))
        refreshRow(animated: true)
        // The outcome is heard, not just read: a win rings, a loss stings.
        if anyGain { Sound.shared.play(after.gold > before.gold ? .coins : .sparkle) }
        if anyLoss { Sound.shared.play(.curse, volume: anyGain ? 0.5 : 0.9) }
        if anyGain && !anyLoss { Haptics.hit(0.5) }

        for b in buttons { b.run(.fadeOut(withDuration: 0.2)) }
        for l in underLabels { l.run(.sequence([.fadeOut(withDuration: 0.2), .removeFromParent()])) }
        underLabels = []
        guard let first = buttons.first else { return }
        let x = first.position.x
        let res = SKNode()
        let rs = 17 * u, lineH = rs * 1.3
        // Lines are centred on x: never wider than twice the room to the nearer screen edge (R8: cut in DE/FI/SE).
        let room = max(120 * u, 2 * (min(area.maxX - x, x - area.minX) - 16 * u))
        var lineCount = 0
        var flavourH: CGFloat = 0
        if let flavour {
            let fs = 14 * u
            let fw = min(first.size.width * 1.15, room)
            let lines = Theme.wrap(flavour, font: Theme.number, size: fs, width: fw)
            let blk = Theme.block(lines, size: fs, font: Theme.number, color: Theme.cream, stroke: 3, width: fw)
            flavourH = CGFloat(lines.count) * fs * 1.3 + 10 * u
            blk.position = CGPoint(x: 0, y: flavourH)
            blk.alpha = 0
            blk.run(.sequence([.wait(forDuration: 0.15), .fadeIn(withDuration: 0.35)]))
            res.addChild(blk)
        }
        for (text, loss) in parts {
            let pw = min(first.size.width, room)
            let lines = Theme.wrap(text, font: Theme.title, size: rs, width: pw)
            let blk = Theme.block(lines, size: rs, font: Theme.title, color: loss ? Theme.damage : Theme.gold, stroke: 4, width: pw)
            blk.position = CGPoint(x: 0, y: -CGFloat(lineCount) * lineH)
            res.addChild(blk)
            lineCount += max(1, lines.count)
        }
        res.position = CGPoint(x: x, y: area.midY - 10 * u + CGFloat(lineCount - 1) * lineH / 2 - flavourH / 2)
        res.setScale(0.3); res.alpha = 0
        stage.addChild(res)
        res.run(.group([.fadeIn(withDuration: 0.2), .scale(to: 1, duration: 0.25)]))
        if anyLoss {
            Haptics.hit(0.5)
        } else if anyGain {
            FX.burst(in: stage, at: CGPoint(x: x, y: area.midY - 10 * u), count: 14, radius: 90 * u, size: 22 * u, z: 40)
        }

        let next = ButtonNode(art: "btn_secondary", size: CGSize(width: 170 * u, height: 44 * u))
        Theme.set(next.caption, Loc.t("btn.continue"), size: 16 * u, font: Theme.title)
        next.caption.verticalAlignmentMode = .center
        next.position = CGPoint(x: x, y: area.minY + 26 * u)
        next.action = { [weak self] in
            guard let self, !self.leaving else { return }
            self.leaving = true
            Director.shared.route()
        }
        next.alpha = 0
        next.run(.sequence([.wait(forDuration: 0.4), .fadeIn(withDuration: 0.2)]))
        stage.addChild(next)
        buttons = [next]
        if Director.shared.shot != nil { run(.wait(forDuration: 1.6)) { next.action?() } }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let p = touches.first?.location(in: self) else { return }
        for b in buttons where b.contains(p) && b.alpha > 0.5 {
            guard b.isEnabled else { Haptics.tap(); return }
            b.press(); Sound.shared.play(.click); b.action?(); return
        }
    }
}
