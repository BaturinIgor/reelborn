import SpriteKit
import ReelbornCore

/// The finale of a cleared act, shown once between the boss fight and the next act's title card.
/// The boss's painting turns to ash, a gold title slams down, the hero steps forward in light and
/// the act's numbers count up to a gold rain. Act 1 is the end of the free trial, so this is the
/// moment the player feels they have won something before the unlock offer.
final class ActFinaleScene: MenuScene {
    override var showsRunBar: Bool { false }
    override var titleKey: String { "" }
    // Act 1 ends in its own hall after the victory, in dawn light (art 434; reviewers found the screen too dark).
    override var backgroundArt: [String] { (cleared == 1 ? ["bg_finale"] : []) + ["bg_act\(cleared)_battle", "bg_menu"] }
    private let cleared: Int
    private let done: () -> Void
    private var canLeave = false
    /// Act 1: the Weaver's picture is up (after Continue); a tap moves on once `glimpseSkippable`.
    private var glimpseUp = false, glimpseSkippable = false, glimpseDone = false

    static func key(seed: UInt64, act: Int) -> String { "rb.finale.\(seed).\(act)" }

    init(cleared: Int, done: @escaping () -> Void) {
        self.cleared = cleared; self.done = done
        super.init(size: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func build() {
        Director.shared.keepAwake(9)   // the stats and the act-II hook count up to ~6.5 s: keep 60 fps until they land
        let quiet = UIAccessibility.isReduceMotionEnabled
        Sound.shared.fadeMusicOut(0.3)
        // Dim the battlefield so the gold reads.
        let dim = SKSpriteNode(color: .black, size: CGSize(width: size.width * 1.2, height: size.height * 1.2))
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2); dim.alpha = 0.35; dim.zPosition = 0
        stage.addChild(dim)
        dim.run(.fadeAlpha(to: cleared == 1 && Art.has("bg_finale") ? 0.16 : 0.62, duration: 1.2))

        // 1. The boss, already beaten, flares white and breaks up into pale motes that drift away.
        var bossArt = ["boss_bone_oracle", "boss_tide_bishop", "boss_fate_weaver"][min(max(cleared, 1), 3) - 1]
        // Act 1 has two bosses: the one this run met is the one that breaks up.
        if cleared == 1, Director.shared.run?.stats.enemiesMet.contains("boss_grave_bellringer") == true { bossArt = "boss_grave_bellringer" }
        if Art.has("enemy_\(bossArt)") {
            let boss = Art.sprite("enemy_\(bossArt)", height: area.height * 0.8)
            boss.position = CGPoint(x: area.maxX - boss.size.width * 0.42, y: area.midY - 10 * u)
            boss.zPosition = 2
            stage.addChild(boss)
            // R11: the old "ash" was a black tint and read as a dark hole. A tint can only darken a sprite, so an
            // additive copy of the same painting on top lifts it to white; then the figure fades upward.
            let flare = SKSpriteNode(texture: boss.texture, size: boss.size)
            flare.blendMode = .add; flare.alpha = 0; flare.zPosition = 1
            boss.addChild(flare)
            flare.run(.sequence([.wait(forDuration: 0.25), .fadeAlpha(to: Prefs.flash ? 1 : 0.4, duration: 0.14)]))
            boss.run(.sequence([.wait(forDuration: 0.25),
                                .run { Sound.shared.play(.shatter); Haptics.hit(0.9) },
                                .wait(forDuration: 0.4),
                                .group([.fadeOut(withDuration: 1.5), .moveBy(x: 0, y: 24 * u, duration: 1.5)]),
                                .removeFromParent()]))
            let c = boss.position
            let bossW = boss.size.width, bossH = boss.size.height
            run(.wait(forDuration: 0.3)) { [weak self] in
                guard let self else { return }
                if Art.has("vfx_thread_snap_1") { FX.flipbook("vfx_thread_snap", in: self.stage, at: c, width: bossH * 0.9, z: 3, frameTime: 0.14) }
                FX.burst(in: self.stage, at: c, count: quiet ? 8 : 22, radius: bossH * 0.6, size: 20 * self.u, art: Art.has("particle_mote") ? "particle_mote" : "vfx_spark", z: 4, color: Theme.cream)
            }
            // Cream motes rise out of the fading figure: a handful of existing sprites, one finite action each (no emitter).
            // Decoration: skipped while the phone is hot or saving power.
            if Art.has("particle_mote"), !Director.shared.calm {
                for i in 0..<(quiet ? 6 : 14) {
                    let m = Art.sprite("particle_mote", side: CGFloat.random(in: 16...30) * u)
                    m.blendMode = .add; m.color = Theme.cream; m.colorBlendFactor = 0.7
                    m.position = CGPoint(x: c.x + CGFloat.random(in: -0.32...0.32) * bossW, y: c.y + CGFloat.random(in: -0.4...0.3) * bossH)
                    m.zPosition = 4; m.alpha = 0
                    stage.addChild(m)
                    let t = Double.random(in: 1.2...1.9)
                    let rise = SKAction.moveBy(x: CGFloat.random(in: -20...20) * u, y: CGFloat.random(in: 50...110) * u, duration: t)
                    rise.timingMode = .easeOut
                    m.run(.sequence([.wait(forDuration: 0.55 + Double(i) * 0.05),
                                     .group([rise, .sequence([.fadeAlpha(to: 0.95, duration: 0.2), .fadeOut(withDuration: t - 0.2)])]),
                                     .removeFromParent()]))
                }
            }
        }

        // 2. The title slams down with rays and a deep boom.
        let titleY = area.maxY - 46 * u
        let banner = Art.sprite(Art.has("banner_victory") ? "banner_victory" : "combo_banner", width: min(area.width * 0.6, 470 * u))
        banner.position = CGPoint(x: area.midX, y: titleY); banner.zPosition = 20
        banner.alpha = 0; banner.setScale(2.6)
        stage.addChild(banner)
        let roman = ["I", "II", "III"][min(max(cleared, 1), 3) - 1]
        let t = Theme.label(Loc.t("finale.title", roman), size: 30 * u, font: Theme.title, color: Theme.gold, stroke: 5)
        t.position = CGPoint(x: 0, y: banner.size.height * 0.02); t.zPosition = 1
        Theme.fit(t, width: banner.size.width * 0.62)
        banner.addChild(t)
        let slam = SKAction.group([.fadeIn(withDuration: 0.08), .scale(to: 1, duration: 0.18)]); slam.timingMode = .easeIn
        banner.run(.sequence([.wait(forDuration: 1.0), slam, .run { [weak self] in
            guard let self else { return }
            Sound.shared.play(.actClear); Sound.shared.play(.boom, volume: 0.8)
            Haptics.hit(1)
            FX.shake(self.stage, strength: 9 * self.u, duration: 0.4)
            FX.bloom("vfx_rays", in: self.stage, at: banner.position, side: self.area.width * 0.9, z: 19, duration: 3.0, spin: 0.5, peak: 0.7)
            FX.burst(in: self.stage, at: banner.position, count: quiet ? 10 : 30, radius: self.area.width * 0.3, size: 22 * self.u, z: 21, color: Theme.gold)
        }, .scale(to: 1.04, duration: 0.08), .scale(to: 1, duration: 0.1)]))

        // 3. The hero steps out of the light.
        let def = Heroes.all.first { $0.id == run.hero }
        let art = def?.art ?? "knight"
        let heroName = Art.has("\(art)_master") ? "\(art)_master" : "hero_\(art)_master"
        if Art.has(heroName) {
            let h = Art.sprite(heroName, height: area.height * 0.62)
            // On 4:3 screens the hero is wide: keep it left of the plate and the Weaver's line (iPad shot had it over the text).
            let maxW = (area.midX + 20 * u) - area.width * 0.29 - area.minX - 24 * u
            if h.size.width > maxW { h.size = CGSize(width: maxW, height: h.size.height * maxW / h.size.width) }
            h.position = CGPoint(x: area.minX + h.size.width * 0.5 + 10 * u, y: area.minY + h.size.height * 0.5 + 6 * u)
            h.zPosition = 10; h.alpha = 0
            // R11: a bigger, brighter halo, so the hero (not the dim hall) is what the eye lands on.
            let glow = Art.has("vfx_rays") ? Art.sprite("vfx_rays", side: h.size.height * 1.5) : SKSpriteNode()
            glow.blendMode = .add; glow.alpha = 0; glow.zPosition = -1; glow.color = Theme.gold; glow.colorBlendFactor = 0.4
            h.addChild(glow)
            stage.addChild(h)
            h.position.x -= 60 * u
            let enter = SKAction.group([.fadeIn(withDuration: 0.35), .moveBy(x: 60 * u, y: 0, duration: 0.45)]); enter.timingMode = .easeOut
            h.run(.sequence([.wait(forDuration: 1.5), enter,
                             .repeatForever(.sequence([.scaleY(to: 1.015, duration: 1.4), .scaleY(to: 1, duration: 1.4)]))]))
            glow.run(.sequence([.wait(forDuration: 1.5), .fadeAlpha(to: Prefs.flash ? 0.8 : 0.5, duration: 0.6),
                                .repeatForever(.sequence([.rotate(byAngle: 0.3, duration: 3)]))]))
        }

        // 4. The act's numbers count up one by one, each landing harder than the last.
        let s = run.stats
        let rows: [(String, Int)] = [
            (Loc.t("end.kills"), s.kills),
            (Loc.t("end.biggest"), s.biggestHit),
            (Loc.t("end.combos"), s.combos),
            (Loc.t("end.gold"), s.goldEarned),
        ]
        let colX = area.midX + 20 * u
        // R11 layout, bottom-up (the hook used to run under Continue): the button sits at the bottom, the hook line
        // above it with a real gap, the Weaver's line above that; the stat rows tighten when the screen is short.
        let hasHook = cleared == 1 && s.biggestHit > 0
        let btnH = 44 * u, btnY = area.minY + 26 * u
        let btnTop = btnY + btnH * 0.53            // the button pulses to 1.05
        let hookS = 26 * u
        // The Weaver's line: one line where it fits (down to 80% size), two in the long languages; the layout follows.
        let line = Theme.paragraph(Loc.t(bossArt == "boss_grave_bellringer" ? "finale.line1b" : "finale.line\(min(cleared, 2))"), size: 17 * u, font: Theme.title, color: Theme.fate, stroke: 3.5,
                                   width: area.width * 0.58, maxLines: 1)
        let lineS = (line.children.first as? SKLabelNode)?.fontSize ?? 17 * u
        let lineUp = lineS * 0.6                                                        // above the first line's centre
        let lineDown = CGFloat(max(0, line.children.count - 1)) * lineS * 1.22 + lineS * 0.6   // below it
        let stack: CGFloat = hasHook ? hookS * 0.6 + 6 * u + lineDown : 0   // hook centre up to the first line's centre
        let minLineY = btnTop + (hasHook ? 10 * u + hookS * 0.6 + stack : 14 * u + lineDown)
        let y0 = titleY - 82 * u
        let pitch = max(26 * u, min(38 * u, (y0 - 22 * u - (minLineY + lineUp + 8 * u)) / 3.5))
        let plateBottom = y0 - 3.5 * pitch - 22 * u
        let lineY = max(minLineY, plateBottom - 8 * u - lineUp)   // under the plate, never on its frame
        let hookY = lineY - stack
        if Art.has("panel_large") {
            let plate = Art.sprite("panel_large", width: area.width * 0.6)
            plate.size = CGSize(width: area.width * 0.6, height: 4 * pitch + 44 * u)
            plate.position = CGPoint(x: colX, y: y0 - 1.5 * pitch)
            plate.zPosition = 11; plate.alpha = 0
            stage.addChild(plate)
            plate.run(.sequence([.wait(forDuration: 1.9), .fadeAlpha(to: 0.92, duration: 0.25)]))
        }
        var y = y0
        let rowStart = 2.0
        for (i, (k, v)) in rows.enumerated() {
            let a = Theme.label(k, size: 19 * u, font: Theme.title, color: Theme.cream, stroke: 3)
            a.horizontalAlignmentMode = .right; a.position = CGPoint(x: colX - 10 * u, y: y)
            Theme.fit(a, width: area.width * 0.28)
            let b = Theme.label("0", size: 28 * u, color: Theme.gold, stroke: 4)
            b.horizontalAlignmentMode = .left; b.position = CGPoint(x: colX + 10 * u, y: y)
            let at = rowStart + 0.45 * Double(i)
            for n in [a, b] { n.alpha = 0; n.zPosition = 12; n.run(.sequence([.wait(forDuration: at), .fadeIn(withDuration: 0.12)])); stage.addChild(n) }
            let dur = 0.35
            b.run(.sequence([.wait(forDuration: at),
                             .customAction(withDuration: dur) { [weak self] node, e in
                                 guard let self, let l = node as? SKLabelNode else { return }
                                 let f = min(1, e / CGFloat(dur))
                                 Theme.set(l, "\(Int((Double(v) * Double(f * f)).rounded()))", size: 28 * self.u, color: Theme.gold)
                             },
                             .run { [weak self] in
                                 guard let self else { return }
                                 Sound.shared.play(i == 1 ? .boom : .tick, volume: i == 1 ? 0.8 : 0.7, pitch: Sound.step(i))
                                 Haptics.hit(0.4 + 0.15 * CGFloat(i))
                                 if i == 1 { FX.burst(in: self.stage, at: b.position + CGPoint(x: 30 * self.u, y: 0), count: 10, radius: 50 * self.u, size: 12 * self.u, z: 13, color: Theme.gold) }
                             },
                             .scale(to: 1.3, duration: 0.06), .scale(to: 1, duration: 0.1)]))
            y -= pitch
        }

        // 5. Gold rain over everything, and the Weaver's warning for the next act.
        let rainAt = rowStart + 0.45 * Double(rows.count) + 0.2
        run(.wait(forDuration: rainAt)) { [weak self] in
            guard let self else { return }
            Sound.shared.play(.coinRain)
            if !quiet, !Director.shared.calm { self.coinRain() }   // decoration: not on a hot phone
        }
        run(.wait(forDuration: rainAt + 2.4)) { Director.shared.snapshot("ready") }   // CI and store shots: the settled screen
        line.position = CGPoint(x: colX, y: lineY)
        line.zPosition = 12; line.alpha = 0
        stage.addChild(line)
        line.run(.sequence([.wait(forDuration: rainAt + 0.5), .fadeIn(withDuration: 0.6)]))
        // The hook for what comes next: the act's best hit counts up to ten times itself, as it will read in the next act.
        if hasHook {
            let from = s.biggestHit, to = s.biggestHit * 10
            let ghost = Theme.label(Loc.t("finale.next", "\(to)"), size: hookS, font: Theme.title, color: Theme.gold, stroke: 4)
            ghost.position = CGPoint(x: colX, y: hookY); ghost.zPosition = 12; ghost.alpha = 0
            // Fitted once at the FINAL number's width (4% spare for wider digits on the way up);
            // the count-up then only swaps the text, so the line can never outgrow its place.
            Theme.fit(ghost, width: area.width * 0.56 * 0.96)
            let k = ghost.xScale
            Theme.set(ghost, Loc.t("finale.next", "\(from)"), size: hookS, font: Theme.title, color: Theme.gold, stroke: 4)
            stage.addChild(ghost)
            ghost.setScale(k * 1.5)
            let steps = 14, countDur = 0.7
            var shown = 0
            ghost.run(.sequence([.wait(forDuration: rainAt + 1.0),
                                 .group([.fadeAlpha(to: 1, duration: 0.3), .scale(to: k, duration: 0.3)]),
                                 .wait(forDuration: 0.3),
                                 .customAction(withDuration: countDur) { node, e in
                                     guard let l = node as? SKLabelNode else { return }
                                     let i = min(steps, Int(Double(e) / countDur * Double(steps)))
                                     guard i > shown else { return }
                                     shown = i
                                     let f = Double(i) / Double(steps)
                                     let v = from + Int((Double(to - from) * f * f).rounded())
                                     Theme.set(l, Loc.t("finale.next", "\(v)"), size: hookS, font: Theme.title, color: Theme.gold, stroke: 4)
                                     if i % 3 == 0 { Sound.shared.play(.tick, volume: 0.5, pitch: Sound.step(i / 3)) }
                                 },
                                 .run { [weak ghost] in
                                     if let ghost { Theme.set(ghost, Loc.t("finale.next", "\(to)"), size: hookS, font: Theme.title, color: Theme.gold, stroke: 4) }
                                     Sound.shared.play(.boom, volume: 0.6, pitch: 1.2); Haptics.hit(1)
                                 },
                                 .scale(to: k * 1.12, duration: 0.08), .scale(to: k, duration: 0.14)]))
        }

        let b = ButtonNode(art: "btn_primary", size: CGSize(width: 200 * u, height: btnH))
        b.setCaption(Loc.t("btn.continue"), size: 17 * u)
        b.position = CGPoint(x: area.maxX - 110 * u, y: btnY)
        b.zPosition = 30; b.alpha = 0
        b.action = { [weak self] in self?.leave() }
        stage.addChild(b); buttons.append(b)
        b.run(.sequence([.wait(forDuration: rainAt + 0.8), .fadeIn(withDuration: 0.25),
                         .run { [weak self] in self?.canLeave = true },
                         .repeatForever(.sequence([.scale(to: 1.05, duration: 0.6), .scale(to: 1, duration: 0.6)]))]))
        // CI screenshots: press Continue by itself after the 7.5 s frame, so the 9 s frame has the Weaver's picture.
        if Director.shared.shot != nil, cleared == 1 {
            run(.sequence([.wait(forDuration: rainAt + 3.8), .run { [weak self] in self?.leave() }]), withKey: "autoLeave")
        }
    }

    /// Thirty painted coins fall from the top with a spin, landing behind the hero.
    private func coinRain() {
        let art = Art.has("particle_coin") ? "particle_coin" : "vfx_coin"
        guard Art.has(art) else { return }
        for i in 0..<30 {
            let c = Art.sprite(art, side: CGFloat.random(in: 16...28) * u)
            c.position = CGPoint(x: CGFloat.random(in: area.minX...area.maxX), y: size.height + 20 * u)
            c.zPosition = 8
            stage.addChild(c)
            let fall = SKAction.moveTo(y: area.minY - 30 * u, duration: Double.random(in: 1.1...1.8))
            fall.timingMode = .easeIn
            c.run(.repeatForever(.sequence([.scaleX(to: 0.2, duration: 0.12), .scaleX(to: 1, duration: 0.12)])))
            c.run(.sequence([.wait(forDuration: Double(i) * 0.04), .group([fall, .rotate(byAngle: .pi, duration: 1.4)]), .removeFromParent()]))
        }
    }

    private func leave() {
        guard canLeave, !locked else { return }
        locked = true
        UserDefaults.standard.set(true, forKey: Self.key(seed: run.seed, act: cleared))
        guard cleared == 1, Art.has("story_act1_weaver_glimpse") else { done(); return }
        glimpse()
    }

    /// Act 1 only, after Continue: the hall falls away and the Weaver is seen for the first time, looking straight at
    /// the player. About two and a half seconds, then the next screen (in the trial, the offer); a tap moves on sooner.
    /// The picture sits on the scene, not on `stage`, so a re-layout cannot take it away while the scene is locked.
    private func glimpse() {
        glimpseUp = true
        let pic = Art.sprite("story_act1_weaver_glimpse", width: size.width)
        let k = max(size.width / max(1, pic.size.width), size.height / max(1, pic.size.height))
        pic.size = CGSize(width: pic.size.width * k, height: pic.size.height * k)
        pic.position = CGPoint(x: size.width / 2, y: size.height / 2)
        pic.zPosition = 500; pic.alpha = 0
        addChild(pic)
        Sound.shared.fadeMusicOut(0.3)
        Sound.shared.play(.bossEnter, volume: 0.7)
        Haptics.hit(0.7)
        Director.shared.keepAwake(3)
        let quiet = UIAccessibility.isReduceMotionEnabled
        if !quiet {
            let push = SKAction.scale(to: 1.06, duration: 2.6); push.timingMode = .easeOut
            pic.run(push)
        }
        pic.run(.sequence([.fadeIn(withDuration: 0.45),
                           .run { Director.shared.snapshot("glimpse") },
                           .wait(forDuration: 0.45),   // an impatient second tap on Continue must not cut the picture
                           .run { [weak self] in self?.glimpseSkippable = true },
                           .wait(forDuration: 1.55),
                           .run { [weak self] in self?.endGlimpse() }]))
    }

    private func endGlimpse() {
        guard !glimpseDone else { return }
        glimpseDone = true
        done()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if glimpseUp {
            if glimpseSkippable { endGlimpse() }
            return
        }
        super.touchesEnded(touches, with: event)
    }
}
