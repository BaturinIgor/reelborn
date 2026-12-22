import SpriteKit
import ReelbornCore

/// The hero: one picture per mood (idle / windup / attack / hurt / block / victory / ultimate),
/// swapped with a short cross-fade, plus a slow breathing scale. Never a frame-by-frame flipbook.
final class HeroView: SKNode {
    let art: String
    let body = SKSpriteNode()
    private let ghost = SKSpriteNode()
    let height: CGFloat

    init(hero: HeroDef, height: CGFloat) {
        art = hero.art; self.height = height
        super.init()
        body.anchorPoint = CGPoint(x: 0.5, y: 0)
        ghost.anchorPoint = body.anchorPoint
        ghost.alpha = 0
        addChild(body)
        addChild(ghost)
        pose("master", fade: 0)
        // One idle motion only: the warp breath (stacking it on a scale breath made the body wobble).
        if !UIAccessibility.isReduceMotionEnabled { FX.warpIdle(body, amount: 0.016, period: 2.8) }
        else {
            let breathe = SKAction.sequence([.scaleY(to: 1.022, duration: 1.3), .scaleY(to: 1, duration: 1.3)])
            breathe.timingMode = .easeInEaseOut
            body.run(.repeatForever(breathe), withKey: "breathe")
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    func texture(_ mood: String) -> SKTexture? {
        Art.first(["\(art)_\(mood)", "hero_\(art)_\(mood)", "\(art)_master", "hero_\(art)_master"])
    }

    /// Half the width of the idle picture at this height: the knight's sword tip, a narrow hero's sleeve.
    /// The squad's front rank starts past it (R11: the sword touched the first soldier).
    var halfWidth: CGFloat {
        guard let t = texture("master") else { return height * 0.5 }
        return height * t.size().width / max(1, t.size().height) / 2
    }

    func pose(_ mood: String, fade: TimeInterval = 0.07) {
        guard let t = texture(mood) else { return }
        let size = CGSize(width: height * t.size().width / max(1, t.size().height), height: height)
        // A sprite's size includes its current scale: set it at scale 1, then put the breathing scale back.
        let ky = body.yScale
        body.yScale = 1
        if fade > 0, let old = body.texture {
            ghost.texture = old; ghost.size = body.size; ghost.alpha = 1
            ghost.run(.fadeOut(withDuration: fade))
        }
        body.texture = t
        body.size = size
        body.yScale = ky
    }

    /// Wind up, lunge forward, strike, come back.
    func attack(toward dx: CGFloat, impact: @escaping () -> Void) {
        let hasWindup = Art.first(["\(art)_windup"]) != nil
        run(.sequence([
            .run { [weak self] in self?.pose(hasWindup ? "windup" : "master") },
            .moveBy(x: -dx * 0.06, y: 0, duration: 0.09),
            .run { [weak self] in self?.pose("attack", fade: 0.04) },
            .moveBy(x: dx * 0.22, y: 0, duration: 0.07),
            .run(impact),
            .wait(forDuration: 0.16),
            .moveBy(x: -dx * 0.16, y: 0, duration: 0.2),
            .run { [weak self] in self?.pose("master", fade: 0.12) },
        ]))
    }

    func hurt() {
        pose("hurt", fade: 0.03)
        FX.flash(body, color: Theme.damage)
        run(.sequence([.moveBy(x: -10, y: 0, duration: 0.05), .moveBy(x: 10, y: 0, duration: 0.12),
                       .wait(forDuration: 0.25), .run { [weak self] in self?.pose("master", fade: 0.15) }]))
    }

    func guardUp() {
        pose("block", fade: 0.05)
        run(.sequence([.wait(forDuration: 0.45), .run { [weak self] in self?.pose("master", fade: 0.15) }]))
    }
}

/// One enemy: idle art (attack art for its strike), HP bar, intent and statuses above its head.
final class EnemyView: SKNode {
    let enemyID: Int
    let def: EnemyDef
    let body = SKSpriteNode()
    let bar: BarNode
    private let intentIcon = SKSpriteNode()
    private let intentText = OutlinedLabel()
    private let intentBubble = SKSpriteNode()
    private let statusRow = SKNode()
    private var intentBaseX: CGFloat = 0
    private var infoShift: CGFloat = 0
    private var unitSize: CGFloat = 1
    /// Left edge of the bar + intent block, in this node's space, before any shift.
    var infoLeftBase: CGFloat { bar.position.x - infoShift - bar.width / 2 - 30 * unitSize }
    /// Moves the bar, intent and statuses right by `dx` (a boss beside a minion: its info block hung over the squad).
    func shiftInfo(to dx: CGFloat) {
        let d = dx - infoShift
        guard abs(d) > 0.5 else { return }
        infoShift = dx
        for n in [bar, intentIcon, intentText, intentBubble, statusRow] as [SKNode] { n.position.x += d }
        intentBaseX += d
    }
    private var chipSig = ""
    private let targetGlow: SKSpriteNode
    let height: CGFloat
    var shownHP: Int
    var shownBlock = 0
    private let u: CGFloat

    init(state: EnemyState, height: CGFloat, unit: CGFloat) {
        enemyID = state.id; def = state.def; self.height = height; u = unit
        shownHP = state.hp
        bar = BarNode(width: max(100 * unit, min(165 * unit, height * 1.05)), tint: Theme.damage, style: .enemy)
        targetGlow = Art.sprite("vfx_spark", side: height * 0.9)
        super.init()
        body.anchorPoint = CGPoint(x: 0.5, y: 0)
        if let t = Art.first([def.art]) {
            body.texture = t
            body.size = CGSize(width: height * t.size().width / max(1, t.size().height), height: height)
        } else if let t = Art.tex("enemy_ghoul") {
            // Art not drawn yet (acts 2-3 waiting on Gemini): dark silhouette of a stand-in.
            body.texture = t
            body.size = CGSize(width: height * t.size().width / max(1, t.size().height), height: height)
            body.color = .black; body.colorBlendFactor = 0.85
        }
        targetGlow.blendMode = .add
        targetGlow.position = CGPoint(x: 0, y: height * 0.02)
        targetGlow.yScale = 0.28
        targetGlow.alpha = 0
        targetGlow.zPosition = -1
        addChild(targetGlow)
        addChild(body)

        let boss = def.tier == .boss
        // A boss stands taller, so its bar sits over its crown instead of above it.
        // A boss fills the whole stage height, so its bar, intent and statuses stand at its left, at chest height,
        // in the open space between it and the hero.
        bar.position = boss
            ? CGPoint(x: -(body.size.width * 0.42 + bar.width / 2), y: height * 0.55)
            : CGPoint(x: 0, y: height + 16 * unit)
        if boss {
            // Slow dark aura behind the boss: it reads as "this one is different" at a glance.
            let aura = Art.sprite("vfx_rays", side: height * 1.5)
            aura.position = CGPoint(x: 0, y: height * 0.5)
            aura.zPosition = -2; aura.alpha = 0.45; aura.blendMode = .add
            aura.color = Theme.fate; aura.colorBlendFactor = 0.6
            aura.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 40)))
            aura.run(.repeatForever(.sequence([.fadeAlpha(to: 0.3, duration: 1.8), .fadeAlpha(to: 0.55, duration: 1.8)])))
            addChild(aura)
        }
        bar.zPosition = 5
        addChild(bar)
        bar.set(state.hp, max: state.maxHP, animated: false)

        intentBaseX = bar.position.x
        unitSize = unit
        intentIcon.position = CGPoint(x: bar.position.x - 12 * unit, y: bar.position.y + 36 * unit)
        intentIcon.zPosition = 6
        addChild(intentIcon)
        if Art.has("intent_bubble") {
            intentBubble.texture = Art.tex("intent_bubble")
            intentBubble.size = CGSize(width: 40 * unit, height: 40 * unit * 854 / 775)
            intentBubble.zPosition = 5
            addChild(intentBubble)
        }
        intentText.position = CGPoint(x: bar.position.x + 12 * unit, y: intentIcon.position.y)
        intentText.zPosition = 6
        addChild(intentText)
        // A boss shows its HP number under the bar, so its status chips sit lower (they covered "385/473").
        statusRow.position = CGPoint(x: bar.position.x, y: bar.position.y - (boss ? 38 : 30) * unit)
        statusRow.zPosition = 6
        addChild(statusRow)

        // Heat (R11): the warp grid (a per-frame geometry animation) is kept for bosses only. Everyone else breathes
        // with one cheap scale action, feet planted (the body is anchored at its feet).
        if boss && !UIAccessibility.isReduceMotionEnabled {
            FX.warpIdle(body, amount: 0.02, period: 2.2 + Double.random(in: 0...0.8), phase: Float.random(in: 0...6))
        } else {
            let idle = SKAction.sequence([.scaleY(to: 1.03, duration: 1.1 + Double.random(in: 0...0.4)), .scaleY(to: 1, duration: 1.1)])
            idle.timingMode = .easeInEaseOut
            body.run(.repeatForever(idle), withKey: "breathe")
        }
        if def.tier == .boss || def.id.contains("wisp") || def.id.contains("moth") || def.id.contains("wraith") || def.id.contains("angel") {
            let bob = SKAction.sequence([.moveBy(x: 0, y: 5 * unit, duration: 1.4), .moveBy(x: 0, y: -5 * unit, duration: 1.4)])
            bob.timingMode = .easeInEaseOut
            body.run(.repeatForever(bob))
        }
        update(state, animated: false)
    }
    required init?(coder: NSCoder) { fatalError() }

    var headPoint: CGPoint { CGPoint(x: position.x, y: position.y + height * 0.62) }
    var hitPoint: CGPoint { CGPoint(x: position.x, y: position.y + height * 0.45) }

    func setTargeted(_ on: Bool) {
        targetGlow.removeAllActions()
        if on {
            targetGlow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.9, duration: 0.6), .fadeAlpha(to: 0.45, duration: 0.6)])))
        } else { targetGlow.run(.fadeOut(withDuration: 0.15)) }
    }

    /// The HP bar, intent and status chips step back while the boss's name banner is up (iPad: the banner lay on «6700/6700»).
    func fadeInfo(to a: CGFloat, after delay: TimeInterval = 0, duration: TimeInterval = 0.25, from: CGFloat? = nil) {
        for n in [bar, intentIcon, intentText, intentBubble, statusRow] as [SKNode] {
            n.removeAction(forKey: "infoFade")
            if let from { n.alpha = from }
            n.run(.sequence([.wait(forDuration: delay), .fadeAlpha(to: a, duration: duration)]), withKey: "infoFade")
        }
    }

    /// One plain sentence for the intent tooltip ("Attacks for 6", "Hexes a symbol").
    private(set) var intentLine = ""
    /// Where the intent icon sits, in the enemy's parent's coordinates (tooltips anchor to it, off the body).
    /// Left edge of the intent/HP column (the HP bar and the intent icon), in the parent's coordinates.
    var infoLeftX: CGFloat { position.x + min(bar.calculateAccumulatedFrame().minX, intentIcon.position.x - 20) * xScale }   // incl. HP digits wider than the bar
    var intentAnchor: CGPoint { CGPoint(x: position.x + intentIcon.position.x * xScale, y: position.y + intentIcon.position.y * yScale) }
    /// The whole info block in the parent's coordinates: the HP bar with its digits, the intent badge and its number,
    /// the status chips. Tooltips must never cover it (R11: a tip sat on «6700/6700»).
    var infoRect: CGRect {
        var r = bar.calculateAccumulatedFrame()
        var parts: [CGRect] = [intentText.frame]
        if intentIcon.texture != nil {
            parts.append(intentIcon.frame)
            if intentBubble.parent != nil && !intentBubble.isHidden { parts.append(intentBubble.frame) }
        }
        if !statusRow.children.isEmpty { parts.append(statusRow.calculateAccumulatedFrame()) }
        for f in parts where f.width > 0 && f.height > 0 { r = r.union(f) }
        return CGRect(x: position.x + r.minX * xScale, y: position.y + r.minY * yScale, width: r.width * xScale, height: r.height * yScale)
    }

    func update(_ s: EnemyState, animated: Bool) {
        let it = s.intent
        let icon: String
        switch it.kind {
        case .attack, .attackBlock, .drain: icon = "intent_attack"
        case .block: icon = "intent_block"
        case .buff: icon = "intent_buff"
        case .heal: icon = "icon_heal"
        case .curse, .hex: icon = "intent_debuff"
        case .summon: icon = "icon_summon"
        }
        intentIcon.texture = Art.tex(icon)
        intentIcon.size = intentBubble.parent != nil ? CGSize(width: 25 * u, height: 25 * u) : CGSize(width: 30 * u, height: 30 * u)
        var text = ""
        switch it.kind {
        case .attack, .attackBlock:
            let act = s.def.act
            let v = max(0, Int((Double(it.value + s.strength - s.weaken) * Balance.damage(act)).rounded()))
            text = it.times > 1 ? "\(v)×\(it.times)" : "\(v)"
        case .curse, .hex, .drain: text = "\(it.value)"
        default: text = ""
        }
        switch it.kind {
        case .attack, .attackBlock:
            let v = max(0, Int((Double(it.value + s.strength - s.weaken) * Balance.damage(s.def.act)).rounded()))
            intentLine = Loc.t("intent.attack", v * max(1, it.times)) + (it.kind == .attackBlock ? " · " + Loc.t("intent.block", it.value) : "")
        case .block: intentLine = Loc.t("intent.block", it.value)
        case .buff: intentLine = Loc.t("intent.buff")
        case .curse: intentLine = Loc.t("intent.curse")
        case .hex: intentLine = it.value > 1 ? Loc.t("intent.hexN", it.value) : Loc.t("intent.hex")
        case .drain: intentLine = Loc.t("intent.drain")
        case .heal: intentLine = Loc.t("intent.heal")
        case .summon: intentLine = Loc.t("intent.summon")
        }
        Theme.set(intentText, text, size: 20 * u, color: it.kind == .attack || it.kind == .attackBlock ? Theme.damage : Theme.cream)
        intentText.horizontalAlignmentMode = .left
        intentText.verticalAlignmentMode = .center
        // Offsets are relative to the bar (a boss's bar sits beside it): resetting to absolute x put the badge on the boss's face.
        intentText.position.x = intentBaseX + (intentBubble.parent != nil ? 9 * u : 2 * u)
        intentIcon.position.x = intentBaseX + (text.isEmpty ? 0 : -14 * u)
        intentBubble.position = CGPoint(x: intentIcon.position.x, y: intentIcon.position.y + intentBubble.size.height * 0.06)
        intentBubble.isHidden = intentIcon.texture == nil
        if animated {
            intentIcon.run(.sequence([.scale(to: 1.35, duration: 0.1), .scale(to: 1, duration: 0.15)]))
        }

        var chips: [(String, Int, UIColor)] = []
        if s.block > 0 { chips.append(("status_block", s.block, Theme.block)) }
        if s.poison > 0 { chips.append(("status_poison", s.poison, Theme.poison)) }
        if s.burn > 0 { chips.append(("status_burn", s.burn, Theme.burn)) }
        if s.weaken > 0 { chips.append(("status_vulnerable", s.weaken, Theme.cream)) }
        if s.strength > 0 { chips.append(("status_strength", s.strength, Theme.damage)) }
        let sig = chips.map { "\($0.0)\($0.1)" }.joined(separator: ",")
        let changed = sig != chipSig
        if changed { chipSig = sig; statusRow.removeAllChildren() }
        let w = 34 * u
        for (i, c) in chips.enumerated() where changed {
            let n = SKNode()
            n.position = CGPoint(x: (CGFloat(i) - CGFloat(chips.count - 1) / 2) * w, y: 0)
            let ic = Art.sprite(c.0, side: 22 * u)
            n.addChild(ic)
            let l = Theme.label("\(c.1)", size: 13 * u, color: c.2, stroke: 3)
            l.position = CGPoint(x: 8 * u, y: -8 * u)
            n.addChild(l)
            statusRow.addChild(n)
        }
        bar.set(shownHP, max: s.maxHP, animated: animated)
    }

    /// Called with 75, 50 or 25 when a boss's shown HP first drops past that share.
    var onMilestone: ((Int) -> Void)?
    private var milestonesHit: Set<Int> = []

    func takeHit(_ amount: Int) {
        let was = shownHP
        shownHP -= amount
        if def.tier == .boss, bar.maxValue > 0 {
            for m in [75, 50, 25] where !milestonesHit.contains(m) {
                let line = bar.maxValue * m / 100
                if was > line && shownHP <= line && shownHP > 0 { milestonesHit.insert(m); onMilestone?(m) }
            }
        }
        bar.set(shownHP, max: bar.maxValue, animated: true)
        FX.flash(body)
        body.removeAction(forKey: "knock")
        body.run(.sequence([.moveBy(x: 14 * u, y: 0, duration: 0.05), .moveBy(x: -14 * u, y: 0, duration: 0.16)]), withKey: "knock")
    }

    func heal(_ amount: Int) {
        shownHP += amount
        bar.set(shownHP, max: bar.maxValue, animated: true)
    }

    /// Swaps the body picture at the unit's height. A sprite's size includes its current scale, and the body now
    /// breathes with a scale action, so the size is set at scale 1 and the scale is put back.
    private func setBody(_ t: SKTexture) {
        let kx = body.xScale, ky = body.yScale
        body.xScale = 1; body.yScale = 1
        body.texture = t
        body.size = CGSize(width: height * t.size().width / max(1, t.size().height), height: height)
        body.xScale = kx; body.yScale = ky
    }

    func strike(toward dx: CGFloat, impact: @escaping () -> Void) {
        let idle = body.texture
        let atk = Art.tex(def.art + "_attack")
        run(.sequence([
            .moveBy(x: 10 * u, y: 0, duration: 0.1),
            .run { [weak self] in
                guard let self, let atk else { return }
                self.setBody(atk)
            },
            .moveBy(x: -dx, y: 0, duration: 0.08),
            .run(impact),
            .wait(forDuration: 0.14),
            .moveBy(x: dx - 10 * u, y: 0, duration: 0.2),
            .run { [weak self] in
                guard let self, let idle else { return }
                self.setBody(idle)
            },
        ]))
    }

    func die(in parent: SKNode) {
        removeAllActions()
        body.removeAction(forKey: "breathe")   // the death squash owns the body's scale from here
        bar.run(.fadeOut(withDuration: 0.15))
        intentIcon.run(.fadeOut(withDuration: 0.1)); intentBubble.run(.fadeOut(withDuration: 0.1)); intentText.run(.fadeOut(withDuration: 0.1)); statusRow.run(.fadeOut(withDuration: 0.1))
        targetGlow.run(.fadeOut(withDuration: 0.1))
        FX.flash(body, color: .white, duration: 0.3)
        FX.burst(in: parent, at: hitPoint, count: 16, radius: height * 0.8, size: 34 * u, art: "vfx_ember")
        FX.flipbook("vfx_enemy_death", in: parent, at: hitPoint, width: height * 1.6)
        body.run(.sequence([.wait(forDuration: 0.12),
                            .group([.fadeOut(withDuration: 0.4), .scaleY(to: 0.2, duration: 0.4), .scaleX(to: 1.2, duration: 0.4)]),
                            .run { [weak self] in self?.isHidden = true }]))
    }
}
