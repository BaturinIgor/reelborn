import SpriteKit
import ReelbornCore

/// The fight: hero on the left, the machine in the middle, enemies on the right.
/// Player: tap a column to hold it, swipe a column to nudge, Respin, then STRIKE.
/// Every result plays out step by step: combos light up, each symbol pays out, the hero strikes,
/// numbers fly, coins fly to the purse, then the enemies answer and the reel spins again.
final class BattleScene: SKScene {
    var safe = UIEdgeInsets.zero
    /// The run's battle. After the battle ends the run clears it, but this scene may still lay out
    /// during the cross-fade, so the last known battle is kept instead of crashing on nil.
    private var lastBattle: Battle?
    private var battle: Battle {
        get {
            if let b = Director.shared.run.battle { lastBattle = b; return b }
            return lastBattle!
        }
        set { if Director.shared.run.battle != nil { Director.shared.run.battle = newValue }; lastBattle = newValue }
    }

    private let stage = SKNode()          // shaken on big hits
    private let hud = SKNode()
    private var bg = SKSpriteNode()
    private var reel: ReelView!
    private var hero: HeroView!
    private var enemyViews: [Int: EnemyView] = [:]
    private var heroBar: BarNode!
    private var blockChip = SKNode()
    private var blockText = OutlinedLabel()
    private var goldText = OutlinedLabel()
    private var goldIcon = SKSpriteNode()
    private var goldPlaque = SKSpriteNode()
    private let luckChip = SKNode()
    private var luckText = OutlinedLabel()
    private var turnRibbon = SKSpriteNode()
    private var respinBadge = SKSpriteNode()
    private var respinBadgeText = OutlinedLabel()
    private var nudgeBadge = SKSpriteNode()
    private var nudgeBadgeText = OutlinedLabel()
    private var turnText = OutlinedLabel()
    private var enrageText = OutlinedLabel()
    private var strikeCaption = OutlinedLabel()
    private var floorY: CGFloat = 0
    private var stageH: CGFloat = 0
    private var preview = SKNode()
    private var strikeButton: ButtonNode!
    private var respinButton: ButtonNode!
    private var respinCount = OutlinedLabel()
    private var nudgeCount = OutlinedLabel()
    private var ultButton: ButtonNode!
    private var ultGlow = SKSpriteNode()
    private let fateText = Theme.label("", size: 14)
    private var countedGold: Int?
    private var pauseButton: ButtonNode?
    private var speedButton: ButtonNode?
    /// Tap-to-finish (1.0.2, R2): a tap during the strike runs the WHOLE scene about 8x faster until the next spin
    /// lands. Nothing is cancelled: the turn's script removes the dead, seats new allies and records the best hit,
    /// and the hero's blow is a separate action, so every action must keep its order and simply finish sooner.
    private var rushing = false
    private var strikeAt: TimeInterval = 0
    private func rush() {
        guard !rushing else { return }
        rushing = true; Sound.shared.rushing = true
        stage.isPaused = false; removeAction(forKey: "hitstop")
        stage.speed = 1
        speed = 8
    }
    private func endRush() {
        strikeAt = 0
        guard rushing else { return }
        rushing = false; Sound.shared.rushing = false
        speed = CGFloat(Prefs.speed)
    }
    private var pauseLayer: SKNode?
    private var tipBox: SKNode?
    private var fateFrame = SKSpriteNode()
    private var fateFill = SKSpriteNode()
    private var fateMask = SKSpriteNode()
    private var hintBox = SKNode()
    private var shownLesson: String?
    private var lesson: Lesson?
    private var intentTipShown = false
    private var ultName = OutlinedLabel()
    private var ultReadyText = OutlinedLabel()
    private var ultWasReady = false

    private var u: CGFloat = 1
    private var area = CGRect.zero
    /// While anything plays the battle runs at 60 fps; 1.5 s after it goes quiet it drops to 30 (idle units only
    /// breathe), which keeps the phone cool between turns.
    private var busy = false { didSet { busy ? wake() : settle() } }
    private func wake() {
        removeAction(forKey: "fpsIdle")
        if view?.preferredFramesPerSecond != 60 { view?.preferredFramesPerSecond = 60 }
    }
    private func settle() {
        removeAction(forKey: "fpsIdle")
        run(.sequence([.wait(forDuration: 1.5), .run { [weak self] in
            guard let self, !self.busy else { return }
            self.view?.preferredFramesPerSecond = 30
        }]), withKey: "fpsIdle")
    }
    private var ended = false
    private var built = false
    private var shownHP = 0
    private var shownBlock = 0
    private var shownGold = 0
    private var shownFate = 0
    private var lastFateShown = -1
    private var lastBlockShown = -1
    private var touchStart: CGPoint?
    private var touchColumn: Int?

    // MARK: Setup

    override func didMove(to view: SKView) {
        // Battle speed (×1 / ×1.5 / ×2, pause dialog): every action of the scene runs at it.
        speed = CGFloat(Prefs.speed)
        backgroundColor = .black
        addChild(stage)
        stage.addChild(hud)
        hud.zPosition = 100
        preloadArt()
        layout()
        if let shot = Director.shared.shot { runShot(shot) } else { openingSpin() }
    }

    /// The first hand is dealt by the machine too: every reel spins in, not a static board.
    private func openingSpin() {
        guard battle.phase == .player, battle.turn <= 1, battle.held.isEmpty else { return }
        busy = true
        refreshControls()
        run(.wait(forDuration: 0.35)) { [weak self] in
            guard let self else { return }
            self.reel.spin(columns: Array(0..<self.battle.reel.cols), to: self.battle.reel, fillers: self.fillers(),
                           fast: true, tease: self.worthTease(self.battle.preview)) { [weak self] in
                guard let self else { return }
                self.busy = false
                self.refreshControls()
                self.celebratePreview()
            }
        }
    }

    private func preloadArt() {
        var names = ["machine_border", "machine_slot", "hold_lock", "spin_button_ready", "spin_button_idle", "btn_primary",
                     "btn_disabled", "hpbar_frame", "hpbar_fill", "vfx_coin", "vfx_spark", "vfx_ember", "vfx_rays",
                     "tile_highlight", "ult_meter_frame", "ult_meter_fill", "banner_victory", "banner_defeat"]
        for v in ["vfx_slash", "vfx_fire_explosion", "vfx_lightning", "vfx_heal", "vfx_enemy_death", "vfx_ult_knight", "vfx_shield", "vfx_combo_line",
                  "vfx_mega_combo", "vfx_hit_spark", "vfx_bomb_explosion", "vfx_curse", "vfx_luck", "vfx_evolve"] {
            for i in 1...5 { names.append("\(v)_\(i)") }
        }
        names += battle.bag.map { Catalog.symbol($0.defID).art }
        names += ["combo_banner", "intent_bubble", "intent_attack", "intent_defend", "intent_buff", "intent_debuff", "icon_heal",
                  "icon_summon", "icon_hex", "status_poison", "status_burn", "status_weak", "status_strength", "sym_clover",
                  "chip_preview", "count_badge", "tooltip_scroll", "hpbar_enemy_frame", "hpbar_fill_red", "plaque_gold",
                  "vfx_star", "vfx_ring"]
        Sound.shared.warmLoop()
        // Hero poses decode before the first hit/ultimate, so the swap never hitches mid-animation.
        let ha = battle.heroDef.art
        for m in ["master", "windup", "attack", "hurt", "victory", "ultimate"] { names += ["\(ha)_\(m)", "hero_\(ha)_\(m)"] }
        names += (1...5).map { "vfx_ult_\(ha)_\($0)" }
        names += battle.enemies.flatMap { [$0.def.art, $0.def.art + "_attack"] }
        // Big-moment effects decode now in the background, never on the main thread at the moment they play.
        for fb in ["vfx_combo_line", "vfx_enemy_death", "vfx_evolve", "vfx_fire_explosion", "vfx_heal", "vfx_hit_spark",
                   "vfx_mega_combo", "vfx_mega_impact", "vfx_shield", "vfx_slash", "vfx_summon", "vfx_thread_snap", "vfx_luck", "vfx_curse"] {
            names += (1...6).map { "\(fb)_\($0)" }
        }
        names += ["badge_record", "plaque_tally", "plaque_turn", "vfx_coin", "vfx_rays", "vfx_spark", "ui_pointer",
                  "particle_ember", "particle_star", "particle_smoke", "particle_rune", "particle_mote", "particle_coin"]
        names += battle.allies.flatMap { [$0.art, $0.id.art, $0.id.art + "_attack"] }
        // What the first frame shows is decoded now; effects, poses and attack frames decode in the background.
        let now = Set(names.prefix(18)).union(battle.bag.map { Catalog.symbol($0.defID).art }).union(battle.enemies.map(\.def.art))
            .union(["\(ha)_master", "hero_\(ha)_master"])
        Art.preload(Array(now))
        Art.warm(names.filter { !now.contains($0) })
    }

    /// Builds (or rebuilds after a size change) every node from the current battle state.
    func layout() {
        guard size.width > 10 else { return }
        stage.removeAllChildren()
        hud.removeAllChildren()
        stage.addChild(hud)
        enemyViews = [:]
        blockPops = [:]; blockPopTotals = [:]

        let l = max(safe.left, 12), r = max(safe.right, 12)
        area = CGRect(x: l, y: max(safe.bottom, 6), width: size.width - l - r, height: size.height - max(safe.bottom, 6) - max(safe.top, 6))
        u = min(area.height / 390, area.width / 760)

        // Background (aspect fill).
        let act = Director.shared.run.act
        bg = SKSpriteNode(texture: Art.first(["bg_act\(act)_battle", "bg_act1_battle"]))
        if let t = bg.texture {
            // 4% overscan: the stage shakes on big hits, and the edge of the painting must never show.
            let k = max(size.width / t.size().width, size.height / t.size().height) * 1.04
            bg.size = CGSize(width: t.size().width * k, height: t.size().height * k)
        }
        bg.position = CGPoint(x: size.width / 2, y: size.height / 2)
        bg.zPosition = -100
        stage.addChild(bg)

        // Layout follows the style anchor: the fight stands across the top, the machine sits
        // at the bottom centre, the strike dial on its right, ultimate and fate on its left.
        let topH = 50 * u   // Igor: bigger HUD (HP, gold, pause)
        let b = battle
        let box = CGSize(width: area.width * 0.5, height: area.height * 0.5)
        let cw = ReelView.cellWidth(cols: b.reel.cols, rows: b.reel.rows, fitting: box)
        reel = ReelView(cols: b.reel.cols, rows: b.reel.rows, cellWidth: cw)
        let fs = reel.frameSize
        reel.position = CGPoint(x: area.midX, y: area.minY + fs.height / 2 + 2 * u)
        reel.zPosition = 10
        stage.addChild(reel)
        reel.show(b.reel)
        reel.setHeld(b.held, animated: false)
        reel.setSilenced(b.preview.silenced); refreshLive()
        let reelTop = reel.position.y + fs.height / 2
        floorY = reelTop + 4 * u
        stageH = area.maxY - topH - floorY

        // Hero: left part of the stage.
        // Room above the head for "Blocked N" and the shield number, clear of the top bar.
        let heroH = min(stageH - 40 * u, area.width * 0.2)
        hero = HeroView(hero: b.heroDef, height: heroH)
        hero.position = CGPoint(x: area.minX + area.width * 0.24, y: floorY)
        hero.zPosition = 20
        stage.addChild(hero)
        refreshSquad()
        // The ambient motes are decoration: none while the phone is hot, in Low Power Mode or with Reduce Motion.
        if !Director.shared.calm { FX.motes(in: stage, rect: CGRect(x: area.minX, y: floorY, width: area.width, height: stageH), count: 8, z: -5) }

        // Enemies.
        layoutEnemies(animated: false)

        // Left of the machine: fate meter and ultimate button.
        let leftW = reel.position.x - fs.width / 2 - area.minX
        fateFrame = Art.sprite("ult_meter_frame", height: min(fs.height * 0.92, 170 * u))
        fateFrame.position = CGPoint(x: area.minX + fateFrame.size.width / 2 + 4 * u, y: area.minY + fateFrame.size.height / 2 + 4 * u)
        fateFrame.zPosition = 31
        hud.addChild(fateFrame)
        // The glass tube of the frame art is opaque (x 64-124, y 156-536 of 192x600 px), so the fill is drawn
        // above the frame, sized to the tube, in a brighter violet.
        let fw = fateFrame.size.width, fh = fateFrame.size.height
        let tubeW = fw * 60 / 192, tubeH = fh * 380 / 600
        let tubeC = CGPoint(x: fateFrame.position.x + fw * (94.0 / 192 - 0.5), y: fateFrame.position.y + fh * (0.5 - 346.0 / 600))
        fateFill = Art.sprite("ult_meter_fill", height: tubeH)
        fateFill.size = CGSize(width: tubeW, height: tubeH)
        fateFill.color = Theme.fate; fateFill.colorBlendFactor = 0.45
        let crop = SKCropNode()
        fateMask = SKSpriteNode(color: .white, size: CGSize(width: tubeW * 1.3, height: tubeH))
        fateMask.anchorPoint = CGPoint(x: 0.5, y: 0)
        fateMask.position = CGPoint(x: 0, y: -tubeH / 2)
        crop.maskNode = fateMask
        crop.addChild(fateFill)
        crop.position = tubeC
        crop.zPosition = 32
        hud.addChild(crop)
        // The meter says what it is and how full it is (players missed it without a label).
        fateText.position = CGPoint(x: fateFrame.position.x, y: fateFrame.position.y + fateFrame.size.height / 2 + 12 * u)
        fateText.zPosition = 33
        hud.addChild(fateText)

        let ultRoomX = fateFrame.position.x + fateFrame.size.width / 2
        let ultSide = max(48 * u, min(leftW - (ultRoomX - area.minX) - 10 * u, 92 * u, fs.height * 0.55))
        ultGlow = Art.sprite("vfx_rays", side: ultSide * 2.4)
        ultGlow.blendMode = .add
        ultGlow.alpha = 0
        ultGlow.zPosition = 39
        ultButton = ButtonNode(art: Art.has("ult_button_\(b.heroDef.art)") ? "ult_button_\(b.heroDef.art)" : "ult_button_knight", size: CGSize(width: ultSide, height: ultSide))
        ultButton.position = CGPoint(x: (ultRoomX + reel.position.x - fs.width / 2) / 2, y: area.minY + ultSide / 2 + 10 * u)
        ultButton.zPosition = 40
        ultGlow.position = ultButton.position
        ultButton.action = { [weak self] in self?.tapUltimate() }
        hud.addChild(ultGlow)
        hud.addChild(ultButton)
        // The ultimate says its name, and "Ready!" on the disc when Fate is full.
        let ultRoomW = max(60 * u, reel.position.x - fs.width / 2 - ultRoomX - 4 * u)
        ultName = Theme.label(Loc.t("ult.\(b.heroDef.id.rawValue)"), size: 13 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        ultName.position = CGPoint(x: ultButton.position.x, y: ultButton.position.y + ultSide / 2 + 10 * u)
        ultName.zPosition = 41
        Theme.fit(ultName, width: ultRoomW)
        hud.addChild(ultName)
        ultReadyText = Theme.label(Loc.t("ult.ready"), size: 15 * u, font: Theme.title, color: Theme.gold, stroke: 4)
        ultReadyText.position = CGPoint(x: ultButton.position.x, y: ultButton.position.y - ultSide * 0.32)
        ultReadyText.zPosition = 42
        Theme.fit(ultReadyText, width: max(ultSide * 1.1, 50 * u))
        hud.addChild(ultReadyText)

        // Top bar: HP + block, turn, preview, gold.
        let barY = area.maxY - topH / 2
        let top = TopBarNode(width: size.width + 12 * u, height: topH * 1.12)
        top.position = CGPoint(x: size.width / 2, y: barY + topH * 0.04)
        top.zPosition = -1
        hud.addChild(top)
        buildPauseButton(y: barY - topH / 2 - 30 * u)
        heroBar = BarNode(width: min(topH * 0.98 * 1851 / 418, area.width * 0.27), tint: nil, style: .hero)
        heroBar.position = CGPoint(x: area.minX + heroBar.calculateAccumulatedFrame().width / 2 + 2 * u, y: barY)
        hud.addChild(heroBar)
        blockChip = SKNode()
        let bIcon = Art.sprite("status_block", side: 36 * u)
        blockChip.addChild(bIcon)
        blockText = Theme.label("0", size: 15 * u, color: Theme.block, stroke: 3)
        blockText.position = CGPoint(x: 0, y: -1 * u)
        blockChip.addChild(blockText)
        blockChip.position = CGPoint(x: heroBar.position.x + heroBar.calculateAccumulatedFrame().width / 2 + 18 * u, y: heroBar.position.y)
        hud.addChild(blockChip)

        if Art.has("plaque_gold") {
            let gh = topH * 0.86
            goldPlaque = Art.sprite("plaque_gold", height: gh)
            goldPlaque.position = CGPoint(x: area.maxX - goldPlaque.size.width / 2 - 2 * u, y: barY)
            hud.addChild(goldPlaque)
            goldIcon = Art.sprite("vfx_coin", side: gh * 0.62)
            goldIcon.alpha = 0.01   // the plaque already shows the coin; this one only pulses
            goldIcon.position = CGPoint(x: goldPlaque.frame.minX + goldPlaque.size.width * 0.12, y: barY)
            goldText = Theme.label("0", size: gh * 0.5, color: Theme.gold, stroke: 3.5)
            goldText.position = CGPoint(x: goldPlaque.frame.minX + goldPlaque.size.width * 0.6, y: barY)
        } else {
            goldIcon = Art.sprite("vfx_coin", side: 26 * u)
            goldText = Theme.label("0", size: 20 * u, color: Theme.gold, stroke: 3.5)
            goldText.horizontalAlignmentMode = .right
            goldText.position = CGPoint(x: area.maxX - 4 * u, y: barY)
        }
        hud.addChild(goldText)
        hud.addChild(goldIcon)
        // Luck: a clover and its number left of the gold (hidden at 0).
        let lh = topH * 0.62
        luckChip.removeAllChildren()
        let clover = Art.sprite("sym_clover", side: lh)
        clover.position = CGPoint(x: -lh * 0.45, y: 0)
        luckChip.addChild(clover)
        luckText = Theme.label("0", size: lh * 0.62, color: Theme.heal, stroke: 3.5)
        luckText.position = CGPoint(x: lh * 0.35, y: 0)
        luckChip.addChild(luckText)
        let goldLeft = Art.has("plaque_gold") ? goldPlaque.frame.minX : goldText.position.x - 70 * u
        luckChip.position = CGPoint(x: goldLeft - lh * 0.9, y: barY)
        luckChip.zPosition = 41
        hud.addChild(luckChip)
        turnText = Theme.label("", size: 15 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        turnText.position = CGPoint(x: blockChip.position.x + 76 * u, y: barY)
        blockChip.zPosition = 41   // never under the Turn ribbon (R10: chip half hidden in every fight)
        if Art.has("plaque_turn") {
            turnRibbon = Art.sprite("plaque_turn", height: topH * 0.95)
            // The ribbon starts right of the block chip, never over it.
            turnText.position.x = blockChip.position.x + 22 * u + turnRibbon.size.width / 2
            turnRibbon.position = CGPoint(x: turnText.position.x, y: barY - 1 * u)
            hud.addChild(turnRibbon)
        }
        hud.addChild(turnText)
        enrageText = Theme.label("", size: max(Theme.minText, 13 * u), font: Theme.title, color: Theme.damage, stroke: 3)
        enrageText.position = CGPoint(x: turnText.position.x, y: barY - topH * 0.62 - 8 * u)
        enrageText.zPosition = 42
        hud.addChild(enrageText)

        preview = SKNode()
        preview.position = CGPoint(x: reel.position.x, y: area.maxY - topH / 2)
        hud.addChild(preview)

        // Right of the machine: the big strike dial, respin above it.
        let rightMinX = reel.position.x + fs.width / 2
        let rightW = area.maxX - rightMinX
        let dialSide = max(60 * u, min(rightW - 16 * u, fs.height * 0.62, 120 * u))
        let rx = rightMinX + rightW / 2
        strikeButton = ButtonNode(art: "spin_button_ready", disabledArt: "spin_button_idle", size: CGSize(width: dialSide, height: dialSide))
        strikeButton.position = CGPoint(x: rx, y: area.minY + dialSide / 2 + 20 * u)
        strikeButton.zPosition = 40
        strikeButton.action = { [weak self] in self?.tapStrike() }
        hud.addChild(strikeButton)
        strikeCaption = Theme.label(Loc.t("strike"), size: 17 * u, font: Theme.title, color: Theme.gold, stroke: 3.5)
        strikeCaption.position = CGPoint(x: rx, y: area.minY + 10 * u)
        Theme.fit(strikeCaption, width: rightW - 8 * u)
        strikeCaption.zPosition = 41
        hud.addChild(strikeCaption)

        let respinW = min(rightW - 18 * u, 140 * u)
        let fancyRespin = Art.has("btn_respin")
        respinButton = ButtonNode(art: fancyRespin ? "btn_respin" : "btn_secondary",
                                  size: CGSize(width: respinW, height: fancyRespin ? respinW * 488 / 1527 : 34 * u))
        respinButton.position = CGPoint(x: rx, y: strikeButton.position.y + dialSide / 2 + 26 * u)
        respinButton.zPosition = 40
        respinButton.action = { [weak self] in self?.tapRespin() }
        hud.addChild(respinButton)
        respinCount = Theme.label("", size: 14 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        respinCount.position = respinButton.position + CGPoint(x: fancyRespin ? respinW * 0.1 : 0, y: 0)
        respinCount.zPosition = 41
        hud.addChild(respinCount)
        if Art.has("count_badge") {
            let bs = 24 * u
            respinBadge = Art.sprite("count_badge", side: bs)
            respinBadge.position = respinButton.position + CGPoint(x: respinW / 2 - bs * 0.2, y: respinButton.size.height / 2 - bs * 0.15)
            respinBadge.zPosition = 42
            hud.addChild(respinBadge)
            respinBadgeText = Theme.label("", size: 13 * u, color: .white, stroke: 2.5)
            respinBadgeText.verticalAlignmentMode = .center
            respinBadgeText.position = respinBadge.position
            respinBadgeText.zPosition = 43
            hud.addChild(respinBadgeText)
            nudgeBadge = Art.sprite("count_badge", side: bs)
            nudgeBadge.zPosition = 42
            hud.addChild(nudgeBadge)
            nudgeBadgeText = Theme.label("", size: 13 * u, color: .white, stroke: 2.5)
            nudgeBadgeText.verticalAlignmentMode = .center
            nudgeBadgeText.zPosition = 43
            hud.addChild(nudgeBadgeText)
        }

        // Nudge belongs to the reels: its label sits on the machine's bottom border, right of the centre gem.
        let bottomBorder = reel.window.minY + fs.height / 2
        nudgeCount = Theme.label("", size: 13 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        nudgeCount.position = CGPoint(x: reel.position.x + fs.width * 0.26, y: reel.position.y - fs.height / 2 + bottomBorder * 0.5)
        nudgeCount.zPosition = 42
        hud.addChild(nudgeCount)
        // Lessons: a dark scroll in the machine's top border (it grows upwards for a second line),
        // never over the fighters.
        hintBox = SKNode()
        hintBox.position = CGPoint(x: reel.position.x, y: reel.position.y + reel.window.maxY)
        hintBox.zPosition = 44
        hintBox.isHidden = true
        hud.addChild(hintBox)
        shownLesson = nil

        buildTallyNodes()
        shownHP = b.hp; shownBlock = b.block; shownGold = Director.shared.run.gold + b.goldGained; shownFate = b.fate
        // Shown in the CI "boss" shot too, so reviewers see the entrance. The flag is up before the first HUD refresh:
        // raised after it, a lesson and its intent tip opened under the boss's banner (R11, boss/02).
        let bossIntro = !built && battle.turn <= 1 && (Director.shared.shot == nil || Director.shared.shot == "boss" || Director.shared.shot == "boss2")
            && battle.enemies.contains(where: { $0.def.tier == .boss })
        if bossIntro { entrance = true }
        refreshHUD(animated: false)
        if bossIntro {
            run(.sequence([.wait(forDuration: 0.5), .run { [weak self] in self?.announceBoss() }]), withKey: "bossStart")
        }
        built = true
    }

    /// Enemies stand right of 42% of the width, or right of the squad when it is wider (playtest 3: fighters
    /// ran into the first enemy and its HP bar).
    static let enemyZoneStart: CGFloat = 0.42
    private var enemyZoneMinX: CGFloat {
        let m = battle.allies.count
        var x = area.minX + area.width * Self.enemyZoneStart
        var cap: CGFloat = 0.58
        if m > 0 {
            let h = hero.height * 0.62, step = h * 0.62
            let cols = CGFloat((m + 1) / 2)   // front rank only: the back rank stands left of the hero (squadSlot)
            let squadEnd = squadFrontX + (cols - 1) * step + h * 0.35
            x = max(x, squadEnd + 10 * u)
            // A full front rank beside a wide hero (the knight on iPad) ends at about 61% of the width.
            cap = 0.62
        }
        return min(x, area.minX + area.width * cap)
    }

    private func layoutEnemies(animated: Bool) {
        let b = battle
        let zoneMinX = enemyZoneMinX
        let zone = CGRect(x: zoneMinX, y: floorY, width: area.maxX - zoneMinX - 6 * u, height: stageH)
        let alive = b.enemies.filter { $0.isAlive || enemyViews[$0.id] != nil }
        let n = max(1, alive.count)
        for (i, e) in alive.enumerated() {
            // The Bellringer is hunched and wide (his bell hangs at his side): at the bosses' 1.3 he stood no taller than the knight.
            let tierK: CGFloat = e.def.id == "boss_grave_bellringer" ? 1.45 : e.def.tier == .boss ? 1.3 : e.def.tier == .elite ? 1.12 : 1
            // HP bar + intent sit about 62u above the head; keep them under the top bar (odd ones stand 6u higher).
            // Bosses get 28u more headroom: their bar sits over the crown (EnemyView), so they tower over the hero.
            let cap = e.def.tier == .boss ? stageH - 10 * u : stageH - 78 * u
            let h = min(min(stageH * 0.8, zone.width / CGFloat(n) * 1.1) * tierK * (n == 1 ? 1.1 : 1), cap)
            let view = enemyViews[e.id] ?? {
                let v = EnemyView(state: e, height: h, unit: u)
                v.zPosition = 20 + CGFloat(i)
                stage.addChild(v)
                enemyViews[e.id] = v
                v.onMilestone = { [weak self, weak v] m in
                    guard let self, let v else { return }
                    // A boss breaking: crack flash, a short freeze, a sting, and the share left in big type.
                    FX.bloom("vfx_hit_spark_2", in: self.stage, at: v.hitPoint, side: v.height * 1.4, z: v.zPosition + 1, duration: 0.5, peak: 0.9)
                    FX.shake(self.stage, strength: 6 * self.u, duration: 0.3)
                    Haptics.hit(0.8); Sound.shared.play(.phase, volume: 0.7, pitch: m == 25 ? 1.2 : 1)
                    self.hitStop(0.08)
                    FX.shout("\(m)%", in: self, at: CGPoint(x: v.position.x, y: v.position.y + v.height * 0.5),
                             size: 34 * self.u, color: m == 25 ? Theme.damage : Theme.gold, hold: 0.4, maxWidth: 160 * self.u)
                }
                if animated { v.alpha = 0; v.run(.fadeIn(withDuration: 0.3)) }
                return v
            }()
            let slot = zone.width / CGFloat(n)
            var x = zone.minX + slot * (CGFloat(i) + 0.5)
            let y = floorY + (i % 2 == 1 ? 6 * u : 0)
            // A boss's info block stands at its left; never let it reach over the squad. A lone boss steps right
            // first (as far as the screen lets him), so the block is not pushed onto his own face and chest
            // (R12: «81100/81100» across the Bishop on iPad and SE); only what is left moves the block.
            var infoDX: CGFloat = 0
            if e.def.tier == .boss {
                let need = max(0, zoneMinX - (x + view.infoLeftBase))
                if n == 1, need > 0 {
                    // The boss gets smaller about his right edge until the block fits at his left (not under 72%).
                    let half = view.body.size.width * 0.5
                    let k = max(0.72, min(1, (zoneMinX - x - half) / min(-1, view.infoLeftBase - half)))
                    view.setScale(k)
                    x += (1 - k) * half
                    infoDX = max(0, zoneMinX - (x + view.infoLeftBase * k)) / k
                } else {
                    if n == 1 { view.setScale(1) }
                    infoDX = need
                }
            }
            if animated { view.run(.move(to: CGPoint(x: x, y: y), duration: 0.25)) } else { view.position = CGPoint(x: x, y: y) }
            if e.def.tier == .boss { view.shiftInfo(to: infoDX) }
            view.zPosition = 20 + (i % 2 == 1 ? 0 : 2) + CGFloat(i) * 0.1
        }
        for (id, v) in enemyViews { v.setTargeted(id == b.target && b.enemies.first { $0.id == id }?.isAlive == true) }
    }

    // MARK: HUD

    private func refreshHUD(animated: Bool) {
        let b = battle
        heroBar.set(shownHP, max: b.maxHP, animated: animated)
        blockChip.isHidden = shownBlock <= 0
        luckChip.isHidden = b.luck <= 0
        Theme.set(luckText, "\(b.luck)", size: luckText.fontSize, color: Theme.heal, stroke: 3.5)
        Theme.set(blockText, "\(shownBlock)", size: 15 * u, color: .white, stroke: 3)
        if goldPlaque.parent != nil {
            let from = countedGold ?? shownGold, to = shownGold
            countedGold = to
            let sizeG = goldPlaque.size.height * 0.5, maxW = goldPlaque.size.width * 0.6
            func show(_ v: Int) {
                Theme.set(goldText, "\(v)", size: sizeG, color: Theme.gold, stroke: 3.5)
                goldText.verticalAlignmentMode = .center
                Theme.fit(goldText, width: maxW)
            }
            goldText.removeAction(forKey: "count")
            if animated && from != to {
                // Gold counts up (or down) with ticks instead of jumping.
                let steps = min(12, abs(to - from))
                var acts: [SKAction] = []
                for i in 1...steps {
                    let v = from + (to - from) * i / steps
                    acts.append(.run { show(v); if i % 3 == 0 { Sound.shared.play(.tick, volume: 0.35, pitch: 1 + Float(i) * 0.02) } })
                    acts.append(.wait(forDuration: 0.035))
                }
                goldText.run(.sequence(acts), withKey: "count")
                goldText.run(.sequence([.scale(to: 1.2, duration: 0.08), .wait(forDuration: Double(steps) * 0.035), .scale(to: 1, duration: 0.12)]))
            } else { show(to) }
        } else {
            Theme.set(goldText, "\(shownGold)", size: 20 * u, color: Theme.gold, stroke: 3.5)
            goldText.horizontalAlignmentMode = .right
            goldIcon.position = CGPoint(x: goldText.position.x - goldText.frame.width - 16 * u, y: goldText.position.y)
        }
        Theme.set(turnText, Loc.t("turn", b.turn), size: 15 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        turnText.verticalAlignmentMode = .center
        if turnRibbon.parent != nil { Theme.fit(turnText, width: turnRibbon.size.width * 0.5) }
        // Fight cap: a warning two turns ahead, then a pulsing «Rage ×1.4» while enemies hit harder each turn.
        let left = b.enrageTurn - b.turn
        let rageText = b.enrage > 1 ? Loc.t("rage.on", String(format: "%.1f", b.enrage)) : (left >= 1 && left <= 2 ? Loc.t("rage.soon", left) : "")
        Theme.set(enrageText, rageText, size: max(Theme.minText, 13 * u), font: Theme.title, color: Theme.damage, stroke: 3)
        Theme.fit(enrageText, width: 150 * u)
        if b.enrage > 1, enrageText.action(forKey: "rage") == nil {
            let k = enrageText.xScale
            enrageText.run(.repeatForever(.sequence([.scale(to: k * 1.12, duration: 0.4), .scale(to: k, duration: 0.4)])), withKey: "rage")
            if animated { Sound.shared.play(.boom, volume: 0.6); Haptics.hit(0.5) }
        } else if b.enrage <= 1 { enrageText.removeAction(forKey: "rage") }
        Theme.set(fateText, "\(Loc.t("fate")) \(shownFate)", size: 13 * u, font: Theme.title, color: Theme.fate, stroke: 3)
        fateText.verticalAlignmentMode = .center
        Theme.fit(fateText, width: max(fateFrame.size.width * 2.2, 70 * u))
        let k = CGFloat(shownFate) / CGFloat(Battle.fateMax)
        // Counters hop when they change, so every gain is felt (gold already counts up with its own pop).
        if animated, lastFateShown >= 0, lastFateShown != shownFate, !UIAccessibility.isReduceMotionEnabled {
            for n in [fateText, fateFrame] as [SKNode] {
                n.removeAction(forKey: "hop")
                n.run(.sequence([.scale(to: 1.18, duration: 0.07), .scale(to: 1, duration: 0.14)]), withKey: "hop")
            }
        }
        lastFateShown = shownFate
        if animated, lastBlockShown >= 0, lastBlockShown != shownBlock, shownBlock > 0 {
            blockChip.removeAction(forKey: "hop")
            blockChip.run(.sequence([.scale(to: 1.2, duration: 0.07), .scale(to: 1, duration: 0.14)]), withKey: "hop")
        }
        lastBlockShown = shownBlock
        fateMask.removeAllActions()
        if animated { fateMask.run(.scaleY(to: max(0.001, k), duration: 0.35)) } else { fateMask.yScale = max(0.001, k) }
        refreshControls()
    }

    /// Only the gold number (coins land up to 14 times: a full HUD refresh per coin was a lag spike).
    private func refreshGold() {
        countedGold = shownGold
        if goldPlaque.parent != nil {
            goldText.removeAction(forKey: "count")
            Theme.set(goldText, "\(shownGold)", size: goldPlaque.size.height * 0.42, color: Theme.gold, stroke: 3.5)
            goldText.verticalAlignmentMode = .center
            Theme.fit(goldText, width: goldPlaque.size.width * 0.6)
        } else {
            Theme.set(goldText, "\(shownGold)", size: 20 * u, color: Theme.gold, stroke: 3.5)
        }
    }

    private func refreshControls() {
        let b = battle
        let canAct = self.canAct
        strikeButton.isEnabled = canAct
        strikeCaption.alpha = canAct ? 1 : 0.55
        respinButton.isEnabled = canAct && b.respinsLeft > 0
        let badges = respinBadge.parent != nil
        Theme.set(respinCount, badges ? Loc.t("respin") : "\(Loc.t("respin")) ×\(b.respinsLeft)", size: 14 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        respinCount.verticalAlignmentMode = .center
        Theme.fit(respinCount, width: respinButton.size.width * (badges ? 0.6 : 0.84))
        if badges {
            Theme.set(respinBadgeText, "\(b.respinsLeft)", size: 13 * u, color: .white, stroke: 2.5)
            respinBadgeText.verticalAlignmentMode = .center
            respinBadge.alpha = b.respinsLeft > 0 ? 1 : 0.5
            nudgeBadge.isHidden = b.nudgesLeft <= 0; nudgeBadgeText.isHidden = nudgeBadge.isHidden
            Theme.set(nudgeBadgeText, "\(b.nudgesLeft)", size: 13 * u, color: .white, stroke: 2.5)
            nudgeBadgeText.verticalAlignmentMode = .center
        }
        respinCount.alpha = b.respinsLeft > 0 ? 1 : 0.5
        if nudgeBadge.parent != nil {
            Theme.set(nudgeCount, b.nudgesLeft > 0 ? Loc.t("nudge") : "", size: 14 * u, font: Theme.title, color: Theme.cream, stroke: 3)
            nudgeCount.verticalAlignmentMode = .center
            nudgeBadge.position = CGPoint(x: nudgeCount.position.x + nudgeCount.frame.width / 2 + 16 * u, y: nudgeCount.position.y)
            nudgeBadgeText.position = nudgeBadge.position
        } else {
            Theme.set(nudgeCount, b.nudgesLeft > 0 ? "\(Loc.t("nudge")) ×\(b.nudgesLeft)" : "", size: 13 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        }
        // Guided first run: lessons come when they matter and carry over to the next fights until learnt.
        if canAct && !entrance { lesson = pickLesson() }
        showLesson(canAct && !entrance ? lesson : nil)   // never over the reel while the boss makes its entrance
        strikeButton.removeAction(forKey: "ready")
        strikeButton.setScale(1)
        if canAct {
            // The dial breathes when it is the player's move.
            strikeButton.run(.repeatForever(.sequence([.scale(to: 1.05, duration: 0.7), .scale(to: 1, duration: 0.7)])), withKey: "ready")
        }
        ultButton.isEnabled = canAct && b.ultReady
        let ultOn = b.ultReady && !ended
        ultName.fontColor = ultOn ? Theme.gold : Theme.cream
        ultName.alpha = ultOn ? 1 : 0.7
        ultReadyText.isHidden = !ultOn
        ultButton.removeAction(forKey: "ready")
        ultReadyText.removeAction(forKey: "pulse")
        if ultOn && canAct {
            ultButton.run(.repeatForever(.sequence([.scale(to: 1.08, duration: 0.5), .scale(to: 1, duration: 0.5)])), withKey: "ready")
            ultReadyText.run(.repeatForever(.sequence([.fadeAlpha(to: 0.6, duration: 0.5), .fadeAlpha(to: 1, duration: 0.5)])), withKey: "pulse")
        } else { ultButton.setScale(1); ultReadyText.alpha = 1 }
        ultGlow.removeAllActions()
        if b.ultReady && !ended && !ultWasReady { Sound.shared.play(.fateFull, volume: 0.8); Haptics.hit(0.5) }
        // In a rushed turn the cue is dropped with the other chimes: it is owed until the rush ends (R16).
        ultWasReady = b.ultReady && !ended && !rushing
        if b.ultReady && !ended {
            ultGlow.run(.repeatForever(.group([.rotate(byAngle: .pi, duration: 6),
                                               .sequence([.fadeAlpha(to: 0.9, duration: 0.7), .fadeAlpha(to: 0.5, duration: 0.7)])])))
        } else { ultGlow.alpha = 0 }
        for (id, v) in enemyViews { v.setTargeted(id == b.target && b.enemies.first { $0.id == id }?.isAlive == true) }
        refreshPreview()
    }

    /// Live "what this spin will do" chips above the machine.
    private func refreshPreview() {
        preview.removeAllChildren()
        guard !busy, battle.phase == .player else { return }
        let t = battle.preview.total
        let k = battle.numberScale
        var chips: [(String, String, UIColor)] = []
        if t.damage > 0 { chips.append(("intent_attack", "\(t.damage * k)", Theme.damage)) }
        if t.aoe > 0 { chips.append(("vfx_fire_explosion_3", "\(t.aoe * k)", Theme.burn)) }
        if t.block > 0 { chips.append(("status_block", "\(t.block)", Theme.block)) }
        if t.heal > 0 { chips.append(("icon_heal", "\(t.heal)", Theme.heal)) }
        if t.poison > 0 { chips.append(("status_poison", "\(t.poison * k)", Theme.poison)) }
        if t.burn > 0 { chips.append(("status_burn", "\(t.burn * k)", Theme.burn)) }
        if t.gold > 0 { chips.append(("vfx_coin", "\(t.gold)", Theme.gold)) }
        if t.selfDamage > 0 { chips.append(("intent_debuff", "-\(t.selfDamage)", Theme.damage)) }
        let fancy = Art.has("chip_preview")
        // Keep the chip row clear of the turn plaque (14u of air) and of the gold plaque on the right.
        let leftEdge = (turnRibbon.parent != nil ? max(turnRibbon.frame.maxX, turnText.frame.maxX) : turnText.frame.maxX) + 14 * u
        var rightEdge = (goldPlaque.parent != nil ? goldPlaque.frame.minX : goldText.frame.minX - 30 * u) - 10 * u
        // The clover (luck) chip sits left of the gold: the row used to run under it (playtest 3).
        if !luckChip.isHidden, luckChip.parent != nil { rightEdge = min(rightEdge, luckChip.calculateAccumulatedFrame().minX - 10 * u) }
        // Too many for the room: keep the most important (damage first), never squeeze under 44u each.
        while chips.count > 1 && CGFloat(chips.count) * 44 * u > rightEdge - leftEdge { chips.removeLast() }
        let w = min(fancy ? 74 * u : 62 * u, max(44 * u, (rightEdge - leftEdge) / CGFloat(max(1, chips.count))))
        let halfRow = CGFloat(chips.count) * w / 2
        preview.position.x = min(max(reel.position.x, leftEdge + halfRow), rightEdge - halfRow)
        for (i, c) in chips.enumerated() {
            let n = SKNode()
            n.position = CGPoint(x: (CGFloat(i) - CGFloat(chips.count - 1) / 2) * w, y: 0)
            var iconX = -14 * u, iconSide = 26 * u, textX = 2 * u
            if fancy {
                let bg = Art.sprite("chip_preview", width: w - 4 * u)
                bg.zPosition = -1
                n.addChild(bg)
                iconSide = bg.size.height * 0.62
                iconX = -bg.size.width / 2 + bg.size.width * 0.2
                textX = -bg.size.width / 2 + bg.size.width * 0.4
            }
            let ic = Art.sprite(c.0, side: iconSide)
            if c.0.hasPrefix("vfx_fire") { ic.blendMode = .add; Art.fit(ic, side: iconSide * 1.3) }
            ic.position = CGPoint(x: iconX, y: 0)
            n.addChild(ic)
            let l = Theme.label(c.1, size: 19 * u, color: c.2, stroke: 3.5)
            l.horizontalAlignmentMode = .left
            l.verticalAlignmentMode = .center
            l.position = CGPoint(x: textX, y: 0)
            if fancy { Theme.fit(l, width: w * 0.5) }
            n.addChild(l)
            preview.addChild(n)
        }
        let combos = battle.preview.combos.count
        if combos > 0 {
            preview.run(.sequence([.scale(to: 1.08, duration: 0.08), .scale(to: 1, duration: 0.12)]))
        }
    }

    // MARK: Guided lessons (first run)

    /// Lesson keys (Loc). Each one is shown when it becomes useful and stays until it is done
    /// (or was on screen for a whole move); the set of done lessons is kept across fights.
    enum Lesson: String { case strike = "tut.4", lines = "tut.1", hold = "tut.2", nudge = "tut.3", intent = "tut.intent", fate = "tut.5" }
    private static let lessonsKey = "reelborn.lessons.done"
    private static var lessonsDone: Set<String> = Director.shared.shot == nil
        ? Set(UserDefaults.standard.stringArray(forKey: lessonsKey) ?? [])
        : (Director.shared.shot?.hasPrefix("store_") == true   // store shots: a seasoned player, no lessons
           ? ["tut.4", "tut.1", "tut.2", "tut.3", "tut.intent", "tut.5"] : [])

    private func lessonDone(_ l: Lesson) {
        if lesson == l { lesson = nil }
        guard !Self.lessonsDone.contains(l.rawValue) else { return }
        Self.lessonsDone.insert(l.rawValue)
        if Director.shared.shot == nil { UserDefaults.standard.set(Array(Self.lessonsDone), forKey: Self.lessonsKey) }
    }

    private func pickLesson() -> Lesson? {
        guard Store.profile.runs <= 1, !ended else { return nil }
        let b = battle
        // No first-run lessons over a boss fight (R11: the tutorial scroll and its tip came back at the boss).
        if b.enemies.contains(where: { $0.def.tier == .boss }) { return nil }
        func open(_ l: Lesson) -> Bool { !Self.lessonsDone.contains(l.rawValue) }
        // 1.0.2: the opening fight's second spin is one nudge from a full line; that lesson goes first.
        if b.stagedNudge != nil, b.nudgesLeft > 0, open(.nudge) { return .nudge }
        if let cur = lesson, open(cur) { return cur }
        // Interrupts: a foe that is about to do something other than hit, a Fate meter close to full.
        if open(.intent), b.enemies.contains(where: { $0.isAlive && $0.intent.kind != .attack && $0.intent.kind != .attackBlock }) {
            return .intent
        }
        if open(.fate), b.fate >= Battle.fateMax * 6 / 10 { return .fate }
        // A line already on the reel: name it before the first Strike.
        if open(.lines), !b.preview.combos.isEmpty { return .lines }
        if open(.strike) { return .strike }
        if open(.lines) { return .lines }
        if open(.hold), b.respinsLeft > 0 { return .hold }
        if open(.nudge), b.nudgesLeft > 0, b.turn >= 2 { return .nudge }
        return nil
    }

    /// The lesson scroll: hidden while the machine plays out (the enemy's move, a spin).
    /// Coach spotlight for the first run: the screen dims around what the lesson is about, with a gold ring on it.
    private var spot: SKNode?
    private var spotKey = ""
    private func sceneFrame(_ n: SKNode?) -> CGRect? {
        guard let n, let p = n.parent else { return nil }
        let f = n.calculateAccumulatedFrame()
        let a = convert(CGPoint(x: f.minX, y: f.minY), from: p), c = convert(CGPoint(x: f.maxX, y: f.maxY), from: p)
        return CGRect(x: min(a.x, c.x), y: min(a.y, c.y), width: abs(c.x - a.x), height: abs(c.y - a.y))
    }
    private func lessonTarget(_ l: Lesson) -> CGRect? {
        switch l {
        case .strike: return sceneFrame(strikeButton)
        case .fate: return sceneFrame(ultButton)
        case .intent:
            guard let e = battle.enemies.first(where: { $0.isAlive && $0.intent.kind != .attack && $0.intent.kind != .attackBlock }),
                  let v = enemyViews[e.id], let f = sceneFrame(v) else { return nil }
            return CGRect(x: f.minX, y: f.maxY - f.height * 0.35, width: f.width, height: f.height * 0.4)
        case .nudge where battle.stagedNudge != nil:
            // Only the reel to drag: the column with the hole in the line.
            let w = reel.window, col = CGFloat(battle.stagedNudge ?? 0), cw = w.width / CGFloat(max(1, battle.reel.cols))
            let a = convert(CGPoint(x: w.minX + col * cw, y: w.minY), from: reel), c = convert(CGPoint(x: w.minX + (col + 1) * cw, y: w.maxY), from: reel)
            return CGRect(x: a.x, y: a.y, width: c.x - a.x, height: c.y - a.y)
        case .lines, .hold, .nudge:
            let w = reel.window
            let a = convert(CGPoint(x: w.minX, y: w.minY), from: reel), c = convert(CGPoint(x: w.maxX, y: w.maxY), from: reel)
            return CGRect(x: a.x, y: a.y, width: c.x - a.x, height: c.y - a.y)
        }
    }
    private func setSpotlight(_ l: Lesson?) {
        let key = (l.map { $0.rawValue } ?? "") + (l == .nudge && battle.stagedNudge != nil ? "s" : "")
        guard key != spotKey else { return }
        spotKey = key
        spot?.run(.sequence([.fadeOut(withDuration: 0.2), .removeFromParent()])); spot = nil
        guard let l, Director.shared.shot == nil, let r0 = lessonTarget(l) else { return }
        let r = r0.insetBy(dx: -10 * u, dy: -10 * u)
        let n = SKNode(); n.zPosition = 42
        let c = UIColor(white: 0, alpha: 0.5)
        let W = size.width, H = size.height
        for rect in [CGRect(x: 0, y: r.maxY, width: W, height: H - r.maxY), CGRect(x: 0, y: 0, width: W, height: r.minY),
                     CGRect(x: 0, y: r.minY, width: r.minX, height: r.height), CGRect(x: r.maxX, y: r.minY, width: W - r.maxX, height: r.height)]
        where rect.width > 0 && rect.height > 0 {
            let d = SKSpriteNode(color: c, size: rect.size)
            d.position = CGPoint(x: rect.midX, y: rect.midY)
            n.addChild(d)
        }
        let ring = Art.sprite(Art.has("tile_highlight") ? "tile_highlight" : "vfx_rays", side: 10)
        ring.size = CGSize(width: r.width + 14 * u, height: r.height + 14 * u)
        ring.position = CGPoint(x: r.midX, y: r.midY)
        ring.blendMode = .add; ring.color = Theme.gold; ring.colorBlendFactor = 0.7; ring.alpha = 0.5
        ring.run(.repeatForever(.sequence([.fadeAlpha(to: 1, duration: 0.5), .fadeAlpha(to: 0.4, duration: 0.5)])))
        n.addChild(ring)
        // The gold gauntlet points at what to press, bobbing gently.
        if Art.has("ui_pointer") {
            let hand = Art.sprite("ui_pointer", side: 64 * u)
            let tipY = r.maxY + 8 * u
            hand.position = CGPoint(x: r.midX + 6 * u, y: tipY + hand.size.height / 2)
            hand.zPosition = 2
            let bob = SKAction.sequence([.moveBy(x: 0, y: -10 * u, duration: 0.45), .moveBy(x: 0, y: 10 * u, duration: 0.45)])
            bob.timingMode = .easeInEaseOut
            hand.run(.repeatForever(bob))
            n.addChild(hand)
        }
        n.alpha = 0
        hud.addChild(n)
        n.run(.fadeIn(withDuration: 0.25))
        spot = n
    }

    private func showLesson(_ l: Lesson?) {
        setSpotlight(entrance ? nil : l)
        // Nothing over the boss's name banner and line: lessons wait until the entrance is over.
        guard let l, !entrance else { hintBox.isHidden = true; return }
        hintBox.isHidden = false
        // The intent tip opens once the scroll below is built: it is placed clear of it.
        var tipFor: EnemyView?
        if l == .intent, !intentTipShown,
           let e = battle.enemies.first(where: { $0.isAlive && $0.intent.kind != .attack && $0.intent.kind != .attackBlock }),
           let v = enemyViews[e.id] {
            intentTipShown = true
            tipFor = v
        }
        defer { if let v = tipFor { showTip(v.intentLine, over: v) } }
        let textKey = l == .nudge && battle.stagedNudge != nil ? "tut.3s" : l.rawValue
        guard shownLesson != textKey else { return }
        shownLesson = textKey
        hintBox.removeAllChildren()
        let scrollW = reel.frameSize.width * 0.9, textW = scrollW * 0.76
        let ts = max(Theme.minText, 14 * u), lineH = ts * 1.22
        let lines = Theme.wrap(Loc.t(textKey), font: Theme.title, size: ts, width: textW)
        let n = CGFloat(max(1, lines.count))
        let topBorder = reel.frameSize.height / 2 - reel.window.maxY
        let h = max(topBorder * 0.95, n * lineH / 0.6)
        let bg = Art.has("tooltip_scroll") ? Art.sprite("tooltip_scroll", width: scrollW)
            : SKSpriteNode(color: UIColor(white: 0, alpha: 0.8), size: CGSize(width: scrollW, height: h))
        bg.size.height = h
        bg.position = CGPoint(x: 0, y: h / 2)
        hintBox.addChild(bg)
        let text = Theme.block(lines, size: ts, font: Theme.title, color: Theme.gold, stroke: 3, width: textW)
        text.position = CGPoint(x: 0, y: h / 2 + (n - 1) * lineH / 2)
        text.zPosition = 1
        hintBox.addChild(text)
        hintBox.alpha = 0
        hintBox.run(.fadeIn(withDuration: 0.25))
    }

    // MARK: Input

    // Idle hint (Igor: "after a spin it's unclear what to do next"): after 4 s without input the Strike dial
    // pulses with a glow ring and a bouncing "Strike!" arrow. Any touch clears it.
    private var lastInput: TimeInterval = 0
    private var idleHint: SKNode?
    private func clearIdleHint() {
        lastInput = 0
        idleHint?.removeFromParent(); idleHint = nil
        strikeButton?.removeAction(forKey: "idle"); strikeButton?.removeAction(forKey: "wink"); strikeButton?.setScale(1); strikeButton?.zRotation = 0
    }
    /// Paying cells breathe while it is the player's move (see ReelView.setLive).
    private func refreshLive() {
        guard canAct, !UIAccessibility.isReduceMotionEnabled else { reel.setLive([]); return }
        reel.setLive(Set(battle.preview.combos.flatMap(\.cells)))
    }
    private var lastTwinkle: TimeInterval = 0
    private func checkIdle(_ now: TimeInterval) {
        guard Director.shared.shot == nil, strikeButton != nil else { return }
        if !canAct { if idleHint != nil { clearIdleHint() }; strikeButton.removeAction(forKey: "wink"); lastInput = 0; return }
        if lastInput == 0 { lastInput = now; return }
        // Alive while waiting: the dial winks after 1.5 s, a rare symbol glints every 3.5 s (one sprite at a time).
        if now - lastInput > 1.5, strikeButton.action(forKey: "wink") == nil, idleHint == nil, !UIAccessibility.isReduceMotionEnabled {
            let w = SKAction.sequence([.rotate(toAngle: 0.06, duration: 0.09), .rotate(toAngle: -0.06, duration: 0.12),
                                       .rotate(toAngle: 0, duration: 0.09), .wait(forDuration: 2.2)])
            strikeButton.run(.repeatForever(w), withKey: "wink")
        }
        if now - lastTwinkle > 3.5, now - lastInput > 1 {
            lastTwinkle = now
            if !UIAccessibility.isReduceMotionEnabled { reel.twinkle(u: u) }
        }
        guard idleHint == nil, now - lastInput > 4 else { return }
        let b = strikeButton!
        let n = SKNode(); n.zPosition = 140
        let ring = Art.sprite(Art.has("tile_highlight") ? "tile_highlight" : "vfx_rays", side: b.size.width * 1.5)
        ring.position = b.position; ring.blendMode = .add; ring.color = Theme.gold; ring.colorBlendFactor = 0.6; ring.alpha = 0.4
        ring.run(.repeatForever(.sequence([.fadeAlpha(to: 0.9, duration: 0.45), .fadeAlpha(to: 0.4, duration: 0.45)])))
        n.addChild(ring)
        let l = Theme.label(Loc.t("hint.strike"), size: 20 * u, font: Theme.title, color: Theme.gold, stroke: 4)
        l.position = CGPoint(x: b.position.x, y: b.position.y + b.size.height * 0.62 + 14 * u)
        l.run(.repeatForever(.sequence([.moveBy(x: 0, y: 8 * u, duration: 0.4), .moveBy(x: 0, y: -8 * u, duration: 0.4)])))
        n.addChild(l)
        (b.parent ?? hud).addChild(n)
        idleHint = n
        b.run(.repeatForever(.sequence([.scale(to: 1.12, duration: 0.45), .scale(to: 1, duration: 0.45)])), withKey: "idle")
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        wake(); if !busy { settle() }
        clearIdleHint()
        // A tap skips the star-born cut-in and the boss's entrance; that tap does nothing else.
        if cutIn != nil { skipCutIn(); touchStart = nil; touchColumn = nil; return }
        if entrance { skipEntrance(); touchStart = nil; touchColumn = nil; return }
        guard let t = touches.first else { return }
        let p = t.location(in: self)
        // During the strike any tap outside the pause button finishes the count-up (not in the first 0.35 s: that
        // would be the second half of a double tap on Strike).
        if busy, strikeAt > 0, !rushing, pauseLayer == nil, !ended, CACurrentMediaTime() - strikeAt > 0.35,
           !(pauseButton?.contains(p) ?? false), !(speedButton?.contains(p) ?? false) {
            rush(); touchStart = nil; touchColumn = nil; return
        }
        touchStart = p
        touchColumn = reel.column(at: t.location(in: reel))
        if let btn = button(at: p) { btn.press() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if pauseLayer != nil {
            touchStart = nil
            if let p = touches.first?.location(in: self), let b = pauseButtons.first(where: { $0.contains(p) }) {
                Haptics.tap(); Sound.shared.play(.click); b.action?()
            }
            return
        }
        if ended { touchStart = nil; continueAfterEnd(); return }
        guard let t = touches.first, let start = touchStart else { return }
        let p = t.location(in: self)
        defer { touchStart = nil; touchColumn = nil }
        let dy = p.y - start.y
        if let col = touchColumn, abs(dy) > reel.ch * 0.3, abs(dy) > abs(p.x - start.x) {
            swipe(col: col, up: dy < 0)      // drag down = the symbol above comes in
            return
        }
        guard hypot(p.x - start.x, p.y - start.y) < 24 * u else { return }
        if let btn = button(at: p) {
            guard btn.isEnabled else { Haptics.tap(); Sound.shared.play(.fail, volume: 0.5); return }
            Haptics.tap(); Sound.shared.play(.click); btn.action?(); return
        }
        if let col = touchColumn { tapColumn(col); return }
        for (id, v) in enemyViews where v.contains(p) || v.body.contains(v.convert(p, from: self)) {
            tapEnemy(id); return
        }
    }

    private func button(at p: CGPoint) -> ButtonNode? {
        for b in [strikeButton, respinButton, ultButton, pauseButton, speedButton] { if let b, b.contains(p) { return b } }
        return nil
    }

    private var canAct: Bool { !busy && !entrance && !ended && battle.phase == .player }
    /// True during the boss entrance: no input, no tutorial tips over the banner or the line.
    private var entrance = false

    private func tapColumn(_ c: Int) {
        guard canAct else { return }
        battle.toggleHold(c)
        reel.setHeld(battle.held, animated: true)
        Haptics.tap(); Sound.shared.play(.hold, volume: 0.8, pitch: battle.held.contains(c) ? 1.1 : 0.9)
        refreshControls()
    }

    private func swipe(col: Int, up: Bool) {
        guard canAct, battle.nudgesLeft > 0 else { return }
        let before = reel.currentIDs(col)
        let linesBefore = battle.preview.combos.count
        guard battle.nudge(col: col, up: up) else { return }
        lessonDone(.nudge)
        busy = true
        refreshControls()
        reel.nudge(col: col, up: up, to: battle.reel, previous: before) { [weak self] in
            guard let self else { return }
            self.busy = false
            self.reel.setHeld(self.battle.held, animated: false)
            self.reel.setSilenced(self.battle.preview.silenced); self.refreshLive()
            self.refreshControls()
            // A line closed under the player's own finger is marked like a lucky spin (R14: the staged first line of
            // the first fight closed in silence).
            let combos = self.battle.preview.combos
            if combos.count > linesBefore {
                for combo in combos { for c in combo.cells {
                    FX.bloom("tile_highlight", in: self.reel, at: self.reel.center(c), side: self.reel.cw * 1.15, z: 8, duration: 0.6, peak: 0.8)
                } }
                Haptics.hit(0.4); Sound.shared.play(.chime, volume: 0.7)
            }
        }
        Haptics.tick(); Sound.shared.play(.nudge)
    }

    private func tapEnemy(_ id: Int) {
        guard canAct else { return }
        if lesson == .intent { lessonDone(.intent) }
        battle.setTarget(id)
        Haptics.tap(); Sound.shared.play(.click, volume: 0.7)
        if let v = enemyViews[id] { showTip(v.intentLine, over: v) }
        refreshControls()
    }

    /// Plain-words tooltip over a foe: what its intent icon means.
    /// R11: the tip sat on the boss's HP digits («67|00/6700»). It now takes the first of these places that covers
    /// nothing: beside the intent icon on the hero's side (as wide as the room allows), below the HP row (under the
    /// status chips), above the intent icon. It never covers a foe's info block or the hero's head when any of the
    /// places is free, and it is always fully on screen, between the machine and the top bar.
    private func showTip(_ text: String, over v: EnemyView) {
        tipBox?.removeFromParent()
        guard !text.isEmpty else { return }
        let info = v.infoRect.insetBy(dx: -4 * u, dy: -4 * u)
        var blocks: [CGRect] = [info]
        for (id, o) in enemyViews where o !== v {
            if battle.enemies.first(where: { $0.id == id })?.isAlive == true { blocks.append(o.infoRect.insetBy(dx: -2 * u, dy: -2 * u)) }
        }
        // The hero's head and shoulders (R10: "Hexes 2 symbols" hid the knight's helmet).
        blocks.append(CGRect(x: hero.position.x - hero.height * 0.22, y: hero.position.y + hero.height * 0.6,
                             width: hero.height * 0.52, height: hero.height * 0.45))
        // The stage: above the machine (and the lesson scroll on it, when one is up), below the top bar.
        var low = floorY + 2 * u
        if !hintBox.isHidden && !hintBox.children.isEmpty { low = max(low, hintBox.calculateAccumulatedFrame().maxY + 2 * u) }
        let high = max(low + 40 * u, floorY + stageH - 2 * u)
        let minX = area.minX + 4 * u, maxX = area.maxX - 4 * u

        func make(_ w: CGFloat) -> (node: SKNode, size: CGSize) {
            let box = SKNode()
            let label = Theme.paragraph(text, size: 14 * u, font: Theme.title, color: Theme.cream, stroke: 2.5, width: w * 0.85, maxLines: 2)
            let lines = CGFloat(max(1, label.children.count))
            let bg = Art.has("tooltip_scroll") ? Art.sprite("tooltip_scroll", width: w)
                : SKSpriteNode(color: UIColor(white: 0, alpha: 0.7), size: CGSize(width: w, height: 50 * u))
            bg.size.height = max(bg.size.height, (lines * 17 + 22) * u)
            box.addChild(bg)
            label.position = CGPoint(x: 0, y: (lines - 1) * 8.5 * u)
            label.zPosition = 1
            box.addChild(label)
            return (box, bg.size)
        }
        func rect(_ c: CGPoint, _ s: CGSize) -> CGRect { CGRect(x: c.x - s.width / 2, y: c.y - s.height / 2, width: s.width, height: s.height) }
        // Centre `c` moved the least it takes to keep a box of size `s` on the stage.
        func onStage(_ c: CGPoint, _ s: CGSize) -> CGPoint {
            let x0 = minX + s.width / 2, x1 = max(x0, maxX - s.width / 2)
            let y0 = low + s.height / 2, y1 = max(y0, high - s.height / 2)
            return CGPoint(x: min(max(c.x, x0), x1), y: min(max(c.y, y0), y1))
        }
        // How much of the things that must stay readable a box at `r` would cover.
        func covered(_ r: CGRect) -> CGFloat {
            var a: CGFloat = 0
            for b in blocks {
                let i = b.intersection(r)
                if !i.isNull && i.width > 0 && i.height > 0 { a += i.width * i.height }
            }
            return a
        }

        let a = v.intentAnchor
        var options: [(box: SKNode, at: CGPoint, size: CGSize)] = []
        // 1. Beside the intent icon, on the hero's side.
        let right = info.minX - 6 * u
        let wide = make(200 * u)
        options.append((box: wide.node, at: onStage(CGPoint(x: right - wide.size.width / 2, y: a.y), wide.size), size: wide.size))
        if covered(rect(options[0].at, wide.size)) > 0 {
            // 1b. The same place, only as wide as the gap between the nearest thing on the left and the info block.
            var left = minX
            let band = CGRect(x: minX, y: a.y - 32 * u, width: max(1, right - minX), height: 64 * u)
            for b in blocks where b.intersects(band) && b.maxX < right { left = max(left, b.maxX + 4 * u) }
            let room = right - left
            if room >= 110 * u && room < 200 * u {
                let fit = make(room)
                options.append((box: fit.node, at: onStage(CGPoint(x: right - room / 2, y: a.y), fit.size), size: fit.size))
            }
            // 2. Below the HP row, under the status chips.  3. Above the intent icon.
            let small = make(150 * u)
            let below = info.minY - 2 * u - small.size.height / 2, above = info.maxY + 2 * u + small.size.height / 2
            for y in [below, above] {
                for x in [info.midX, info.maxX - small.size.width / 2, info.minX + small.size.width / 2] {
                    options.append((box: small.node, at: onStage(CGPoint(x: x, y: y), small.size), size: small.size))
                }
            }
        }
        // The first place that covers nothing wins; if none is clear, the one that covers the least.
        var pick = options[0]
        var least = CGFloat.greatestFiniteMagnitude
        for o in options {
            let c = covered(rect(o.at, o.size))
            if c < least { least = c; pick = o }
            if c <= 0 { break }
        }
        let box = pick.box
        box.position = pick.at
        box.zPosition = 95
        box.alpha = 0
        stage.addChild(box)
        box.run(.sequence([.fadeIn(withDuration: 0.15), .wait(forDuration: 2.6), .fadeOut(withDuration: 0.3), .removeFromParent()]))
        tipBox = box
        run(.wait(forDuration: 3.1)) { [weak self] in if self?.tipBox === box { self?.tipBox = nil } }
    }

    private func tapRespin() {
        guard canAct else { return }
        let cols = (0..<battle.reel.cols).filter { !battle.held.contains($0) }
        guard battle.respin() else { return }
        Store.saveRun(Director.shared.run)   // R16: a Reweave cannot be undone by closing the game
        lessonDone(.hold)
        busy = true
        refreshControls()
        reel.spin(columns: cols, to: battle.reel, fillers: fillers(), fast: true, tease: worthTease(battle.preview)) { [weak self] in
            guard let self else { return }
            self.busy = false
            self.reel.setHeld(self.battle.held, animated: false)
            self.reel.setSilenced(self.battle.preview.silenced); self.refreshLive()
            self.refreshControls()
            self.celebratePreview()
        }
    }

    private func tapUltimate() {
        guard canAct, battle.ultReady else { return }
        let before = battle.reel
        guard battle.armUltimate() else { return }
        Store.saveRun(Director.shared.run)
        lessonDone(.fate)
        busy = true
        shownFate = 0
        refreshHUD(animated: true)
        hero.pose("ultimate", fade: 0.05)
        // Igor: "used the ultimate, got no dopamine". Now a full-screen cut-in: the world dims, the hero's ultimate
        // art slides in huge over sun rays and a mega impact, the ultimate's name and what it does slam in,
        // three heavy haptic beats, then the machine stays charged with gold until the Strike.
        let cine = ultCutIn()
        FX.bloom("vfx_rays", in: stage, at: hero.position + CGPoint(x: 0, y: hero.height * 0.5), side: hero.height * 2.4, z: 15, duration: 1.1 + cine, spin: 1.2)
        // Heroes whose ultimate flipbook is not drawn yet (prompts 380–399) borrow the mega impact meanwhile.
        let ultFX = Art.has("vfx_ult_\(battle.heroDef.art)_1") ? "vfx_ult_\(battle.heroDef.art)" : (Art.has("vfx_mega_impact_1") ? "vfx_mega_impact" : "vfx_ult_knight")
        // R10: the flipbook used to play under the cut-in's dim and was never seen. It now bursts when the dim lifts.
        let fxAt = CGPoint(x: hero.position.x + hero.height * 0.2, y: hero.position.y + hero.height * 0.55)
        let t = cine + 0.5
        run(.wait(forDuration: max(0, cine - 0.05))) { [weak self] in
            guard let self else { return }
            _ = FX.flipbook(ultFX, in: self.stage, at: fxAt, width: self.hero.height * 1.6, z: 25, frameTime: 0.09)
            FX.shake(self.stage, strength: 10 * self.u, duration: 0.5)
            Sound.shared.play(.boom, volume: 0.9)
        }
        Sound.shared.duck(for: 2.6); Sound.shared.play(.whoosh, volume: 0.9); Sound.shared.play(.ult)
        let changed = (0..<before.cols).filter { c in (0..<before.rows).contains { before.at(Cell(c, $0)) != battle.reel.at(Cell(c, $0)) } }
        run(.sequence([.wait(forDuration: max(0.6, t)), .run { [weak self] in
            guard let self else { return }
            self.hero.pose("master", fade: 0.2)
            self.chargeMachine()
            self.reel.spin(columns: changed, to: self.battle.reel, fillers: self.fillers(), fast: true, tease: self.worthTease(self.battle.preview)) {
                self.busy = false
                self.reel.setSilenced(self.battle.preview.silenced); self.refreshLive()
                self.refreshControls()
            }
        }]))
    }

    private func fillers() -> [String] { battle.bag.map(\.defID) }

    /// The ultimate's cut-in over the whole screen. Returns how long it holds the stage.
    private func ultCutIn() -> TimeInterval {
        guard Director.shared.shot == nil || true else { return 0 }
        let art = battle.heroDef.art, id = battle.heroDef.id.rawValue
        let layer = SKNode(); layer.zPosition = 400
        addChild(layer)
        let mid = CGPoint(x: size.width / 2, y: size.height / 2)
        let dim = SKSpriteNode(color: .black, size: CGSize(width: size.width * 1.2, height: size.height * 1.2))
        dim.position = mid; dim.alpha = 0
        layer.addChild(dim)
        dim.run(.fadeAlpha(to: 0.78, duration: 0.12))
        // A slanted gold band across the screen, like a tarot card being slammed down.
        let band = SKSpriteNode(color: Theme.fate, size: CGSize(width: size.width * 1.6, height: area.height * 0.46))
        band.position = mid; band.zRotation = 0.12; band.alpha = 0; band.blendMode = .add
        layer.addChild(band)
        band.run(.sequence([.fadeAlpha(to: 0.28, duration: 0.1), .wait(forDuration: 1.0), .fadeOut(withDuration: 0.25)]))
        let rays = Art.sprite("vfx_rays", side: area.height * 1.5)
        rays.position = CGPoint(x: area.minX + area.width * 0.3, y: mid.y); rays.blendMode = .add; rays.alpha = 0
        rays.run(.group([.fadeAlpha(to: 0.85, duration: 0.15), .rotate(byAngle: 0.8, duration: 1.4)]))
        layer.addChild(rays)
        if Art.has("vfx_mega_impact_1") {
            _ = FX.flipbook("vfx_mega_impact", in: layer, at: rays.position, width: area.height * 1.25, z: 2, frameTime: 0.09)
        }
        // The hero, huge, sliding in from the left and drifting.
        if let tex = Art.first(["\(art)_ultimate", "hero_\(art)_ultimate", "\(art)_master", "hero_\(art)_master"]) {
            let h = area.height * 0.92
            let pic = SKSpriteNode(texture: tex, size: CGSize(width: h * tex.size().width / max(1, tex.size().height), height: h))
            let x = area.minX + area.width * 0.3
            pic.position = CGPoint(x: x - area.width * 0.35, y: mid.y - 6 * u); pic.zPosition = 3; pic.alpha = 0
            let inn = SKAction.group([.moveTo(x: x, duration: 0.16), .fadeIn(withDuration: 0.1)]); inn.timingMode = .easeOut
            pic.run(.sequence([inn, .moveBy(x: 24 * u, y: 0, duration: 1.0),
                               .group([.moveBy(x: area.width * 0.5, y: 0, duration: 0.22), .fadeOut(withDuration: 0.22)])]))
            layer.addChild(pic)
        }
        // Name and effect slam in on the right.
        let tx = area.minX + area.width * 0.72
        let name = Theme.label(Loc.t("ult.\(id)"), size: 54 * u, font: Theme.title, color: Theme.gold, stroke: 6)
        name.position = CGPoint(x: tx, y: mid.y + 14 * u); name.zPosition = 5
        Theme.fit(name, width: area.width * 0.5)
        name.setScale(2.2); name.alpha = 0
        let slam = SKAction.group([.scale(to: 1, duration: 0.14), .fadeIn(withDuration: 0.08)]); slam.timingMode = .easeIn
        name.run(.sequence([.wait(forDuration: 0.12), slam, .scale(to: 1.06, duration: 0.6), .wait(forDuration: 0.3), .fadeOut(withDuration: 0.2)]))
        layer.addChild(name)
        let fx = Theme.label(Loc.t("ultfx.\(id)"), size: 22 * u, font: Theme.title, color: Theme.cream, stroke: 4)
        fx.position = CGPoint(x: tx, y: mid.y - 34 * u); fx.zPosition = 5; fx.alpha = 0
        Theme.fit(fx, width: area.width * 0.5)
        fx.run(.sequence([.wait(forDuration: 0.32), .fadeIn(withDuration: 0.12), .wait(forDuration: 0.75), .fadeOut(withDuration: 0.2)]))
        layer.addChild(fx)
        FX.burst(in: layer, at: name.position, count: 18, radius: 160 * u, size: 26 * u, z: 4)
        // Three heavy beats.
        Haptics.hit(1)
        run(.sequence([.wait(forDuration: 0.14), .run { Haptics.hit(0.85); Sound.shared.play(.hitHeavy2, volume: 0.9, pitch: 0.7) },
                       .wait(forDuration: 0.2), .run { Haptics.hit(0.7); Sound.shared.play(.mega, volume: 0.8); Sound.shared.play(.evolve, volume: 0.5, pitch: 0.7) }]))
        let hold: TimeInterval = 1.45
        dim.run(.sequence([.wait(forDuration: hold - 0.25), .fadeOut(withDuration: 0.25)]))
        layer.run(.sequence([.wait(forDuration: hold + 0.1), .removeFromParent()]))
        return hold
    }

    /// While the ultimate is armed the machine glows gold and the Strike dial pulses, until it is struck.
    private var ultAura: SKNode?
    private func chargeMachine() {
        ultAura?.removeFromParent()
        let n = SKNode(); n.zPosition = reel.zPosition - 1
        let glow = Art.sprite("vfx_rays", side: max(reel.frameSize.width, reel.frameSize.height) * 1.5)
        glow.blendMode = .add; glow.color = Theme.fate; glow.colorBlendFactor = 0.5; glow.alpha = 0.35
        glow.run(.repeatForever(.group([.rotate(byAngle: .pi, duration: 6),
                                        .sequence([.fadeAlpha(to: 0.6, duration: 0.6), .fadeAlpha(to: 0.3, duration: 0.6)])])))
        n.addChild(glow)
        n.position = reel.position
        reel.parent?.addChild(n)
        ultAura = n
        strikeButton.run(.repeatForever(.sequence([.scale(to: 1.1, duration: 0.4), .scale(to: 1, duration: 0.4)])), withKey: "charged")
    }
    private func dischargeMachine() {
        ultAura?.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()])); ultAura = nil
        strikeButton.removeAction(forKey: "charged"); strikeButton.setScale(1)
    }

    /// After a respin lands a combo, light it up right away so the player feels it before striking.
    private func celebratePreview() {
        if let lc = battle.luckyCell {
            let p = reel.center(lc)
            FX.bloom("sym_clover", in: reel, at: p, side: reel.cw * 1.6, z: 60, duration: 0.8, spin: 0.6, peak: 0.95)
            FX.burst(in: reel, at: p, count: 12, radius: reel.cw, size: 18 * u, z: 61)
            reel.symbolSprite(lc)?.run(.sequence([.scale(to: 1.25, duration: 0.1), .scale(to: 1, duration: 0.18)]))
            FX.shout(Loc.t("lucky"), in: hud, at: CGPoint(x: reel.position.x, y: reel.position.y + reel.frameSize.height * 0.55),
                     size: 30 * u, color: Theme.heal, hold: 0.35, maxWidth: reel.frameSize.width * 0.6)
            Haptics.hit(0.5); Sound.shared.play(.sparkle, pitch: 1.15); Sound.shared.play(.coins, volume: 0.5)
            luckChip.run(.sequence([.scale(to: 1.3, duration: 0.1), .scale(to: 1, duration: 0.2)]))
        }
        let combos = battle.preview.combos
        guard !combos.isEmpty else { return }
        for combo in combos {
            for c in combo.cells {
                FX.bloom("tile_highlight", in: reel, at: reel.center(c), side: reel.cw * 1.15, z: 8, duration: 0.6, peak: 0.8)
            }
        }
        Haptics.hit(0.4); Sound.shared.play(.chime, volume: 0.7)
    }

    // MARK: Strike: the payoff

    /// Hit-stop on engine time: the stage freezes, the scene's own clock lets it go.
    private func hitStop(_ seconds: TimeInterval) {
        // Reduce Motion: no freeze frames.
        guard !UIAccessibility.isReduceMotionEnabled, !rushing else { return }
        // Short, and never silent: a frozen frame with no signal reads as lag on a phone. The HUD keeps a white
        // flash + punch while the stage holds (see `impactFlash`).
        stage.isPaused = true
        impactFlash()
        removeAction(forKey: "hitstop")
        // Real time: the battle speed (×1.5, ×2) never shortens a freeze frame.
        run(.sequence([.wait(forDuration: min(seconds, 0.25) * Double(speed)), .run { [weak self] in self?.stage.isPaused = false }]), withKey: "hitstop")
    }

    private func impactFlash() {
        let f = SKSpriteNode(color: .white, size: size)
        f.position = CGPoint(x: size.width / 2, y: size.height / 2); f.zPosition = 500; f.alpha = 0.22; f.blendMode = .add
        hud.addChild(f)
        f.run(.sequence([.fadeOut(withDuration: 0.12), .removeFromParent()]))
    }

    /// The HUD rides out the screen shake: it cancels the stage's offset every frame.
    override func update(_ currentTime: TimeInterval) {
        hud.position = CGPoint(x: -stage.position.x, y: -stage.position.y)
        checkIdle(currentTime)
    }

    private func tapStrike() {
        guard canAct else { return }
        reel.setLive([])
        // The dial turns under the thumb, with its own heavy clunk.
        let turnIn = SKAction.rotate(byAngle: -.pi / 2, duration: 0.18); turnIn.timingMode = .easeIn
        let settle = SKAction.rotate(toAngle: -.pi / 2 - 0.12, duration: 0.08); settle.timingMode = .easeOut
        let back = SKAction.rotate(toAngle: 0, duration: 0.22); back.timingMode = .easeInEaseOut
        strikeButton.run(.sequence([turnIn, settle, .wait(forDuration: 0.05), back]))
        Sound.shared.play(.heavy, volume: 0.9)
        // A lesson that was on screen for this move counts as seen.
        if let l = lesson { lessonDone(l) }
        lessonDone(.strike)
        busy = true
        strikeAt = CACurrentMediaTime()
        refreshControls()
        let before = battle
        let result = before.preview
        if before.ultArmed != nil {
            dischargeMachine()
            run(.wait(forDuration: 0.55)) { [weak self] in
                guard let self, let e = self.battle.enemies.first(where: { $0.isAlive }) ?? before.enemies.first,
                      let v = self.enemyViews[e.id] else { return }
                let p = CGPoint(x: v.position.x, y: v.position.y + v.calculateAccumulatedFrame().height * 0.4)
                _ = FX.flipbook("vfx_mega_impact", in: self.stage, at: p, width: self.area.height * 0.9, z: 70, frameTime: 0.06)
                FX.shake(self.stage, strength: 14 * self.u, duration: 0.45)
                Haptics.hit(1); Sound.shared.play(.hitHeavy2, pitch: 0.75)
            }
        }
        battle.commit()
        // R15: the turn is saved the moment it is settled, so closing the game during the strike cannot replay it.
        Store.saveRun(Director.shared.run)
        let after = battle
        play(result: result, before: before, after: after)
    }

    private func dominantVFX(_ r: SpinResult, reel: Reel) -> String {
        var score: [String: Int] = [:]
        for (cell, e) in r.perCell where e.damage + e.aoe > 0 {
            let tags = Catalog.symbol(reel.at(cell).defID).tags
            let v = e.damage + e.aoe
            if tags.contains(.explosive) { score["vfx_bomb_explosion", default: 0] += v }
            else if tags.contains(.fire) { score["vfx_fire_explosion", default: 0] += v }
            else if tags.contains(.lightning) { score["vfx_lightning", default: 0] += v }
            else { score["vfx_slash", default: 0] += v }
        }
        return score.max { $0.value < $1.value }?.key ?? "vfx_slash"
    }

    private var turnTotal = 0
    private var streak = 0
    private var totalLabel: SKLabelNode?

    /// The turn's running damage total: counts up under the enemies and swells as it grows.
    private func bumpTotal(_ amount: Int) { turnTotal += amount }

    /// 0 <20 · 1 Strong 20+ · 2 Brutal 60+ · 3 Devastating 150+ · 4 Cataclysm 400+.
    static func tier(_ n: Int) -> Int { n >= 400 ? 4 : n >= 150 ? 3 : n >= 60 ? 2 : n >= 20 ? 1 : 0 }
    static func tierColor(_ t: Int) -> UIColor {
        [Theme.cream, Theme.gold, Theme.burn, Theme.damage, Theme.fate][min(4, max(0, t))]
    }

    // MARK: Tally (the Balatro beat)

    /// Rising pitch for each scoring step of a turn (line beats, symbol pops, count ticks, the ×M slam): it climbs
    /// gently and never goes above 1.3.
    private var scoreStep = 0
    private var scoreRise: Float = 0.02
    private func scorePitch() -> Float {
        scoreStep += 1
        return min(1.3, 0.98 + scoreRise * Float(scoreStep))
    }
    /// True once this turn's tally played the «beats the foe» boom, so the blow does not stack a second one on it.
    private var tallyBoomed = false

    /// The ×M beat is shown only when the multiplier says something: never «×1.0» (R11).
    static let multShownFrom = 1.1

    /// One turn's tally, planned once in `play`. The wait before the hero's swing and the tally itself read the same
    /// numbers, so they cannot drift apart (R11: the script waited 0.46 s for a beat that took 0.3 s).
    /// Times are scene time: the battle speed (×1.5, ×2) shortens them through the scene's `speed`.
    private struct TallyPlan {
        var total = 0
        var chipsShown = 0
        var mult = 1.0
        var showMult = false
        var overkill = false
        var maxSize: CGFloat = 40
        var baseTime: TimeInterval = 0      // the base counts up on the blue plate
        var slam: TimeInterval = 0          // ×M slams onto the red plate
        var hold: TimeInterval = 0          // … stays
        var merge: TimeInterval = 0         // … and burns away: it is gone when the total takes the centre
        var countTime: TimeInterval = 0.3   // the total counts up
        var baseValues: [Int] = []
        var countValues: [Int] = []
        var multBeat: TimeInterval { showMult ? baseTime + slam + hold + merge : 0 }
        /// The hero starts the swing at 80% of the count, so the blow lands as the total slams.
        var swingAt: TimeInterval { multBeat + countTime * 0.8 }
        var multText: String { mult >= 10 ? String(format: "×%.0f", mult) : String(format: "×%.1f", mult) }
    }

    /// Small turn (no ×M): 0.3 s count. Big turn: base 0.32 s, ×M 0.35 s (slam 140 ms + hold 110 + burn 100),
    /// total up to 0.52 s. With the pops and line beats before it the blow lands about 0.7 s / 2.1 s after Strike.
    private func planTally(total: Int, chips: Int, targetHP: Int) -> TallyPlan {
        var p = TallyPlan()
        let scale = max(1, battle.numberScale)
        let rel = total / scale
        p.total = total
        p.chipsShown = min(total, chips * scale)
        p.mult = p.chipsShown > 0 ? Double(total) / Double(p.chipsShown) : 1
        p.showMult = p.chipsShown > 0 && p.mult >= Self.multShownFrom - 0.000001
        p.overkill = targetHP > 0 && total >= targetHP
        // Size follows the act-relative hit (act 3 numbers are ×100), so a strong act-3 turn reads as big as a strong act-1 turn.
        p.maxSize = min(104, 38 + 14 * log2(1 + CGFloat(rel) / 20) + 6 * log10(CGFloat(scale))) * u
        var from = 0, steps = 6
        if p.showMult {
            p.baseTime = 0.32
            // The slam never plays in under 100 ms of real time, whatever the battle speed.
            p.slam = max(0.14, 0.10 * Double(speed))
            p.hold = 0.11
            p.merge = 0.10
            p.countTime = min(0.52, 0.34 + 0.06 * log10(Double(max(1, rel))))
            let chipsShown = p.chipsShown
            p.baseValues = (1...4).map { Int((Double(chipsShown) * Double($0) / 4).rounded()) }
            from = chipsShown; steps = 8
        }
        // Few steps: every step is a freshly drawn label texture (the old count drew up to 34 of them a turn).
        p.countValues = (1...steps).map { (i: Int) -> Int in
            let k = Double(i) / Double(steps)
            return from + Int((Double(total - from) * (1 - pow(1 - k, 2))).rounded())
        }
        return p
    }

    // Tally nodes are made once per layout and reused every turn, hidden in between.
    private var tallyLabel: OutlinedLabel?
    private var tallyMult: OutlinedLabel?
    private var tallyPlaque: SKSpriteNode?
    private var recordShown = false
    private var tallyFlame: SKSpriteNode?
    private let warmLabel = OutlinedLabel()

    private func buildTallyNodes() {
        let l = Theme.label("0", size: 40 * u, font: Theme.number, color: Theme.cream, stroke: 6)
        l.zPosition = 120; l.isHidden = true
        hud.addChild(l)
        tallyLabel = l
        let m = Theme.label("×2.0", size: 30 * u, font: Theme.number, color: Theme.gold, stroke: 6)
        m.zPosition = 121; m.isHidden = true
        hud.addChild(m)
        tallyMult = m
        tallyPlaque = nil
        if Art.has("plaque_tally") {
            // A carved plaque behind the number so it reads over any background.
            let pl = Art.sprite("plaque_tally", width: 150 * u)
            pl.zPosition = 119.5; pl.isHidden = true
            hud.addChild(pl)
            tallyPlaque = pl
        }
        tallyFlame = nil
    }

    /// Draws the tally's texts ahead of time, one per frame, while the lines light up and the symbols pay out
    /// (R11: the count-up drew its label textures on the main thread inside the beat itself). The label cache is
    /// keyed by text, font, size and outline, so the tally then finds every step already drawn.
    private func warmTally(_ plan: TallyPlan) {
        removeAction(forKey: "warm")
        var items: [(String, CGFloat)] = [("\(plan.total)", plan.maxSize)]
        if plan.showMult {
            items.append(("\(plan.chipsShown)", plan.maxSize * 0.8))
            items.append((plan.multText, plan.maxSize * 0.72))
            for v in plan.baseValues { items.append(("\(v)", plan.maxSize * 0.8)) }
        }
        for v in plan.countValues { items.append(("\(v)", plan.maxSize)) }
        var acts: [SKAction] = []
        for it in items {
            acts.append(.run { [weak self] in
                guard let self else { return }
                Theme.set(self.warmLabel, it.0, size: it.1, font: Theme.number, color: Theme.cream, stroke: 6)
                _ = self.warmLabel.frame
            })
            acts.append(.wait(forDuration: 0.016))
        }
        run(.sequence(acts), withKey: "warm")
    }

    /// «Beats the foe»: the turn's damage is at least the target's HP. One additive flame behind the total and the
    /// low boom. Uses the picture `vfx_overkill_flame` once it is in the bundle, the fire flipbook until then.
    private func overkillFlame(at p: CGPoint, width w: CGFloat) {
        if Art.has("vfx_overkill_flame") {
            let f: SKSpriteNode
            if let old = tallyFlame { f = old } else {
                f = Art.sprite("vfx_overkill_flame", side: w)
                f.blendMode = .add
                f.zPosition = 119.8
                hud.addChild(f)
                tallyFlame = f
            }
            f.removeAllActions()
            f.xScale = 1; f.yScale = 1
            Art.fit(f, side: w)
            f.position = p; f.alpha = 0; f.isHidden = false
            f.setScale(0.8)
            let peak: CGFloat = Prefs.flash ? 0.95 : 0.35
            let glow = SKAction.sequence([.fadeAlpha(to: peak, duration: 0.12), .wait(forDuration: 0.08), .fadeOut(withDuration: 0.25)])
            f.run(.sequence([.group([.scale(to: 1.15, duration: 0.45), glow]), .hide()]))
        } else {
            FX.flipbook("vfx_fire_explosion", in: hud, at: p, width: w, z: 119.8, frameTime: 0.07)
        }
        Sound.shared.play(.boom, volume: 0.8)
        tallyBoomed = true
    }

    /// The turn's damage over the machine. A plain turn counts straight up. When the multiplier says something
    /// (×1.1 and up) the base counts up on the blue plate, ×M slams onto the red one and burns away, and only then
    /// the total takes the centre: the two are never in the middle together (R11: «24×1.0», «200» over «0»).
    private func tally(_ plan: TallyPlan) {
        guard let l = tallyLabel, let m = tallyMult else { return }
        let total = plan.total, maxSize = plan.maxSize, showMult = plan.showMult
        let t = Self.tier(total / max(1, battle.numberScale))
        // Over the machine itself, like a slot's win display: never over the enemies.
        let at = CGPoint(x: reel.position.x, y: reel.position.y)
        // The plaque never grows past the machine, and every number is fitted to its own plate.
        let plW = min(max(maxSize * 3.6, 150 * u), reel.frameSize.width * 0.88)
        let baseSize = maxSize * 0.8, multSize = maxSize * 0.72
        func textWidth(_ text: String, _ size: CGFloat, on n: OutlinedLabel) -> CGFloat {
            Theme.set(n, text, size: size, font: Theme.number, color: Theme.cream, stroke: 6)
            n.setScale(1)
            return n.frame.width
        }
        // The scale that fits a text `w` wide into `room`, never under 12 pt on screen.
        func fitScale(_ w: CGFloat, _ room: CGFloat, _ size: CGFloat) -> CGFloat {
            guard w > room, w > 0 else { return 1 }
            return max(min(1, Theme.minText / max(1, size)), room / w)
        }
        // While counting a number grows from 60% to its full size, never under 12 pt.
        func grown(_ g: CGFloat, _ k: CGFloat, _ size: CGFloat) -> CGFloat { max(g * k, min(k, Theme.minText / max(1, size))) }
        l.removeAllActions(); m.removeAllActions()
        let wTotal = textWidth("\(total)", maxSize, on: l)
        let kTotal = fitScale(wTotal, plW * 0.84, maxSize)
        var kBase: CGFloat = 1, kMult: CGFloat = 1
        if showMult {
            kBase = fitScale(textWidth("\(plan.chipsShown)", baseSize, on: l), plW * 0.38, baseSize)
            kMult = fitScale(textWidth(plan.multText, multSize, on: m), plW * 0.36, multSize)
        }
        // The last punch stays on the plaque too.
        let punch = max(1.05, min(1.25, plW * 0.96 / max(1, wTotal * kTotal)))

        let startSize = showMult ? baseSize : maxSize
        Theme.set(l, "0", size: startSize, font: Theme.number, color: showMult ? Theme.damage : Theme.cream, stroke: 6)
        // Base on the blue half, ×M on the red half (R10: ×1.0 spilled off the plaque onto the reels).
        l.position = showMult ? CGPoint(x: at.x - plW * 0.25, y: at.y) : at
        l.verticalAlignmentMode = .center   // digits centred on the plaque by their own height (they sat on its lower rail)
        l.alpha = 1; l.isHidden = false
        l.setScale(grown(0.6, showMult ? kBase : kTotal, startSize))
        m.isHidden = true
        if let pl = tallyPlaque {
            pl.removeAllActions()
            pl.xScale = 1; pl.yScale = 1
            if let tx = pl.texture { pl.size = CGSize(width: plW, height: plW * tx.size().height / max(1, tx.size().width)) }
            pl.position = CGPoint(x: at.x, y: at.y + maxSize * 0.05)
            // Solid from the first frame: the symbols' own numbers are still fading under it, and a see-through
            // plaque showed them through the count («40» under «67»).
            pl.alpha = 1; pl.isHidden = false
            pl.setScale(0.92)
            pl.run(.scale(to: 1, duration: 0.1))
            // The symbols' own numbers that the plaque (or the tier shout just above it) would cut in half leave at
            // once; the ones clear of it float on (CI frames showed «1» of «10» sticking out from under the plaque).
            let h = pl.size.height / 0.92
            let cover = CGRect(x: at.x - plW / 2 - 4, y: pl.position.y - h / 2 - 4, width: plW + 8, height: h + 8 + maxSize * 0.7)
            for n in reel.children where n.name == "cellpop" {
                let f = n.calculateAccumulatedFrame()
                let c = hud.convert(CGPoint(x: f.midX, y: f.midY), from: reel)
                guard cover.intersects(CGRect(x: c.x - f.width / 2, y: c.y - f.height / 2, width: f.width, height: f.height)) else { continue }
                n.removeAllActions()
                n.run(.sequence([.fadeOut(withDuration: 0.06), .removeFromParent()]))
            }
        }

        var acts: [SKAction] = []
        if showMult {
            let n = plan.baseValues.count
            for (i, v) in plan.baseValues.enumerated() {
                let g = 0.6 + 0.4 * CGFloat(i + 1) / CGFloat(max(1, n))
                acts.append(.run { [weak self] in
                    Theme.set(l, "\(v)", size: baseSize, font: Theme.number, color: Theme.damage, stroke: 6)
                    l.setScale(grown(g, kBase, baseSize))
                    Sound.shared.play(.tick, volume: 0.4, pitch: self?.scorePitch() ?? 1)
                })
                acts.append(.wait(forDuration: plan.baseTime / Double(max(1, n))))
            }
            acts.append(.run { [weak self] in
                guard let self else { return }
                Theme.set(m, plan.multText, size: multSize, font: Theme.number, color: Theme.gold, stroke: 6)
                m.removeAllActions()
                m.position = CGPoint(x: at.x + plW * 0.25, y: at.y)
                // The slam starts only a third bigger, so it stays on its own plate from the first frame.
                m.alpha = 0; m.isHidden = false
                m.setScale(1.35 * kMult)
                let slam = SKAction.group([.fadeIn(withDuration: min(0.06, plan.slam * 0.4)), .scale(to: kMult, duration: plan.slam)])
                slam.timingMode = .easeIn
                let landed = SKAction.run { [weak self] in
                    guard let self else { return }
                    Sound.shared.play(plan.mult >= 3 ? .crit : .heavy, volume: 0.75, pitch: self.scorePitch())
                    Haptics.hit(0.55); FX.shake(self.hud, strength: 5 * self.u, duration: 0.18)
                }
                // It burns away towards the middle but never crosses onto the base's plate.
                let burn = SKAction.group([.moveTo(x: at.x + plW * 0.14, duration: plan.merge), .scale(to: 0.3 * kMult, duration: plan.merge),
                                           .fadeOut(withDuration: plan.merge)])
                m.run(.sequence([slam, landed, .wait(forDuration: plan.hold), burn, .hide()]))
            })
            acts.append(.wait(forDuration: plan.slam + plan.hold + plan.merge))
            // ×M is gone at the very instant the total takes the centre.
            acts.append(.run {
                m.removeAllActions(); m.isHidden = true
                let slide = SKAction.move(to: at, duration: 0.06)
                slide.timingMode = .easeOut
                l.run(slide, withKey: "slide")
            })
        }
        let n = plan.countValues.count
        for (i, v) in plan.countValues.enumerated() {
            let g = 0.6 + 0.4 * CGFloat(i + 1) / CGFloat(max(1, n))
            acts.append(.run { [weak self] in
                Theme.set(l, "\(v)", size: maxSize, font: Theme.number, color: Theme.cream, stroke: 6)
                l.setScale(grown(g, kTotal, maxSize))
                Sound.shared.play(.tick, volume: 0.45, pitch: self?.scorePitch() ?? 1)
            })
            acts.append(.wait(forDuration: plan.countTime / Double(max(1, n))))
        }
        acts.append(.run { [weak self] in
            guard let self else { return }
            Theme.set(l, "\(total)", size: maxSize, font: Theme.number, color: Self.tierColor(t), stroke: 6)
            l.removeAction(forKey: "slide")
            l.position = at
            l.setScale(kTotal)
            l.run(.sequence([.scale(to: punch * kTotal, duration: 0.07), .scale(to: kTotal, duration: 0.12)]), withKey: "punch")
            Director.shared.snapshot("tally")   // CI only: a frame at the instant the total slams (layout check)
            if plan.overkill { self.overkillFlame(at: at, width: plW * 2.0) }   // the ring's hole is 0.54 of the picture: the plate sits inside it
            if t >= 1 {
                // On the plaque's top edge, clear of the number under it (it used to sit on the number's upper half).
                let shoutS = (18 + 6 * CGFloat(t)) * self.u
                let plTop = (self.tallyPlaque.map { $0.position.y + $0.size.height / 2 } ?? at.y + maxSize * 0.7)
                FX.shout(Loc.t("tier.\(t)"), in: self.hud, at: CGPoint(x: at.x, y: max(at.y + maxSize * 0.85, plTop + shoutS * 0.35)), size: shoutS,
                         color: Self.tierColor(t), z: 121, hold: 0.45, maxWidth: self.area.width * 0.5)
            }
            // Decoration: skipped while the phone is hot or saving power.
            if t >= 2, !Director.shared.calm { FX.burst(in: self.hud, at: at, count: 6 + 4 * t, radius: maxSize * 1.4, size: 22 * self.u, z: 119) }
            if t >= 3 { Sound.shared.duck(for: 1.4); Sound.shared.play(.fateFull, volume: 0.8, pitch: 0.8) }
            // The climb ends on its highest note: the chime never lands under the last counting step.
            Sound.shared.play(.chime, volume: 0.6 + 0.1 * Float(t), pitch: max(0.9 + 0.08 * Float(t), self.scorePitch()))
            Haptics.hit(0.3 + 0.15 * CGFloat(t))
            // Personal best hit (kept on the device): a cheap, repeatable dopamine hit and a streamer moment.
            let best = UserDefaults.standard.integer(forKey: "rb.bestHit")
            if total > best && total >= 40 {
                UserDefaults.standard.set(total, forKey: "rb.bestHit")
                // Once per fight, and after the blow has landed: a second record a turn later hid the hit it praised.
                if best > 0, !self.recordShown {
                    self.recordShown = true
                    self.run(.wait(forDuration: 0.9)) { [weak self] in
                        guard let self else { return }
                        FX.shout(Loc.t("record.hit", total), in: self.hud, at: CGPoint(x: self.area.midX, y: self.area.maxY - 80 * self.u),
                                 size: 30 * self.u, color: Theme.gold, z: 122, hold: 0.7, maxWidth: self.area.width * 0.6, banner: "combo_banner")
                        Sound.shared.play(.toll, volume: 0.9)   // no coin rain on a record: the bell alone (it read as a casino payout)
                        if Art.has("badge_record") {
                            let medal = Art.sprite("badge_record", side: 70 * self.u)
                            // At the banner's left end, clear of the foes and their numbers.
                            medal.position = CGPoint(x: self.area.midX - self.area.width * 0.3 - 20 * self.u, y: self.area.maxY - 84 * self.u)
                            medal.zPosition = 123; medal.setScale(2.2); medal.alpha = 0
                            let inn = SKAction.group([.fadeIn(withDuration: 0.12), .scale(to: 1, duration: 0.22)]); inn.timingMode = .easeOut
                            medal.run(.sequence([inn, .rotate(byAngle: 0.08, duration: 0.1), .rotate(byAngle: -0.08, duration: 0.1),
                                                 .wait(forDuration: 1.0), .group([.fadeOut(withDuration: 0.3), .scale(to: 0.8, duration: 0.3)]), .removeFromParent()]))
                            self.hud.addChild(medal)
                            FX.burst(in: self.hud, at: medal.position, count: 14, radius: 90 * self.u, size: 22 * self.u, z: 122)
                        }
                    }
                }
            }
        })
        acts.append(.wait(forDuration: 0.9))
        acts.append(.run { [weak self] in self?.tallyPlaque?.run(.sequence([.fadeOut(withDuration: 0.3), .hide()])) })
        acts.append(.group([.fadeOut(withDuration: 0.3), .moveBy(x: 0, y: 20 * u, duration: 0.3)]))
        acts.append(.hide())
        l.run(.sequence(acts), withKey: "tally")
    }

    /// What a paying symbol shows over its cell.
    private static func popText(_ e: Effect, scale: Int) -> (text: String, color: UIColor)? {
        if e.damage + e.aoe > 0 { return ("\((e.damage + e.aoe) * scale)", Theme.damage) }
        if e.block > 0 { return ("\(e.block)", Theme.block) }
        if e.heal > 0 { return ("+\(e.heal)", Theme.heal) }
        if e.gold > 0 { return ("\(e.gold)", Theme.gold) }
        if e.poison > 0 { return ("\(e.poison * scale)", Theme.poison) }
        if e.burn > 0 { return ("\(e.burn * scale)", Theme.burn) }
        if e.selfDamage > 0 { return ("-\(e.selfDamage)", Theme.damage) }
        return nil
    }

    /// One line lights up: its tiles, the line itself and its multiplier. The ×N stands on the machine's frame
    /// beside the line (a row: the left or right post, a column: the top beam), fitted to it, so it never lands on
    /// a symbol's own number or on the turn's total (R11: «duplicated numbers»).
    private func lightCombo(_ combo: Combo, sparks: Bool) {
        guard !combo.cells.isEmpty else { return }
        for (j, c) in combo.cells.enumerated() {
            let p = reel.center(c)
            run(.sequence([.wait(forDuration: Double(j) * 0.025), .run { [weak self] in
                guard let self else { return }
                FX.bloom("tile_highlight", in: self.reel, at: p, side: self.reel.cw * 1.2, z: 8, duration: 0.55, peak: 0.95)
                self.reel.symbolSprite(c)?.run(.sequence([.scale(to: 1.28, duration: 0.08), .scale(to: 1, duration: 0.14)]))
                // Decoration: skipped while the phone is hot or saving power.
                if sparks, !Director.shared.calm { FX.burst(in: self.reel, at: p, count: 3, radius: self.reel.cw * 0.6, size: 18 * self.u, z: 45) }
            }]))
        }
        let mid = combo.cells.map { reel.center($0) }.reduce(CGPoint.zero, +) / CGFloat(combo.cells.count)
        if let a = combo.cells.first, let b = combo.cells.last, combo.cells.count > 1 {
            let pa = reel.center(a), pb = reel.center(b)
            let d = hypot(pb.x - pa.x, pb.y - pa.y)
            FX.flipbook("vfx_combo_line", in: reel, at: mid, width: d + reel.cw * 1.2, z: 46, frameTime: 0.06,
                        rotation: atan2(pb.y - pa.y, pb.x - pa.x))
        }
        let mult = combo.multiplier.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(combo.multiplier))" : String(format: "%.1f", combo.multiplier)
        let w = reel.window
        var at = CGPoint(x: mid.x, y: w.maxY + reel.ch * 0.42)
        var rise: CGFloat = 8
        if !combo.isColumn {
            let firstCol = combo.cells.map { $0.col }.min() ?? 0
            // Out on the post and the gears beside it: clear of the cells and of the widest tally plaque.
            at = CGPoint(x: firstCol == 0 ? w.minX - reel.cw * 0.8 : w.maxX + reel.cw * 0.8, y: mid.y)
            rise = 14
        }
        FX.number("×\(mult)", in: reel, at: at, size: 24 * u, color: Theme.gold, z: 50, rise: rise, maxWidth: reel.cw)
    }

    // MARK: «Blocked N» pops

    /// One «Blocked N» per place (the hero, each enemy), made once and reused. Block taken by several blows in a
    /// row counts up in the same pop instead of stacking a second one on it (R11: two «Blocked 3» on one spot).
    /// It has one size in every language and stays put, so other numbers step around it.
    private var blockPops: [String: OutlinedLabel] = [:]
    private var blockPopTotals: [String: Int] = [:]

    private func blockedPop(_ key: String, add: Int, at p: CGPoint, leftAligned: Bool) {
        guard add > 0 else { return }
        let size = 15 * u
        let l: OutlinedLabel
        var live = false
        if let old = blockPops[key], old.parent != nil {
            l = old
            live = old.action(forKey: "pop") != nil
        } else {
            l = Theme.label("", size: size, color: Theme.block, stroke: 3)
            l.zPosition = 86
            stage.addChild(l)
            blockPops[key] = l
        }
        let total = (live ? (blockPopTotals[key] ?? 0) : 0) + add
        blockPopTotals[key] = total
        l.removeAction(forKey: "pop")
        l.horizontalAlignmentMode = leftAligned ? .left : .center
        Theme.set(l, Loc.t("blocked", total), size: size, color: Theme.block, stroke: 3)
        // The room holds the longest translation at full size on every phone; the fit is only a safety net.
        Theme.fit(l, width: area.width * 0.3)
        let k = l.xScale
        let w = l.frame.width, h = size * 1.2
        if !live {
            // A new pop takes its place once: on screen, under the top bar, clear of every other «Blocked».
            let top = stage.convert(CGPoint(x: 0, y: area.maxY - 50 * u), from: self).y - h / 2 - 2 * u
            let minX = stage.convert(CGPoint(x: area.minX + 16, y: 0), from: self).x
            let maxX = stage.convert(CGPoint(x: area.maxX - 16, y: 0), from: self).x
            var q = CGPoint(x: p.x, y: min(p.y, top))
            if leftAligned { q.x = max(minX, min(q.x, maxX - w)) } else { q.x = max(minX + w / 2, min(q.x, maxX - w / 2)) }
            for _ in 0..<4 {
                let r = CGRect(x: leftAligned ? q.x : q.x - w / 2, y: q.y - h / 2, width: w, height: h)
                let clash = blockPops.contains { other in
                    other.key != key && other.value.parent != nil && other.value.action(forKey: "pop") != nil
                        && other.value.frame.insetBy(dx: -4, dy: -2).intersects(r)
                }
                if !clash { break }
                q.y -= h
            }
            l.position = q
            l.alpha = 0
        }
        // Rising numbers («-12», «37») step around the pop while it is on screen.
        FX.reserve(in: stage, at: CGPoint(x: leftAligned ? l.position.x + w / 2 : l.position.x, y: l.position.y), width: w, height: h, seconds: 1.4)
        l.isHidden = false
        l.setScale(live ? 1.25 * k : 0.2 * k)
        let pop = SKAction.group([.fadeIn(withDuration: 0.05), .scale(to: live ? k : 1.2 * k, duration: 0.1)])
        l.run(.sequence([pop, .scale(to: k, duration: 0.08), .wait(forDuration: 0.8), .fadeOut(withDuration: 0.3), .hide()]), withKey: "pop")
        Director.shared.snapshot("blockpop")   // CI only: a frame while the pop is at full size (layout check)
    }

    private func play(result: SpinResult, before: Battle, after: Battle) {
        var steps: [SKAction] = []
        let reelNow = before.reel
        let combos = result.combos
        let mega = combos.count >= 3 || combos.contains { $0.multiplier >= 5 }
        turnTotal = 0
        scoreStep = 0; tallyBoomed = false
        // Streak: consecutive turns with at least one line. Shown from the 2nd turn on.
        streak = result.combos.isEmpty ? 0 : streak + 1
        // A dry Strike is never silent: an ember of Fate flies from the machine into the tube.
        if result.combos.isEmpty {
            run(.wait(forDuration: 0.35)) { [weak self] in
                guard let self else { return }
                let from = self.convert(self.reel.position, from: self.reel.parent ?? self)
                let to = self.convert(CGPoint.zero, from: self.fateMask)
                let ember = Art.sprite(Art.has("vfx_spark") ? "vfx_spark" : "fx_glow", side: 34 * self.u)
                ember.blendMode = .add; ember.color = Theme.fate; ember.colorBlendFactor = 0.6
                ember.position = from; ember.zPosition = 95
                self.addChild(ember)
                ember.run(.sequence([.group([.move(to: CGPoint(x: to.x, y: to.y + 40 * self.u), duration: 0.45), .scale(to: 0.6, duration: 0.45)]),
                                     .fadeOut(withDuration: 0.15), .removeFromParent()]))
                FX.shout(Loc.t("dry.fate", Battle.dryFate), in: self, at: CGPoint(x: from.x, y: from.y + self.reel.frameSize.height * 0.55),
                         size: 20 * self.u, color: Theme.fate, hold: 0.3, maxWidth: self.area.width * 0.4)
                // Hit numbers over a foe standing just above the machine step around this line (zh/de frames: «200» on it).
                let lineAt = self.stage.convert(CGPoint(x: from.x, y: from.y + self.reel.frameSize.height * 0.55), from: self)
                FX.reserve(in: self.stage, at: lineAt, width: self.area.width * 0.3, height: 26 * self.u, seconds: 0.9)
                Sound.shared.play(.tick, volume: 0.7)
            }
        }
        if streak >= 2 {
            let n = streak
            run(.wait(forDuration: 0.25)) { [weak self] in
                guard let self else { return }
                FX.shout(Loc.t("streak", n), in: self, at: CGPoint(x: self.area.midX, y: self.area.maxY - 74 * self.u),
                         size: min(30, 18 + CGFloat(n) * 2) * self.u, color: n >= 4 ? Theme.gold : Theme.cream, hold: 0.35,
                         maxWidth: self.area.width * 0.4)
                if n >= 4 { Sound.shared.play(.fateFull, volume: 0.5) }
            }
        }

        // The turn's number is planned before anything plays: the tally and the wait before the hero's swing read
        // the same plan, and its texts are drawn ahead while the symbols pay out.
        let turnDamage = after.events.reduce(0) { acc, e in if case .hit(_, let a, _, _) = e { return acc + a }; return acc }
        var plan: TallyPlan? = nil
        if turnDamage > 0 {
            let foe = before.enemies.first(where: { $0.id == before.target && $0.isAlive }) ?? before.enemies.first(where: { $0.isAlive })
            let foeHP = foe?.hp ?? 0
            let foeID = foe?.id ?? -1
            // «Beats the foe»: the blows of this turn that land on the target take all the HP it has left.
            let onFoe = after.events.reduce(0) { acc, e in if case .hit(let id, let a, _, _) = e, id == foeID { return acc + a }; return acc }
            var p = planTally(total: turnDamage, chips: result.baseDamage, targetHP: foeHP)
            p.overkill = foeHP > 0 && onFoe >= foeHP
            warmTally(p)
            plan = p
        }
        let showMult = plan?.showMult ?? false
        let big = showMult || combos.count >= 2 || mega

        // What each paying symbol shows over its cell, left to right.
        let paying = result.perCell.filter { !$0.value.isEmpty }.sorted { ($0.key.col, $0.key.row) < ($1.key.col, $1.key.row) }
        var pops: [(cell: Cell, text: String, color: UIColor)] = []
        for item in paying {
            if let t = Self.popText(item.value, scale: after.numberScale) { pops.append((cell: item.key, text: t.text, color: t.color)) }
        }
        // The payout fits a fixed window (0.45 s on a big turn, 0.30 s on a small one) however many symbols pay.
        let popWindow: TimeInterval = big ? 0.45 : 0.30
        let popGap: TimeInterval = pops.isEmpty ? 0 : min(0.045, (popWindow - 0.1) / Double(pops.count))
        var popsTime: TimeInterval = pops.isEmpty ? 0 : min(popWindow, 0.1 + Double(pops.count) * popGap)
        let popEvery = popGap < 0.03 ? 2 : 1   // a dense payout sounds every second pop
        // At most two line beats: the first line alone, every other line together.
        var beats: [[Combo]] = []
        if combos.count <= 2 { beats = combos.map { [$0] } } else { beats = [[combos[0]], Array(combos.dropFirst())] }
        let lineShout = combos.count >= 2 || mega
        let setShout = !result.setsFired.isEmpty
        // The set shout and the line shout use the same place above the machine, one after the other.
        if setShout && lineShout { popsTime = max(popsTime, 0.62) }
        // The pitch climbs through every scoring step of the turn and tops out at the total (never above 1.3).
        var soundSteps = (pops.count + popEvery - 1) / popEvery + beats.count
        if let plan { soundSteps += plan.baseValues.count + plan.countValues.count + (plan.showMult ? 1 : 0) }
        scoreRise = min(0.03, 0.32 / Float(max(1, soundSteps)))
        // Shouts stand just above the machine, as plain words: the turn's number owns the middle of it, and a
        // banner there would cover the foes' feet.
        let shoutAt = CGPoint(x: reel.position.x, y: reel.position.y + reel.frameSize.height * 0.5 + 22 * u)

        // 1. Each symbol pays out, left to right (the "counting" moment). One number per cell, fitted to the cell.
        if setShout {
            // A dry Strike has its own line over the machine's top («+N Fate»): the set shout stands a row higher then.
            let setAt = combos.isEmpty ? CGPoint(x: shoutAt.x, y: shoutAt.y + 30 * u) : shoutAt
            steps.append(.run { [weak self] in
                guard let self else { return }
                FX.shout(Loc.t("set"), in: self.hud, at: setAt, size: 26 * self.u, color: Theme.fate, hold: lineShout ? 0.15 : 0.3,
                         maxWidth: self.reel.frameSize.width * 0.8)
                Sound.shared.play(.sparkle, volume: 0.8)
            })
        }
        if !pops.isEmpty {
            steps.append(.run { [weak self] in
                guard let self else { return }
                for (k, pop) in pops.enumerated() {
                    let p = self.reel.center(pop.cell)
                    self.run(.sequence([.wait(forDuration: Double(k) * popGap), .run { [weak self] in
                        guard let self else { return }
                        self.reel.symbolSprite(pop.cell)?.run(.sequence([.scale(to: 1.15, duration: 0.05), .scale(to: 1, duration: 0.09)]))
                        FX.number(pop.text, in: self.reel, at: CGPoint(x: p.x, y: p.y + self.reel.ch * 0.18), size: 22 * self.u, color: pop.color,
                                  z: 48, rise: 22, maxWidth: self.reel.cw * 0.9, dodge: false, tag: "cellpop")
                        if k % popEvery == 0 { Sound.shared.play(.pop, volume: 0.55, pitch: self.scorePitch()) }
                    }]))
                }
                Haptics.tick()
            })
        }
        if popsTime > 0 { steps.append(.wait(forDuration: popsTime)) }

        // 2. The lines light up: 180 ms a beat, two beats at most.
        for (i, beat) in beats.enumerated() {
            steps.append(.run { [weak self] in
                guard let self else { return }
                for combo in beat { self.lightCombo(combo, sparks: beat.count <= 2) }
                Sound.shared.play(.chime, volume: 0.85, pitch: self.scorePitch())
                if i == 0 && lineShout {
                    let p = self.reel.position
                    if mega {
                        FX.flipbook("vfx_mega_combo", in: self.stage, at: p, width: self.reel.frameSize.width * 1.1, z: 62, frameTime: 0.07)
                        FX.bloom("vfx_rays", in: self.stage, at: p, side: self.reel.frameSize.width * 1.5, z: 9, duration: 1.0, spin: 0.8)
                        // Decoration: skipped while the phone is hot or saving power.
                        if !Director.shared.calm { FX.burst(in: self.stage, at: p, count: 26, radius: self.reel.frameSize.width * 0.6, size: 30 * self.u, z: 60) }
                    }
                    FX.shout(mega ? Loc.t("mega") : "\(Loc.t("combo")) ×\(combos.count)", in: self.hud, at: shoutAt,
                             size: (mega ? 34 : 28) * self.u, color: mega ? Theme.fate : Theme.gold, hold: 0.35,
                             maxWidth: self.reel.frameSize.width * 0.8)
                    FX.shake(self.stage, strength: (mega ? 9 : 5) * self.u, duration: 0.35)
                    Haptics.hit(mega ? 1 : 0.6); Sound.shared.play(mega ? .mega : .sparkle); if mega { Sound.shared.duck(for: 1.8) }
                } else {
                    FX.shake(self.stage, strength: (2 + CGFloat(i) * 1.5) * self.u, duration: 0.2)
                    Haptics.hit(0.35 + 0.15 * CGFloat(i))
                }
            })
            steps.append(.wait(forDuration: 0.18))
        }

        // 2b. The big number of the turn counts up over the machine (the Balatro moment). The hero starts the swing
        // at 80% of the count, so the blow lands as the total slams. Events that play before the first blow
        // (the hero's own gains) take their time out of that wait.
        if let plan {
            steps.append(.run { [weak self] in self?.tally(plan) })
            var leadIn: TimeInterval = 0
            scan: for ev in after.events {
                switch ev {
                case .selfHurt: leadIn += 0.3
                case .playerGain(let block, let heal, let gold, _): leadIn += block + heal + gold > 0 ? 0.3 : 0.05
                case .hit: break scan
                default: break
                }
            }
            steps.append(.wait(forDuration: max(0.02, plan.swingAt - leadIn)))
        }

        // 3. Hero strikes, then every event plays in order.
        let vfx = dominantVFX(result, reel: reelNow)
        let total = result.total
        var heroStruck = false
        squadActIndex = [:]
        for ev in after.events {
            switch ev {
            case .combo, .setBonus, .ultimate: continue
            case .selfHurt(let n):
                steps.append(.run { [weak self] in
                    guard let self else { return }
                    self.shownHP -= n; self.refreshHUD(animated: true); self.hero.hurt()
                    FX.number("-\(n)", in: self.stage, at: self.heroHead, size: 24 * self.u, color: Theme.damage)
                })
                steps.append(.wait(forDuration: 0.3))
            case .playerGain(let block, let heal, let gold, let fate):
                steps.append(.run { [weak self] in
                    guard let self else { return }
                    if block > 0 {
                        self.shownBlock += block; self.hero.guardUp()
                        Sound.shared.play(.shield, volume: 0.8)
                        FX.number("+\(block)", in: self.stage, at: self.heroHead, size: 24 * self.u, color: Theme.block)
                        FX.flipbook("vfx_shield", in: self.stage, at: self.heroChest, width: self.hero.height * 1.5, z: 26, frameTime: 0.07)
                    }
                    if heal > 0 {
                        self.shownHP += heal
                        Sound.shared.play(.heal, volume: 0.8)
                        FX.flipbook("vfx_heal", in: self.stage, at: self.heroChest, width: self.hero.height * 1.6, z: 26)
                        FX.number("+\(heal)", in: self.stage, at: self.heroHead + CGPoint(x: 20 * self.u, y: 0), size: 24 * self.u, color: Theme.heal, delay: 0.1)
                    }
                    if gold > 0 {
                        let from = self.reel.position
                        let to = self.goldIcon.position
                        let n = min(14, max(3, gold / 2))
                        var left = gold
                        FX.coins(in: self.hud, from: from, to: to, count: n, side: 24 * self.u) {
                            let step = max(1, Int((Double(left) / Double(max(1, n))).rounded(.up)))
                            let add = min(left, step); left -= add
                            self.shownGold += add
                            self.refreshGold()
                            self.goldIcon.run(.sequence([.scale(to: 1.3, duration: 0.05), .scale(to: 1, duration: 0.08)]))
                            Haptics.tick(); Sound.shared.play(.coins, volume: 0.6)
                        }
                    }
                    if fate > 0 {
                        self.shownFate = min(Battle.fateMax, self.shownFate + fate)
                        FX.flipbook("vfx_luck", in: self.hud, at: self.fateFrame.position, width: self.fateFrame.size.height * 0.9, z: 30, frameTime: 0.06)
                    }
                    self.refreshHUD(animated: true)
                })
                steps.append(.wait(forDuration: block + heal + gold > 0 ? 0.3 : 0.05))
            case .hit(let id, let amount, let blocked, let aoe):
                let first = !heroStruck
                heroStruck = true
                steps.append(.run { [weak self] in
                    guard let self, let v = self.enemyViews[id] else { return }
                    let doHit = {
                        let p = v.hitPoint
                        if aoe { FX.flipbook("vfx_fire_explosion", in: self.stage, at: p, width: v.height * 1.7, z: 60) }
                        else { FX.flipbook(vfx, in: self.stage, at: p, width: v.height * (vfx == "vfx_lightning" ? 1.9 : 1.6), z: 60) }
                        FX.flipbook("vfx_hit_spark", in: self.stage, at: p + CGPoint(x: -v.height * 0.12, y: 0), width: v.height * 0.9, z: 61, frameTime: 0.045)
                        v.takeHit(amount)
                        self.bumpTotal(amount)
                        let rel = amount / max(1, self.battle.numberScale)
                        let tier = Self.tier(rel)
                        // Grows without a ceiling you can feel: 10 → 37 pt, 100 → 69, 1000 → 119 (was capped at 64 from 48 dmg on).
                        let size = min(124, 30 + 16 * log2(1 + CGFloat(rel) / 20) + 5 * log10(CGFloat(max(1, self.battle.numberScale)))) * self.u
                        // The number pops beside the body, on the hero's side, and rises clear of the HP bar.
                        let numAt = CGPoint(x: p.x - v.height * 0.42, y: p.y)
                        FX.number("\(amount)", in: self.stage, at: numAt, size: size, color: Self.tierColor(tier), z: 85, rise: 34,
                                  maxY: self.stage.convert(CGPoint(x: 0, y: self.area.maxY - 50 * self.u), from: self).y)
                        // CI only: the App Store battle shot is the moment a hit lands (the timer's frames fall between hits).
                        if Director.shared.shot?.hasPrefix("store_") == true {
                            self.run(.wait(forDuration: 0.22)) { Director.shared.snapshot("hit") }
                        }
                        if blocked > 0 { self.blockedPop("e\(id)", add: blocked, at: numAt + CGPoint(x: 0, y: -size * 0.9), leftAligned: false) }
                        FX.burst(in: self.stage, at: p, count: min(14, 4 + rel / 3), radius: v.height * 0.5, size: 22 * self.u, z: 62)
                        let shakes: [CGFloat] = [3, 5, 8, 12, 18], times = [0.2, 0.25, 0.3, 0.4, 0.55]
                        FX.shake(self.stage, strength: shakes[tier] * self.u, duration: times[tier])
                        Haptics.hit([0.4, 0.6, 0.8, 1, 1][tier]); Sound.shared.play(Sfx.hit(heavy: tier >= 1), pitch: tier >= 2 ? 0.85 : (tier == 1 ? 0.95 : 1.05))
                        // A low second layer: the boom. Not twice when the tally has just played its own.
                        if tier >= 3 && !self.tallyBoomed { Sound.shared.play(.boom, volume: 0.95) }
                        if tier >= 1 && (first || tier >= 3) {
                            self.hitStop(first ? [0, 0.04, 0.06, 0.08, 0.09][tier] : 0.05)
                            if tier >= 2 { FX.bloom("vfx_rays", in: self.stage, at: p, side: v.height * (2.2 + 0.4 * CGFloat(tier)), z: 58, duration: 0.6, spin: 0.6) }
                        }
                        if first && tier >= 4 && !UIAccessibility.isReduceMotionEnabled {
                            // Cataclysm: the world slows for a breath.
                            if !self.rushing { self.stage.speed = 0.4 }
                            self.run(.wait(forDuration: 0.35)) { [weak self] in self?.stage.speed = 1 }
                        }
                    }
                    if first { self.hero.attack(toward: v.position.x - self.hero.position.x, impact: doHit) } else { doHit() }
                })
                steps.append(.wait(forDuration: first ? 0.42 : 0.16))
            case .statusApplied(let id, let poison, let burn, let weaken):
                steps.append(.run { [weak self] in
                    guard let self, let v = self.enemyViews[id] else { return }
                    if poison > 0 { FX.number("+\(poison)", in: self.stage, at: v.headPoint + CGPoint(x: -18 * self.u, y: -10 * self.u), size: 16 * self.u, color: Theme.poison) }
                    if burn > 0 { FX.flipbook("vfx_fire_explosion", in: self.stage, at: v.hitPoint, width: v.height, z: 60); FX.number("+\(burn)", in: self.stage, at: v.headPoint + CGPoint(x: 18 * self.u, y: -10 * self.u), size: 16 * self.u, color: Theme.burn) }
                    if weaken > 0 { FX.number("-\(weaken)", in: self.stage, at: v.headPoint, size: 16 * self.u, color: Theme.cream) }
                    if let s = self.battle.enemies.first(where: { $0.id == id }) { v.update(s, animated: false) }
                    Sound.shared.play(burn > 0 ? .hitMed : .hex, volume: 0.55, pitch: poison > 0 ? 1.2 : 1)
                })
                steps.append(.wait(forDuration: 0.15))
            case .allyAct(let ally, let twice):
                steps.append(.run { [weak self] in
                    guard let self else { return }
                    let idxs = self.battle.allies.indices.filter { self.battle.allies[$0].id == ally && $0 < self.squadViews.count }
                    guard !idxs.isEmpty else { return }
                    let n = self.squadActIndex[ally, default: 0]
                    self.squadActIndex[ally] = n + 1
                    let v = self.squadViews[idxs[n % idxs.count]]
                    let a = self.battle.allies[idxs[n % idxs.count]]
                    let atk = "\(a.id.art)_attack"
                    let idle = v.texture
                    if a.cls == nil, Art.has(atk) { v.texture = Art.tex(atk) }
                    let lunge = SKAction.sequence([.moveBy(x: 44 * self.u, y: 6 * self.u, duration: 0.09), .wait(forDuration: 0.12),
                                                   .moveBy(x: -44 * self.u, y: -6 * self.u, duration: 0.18)])
                    v.run(.sequence([lunge, .run { v.texture = idle }]))
                    Sound.shared.play(.slash, volume: 0.6, pitch: 1.1 + Float(n % 3) * 0.08)
                    if twice { FX.shout("x2", in: self.hud, at: v.position + CGPoint(x: 0, y: v.size.height * 1.15), size: 24 * self.u, hold: 0.2, maxWidth: 200) }
                })
                steps.append(.wait(forDuration: 0.16))
            case .summon(let ally, let level, let rarity, let new):
                steps.append(.run { [weak self] in
                    guard let self else { return }
                    let name = Loc.t("ally.\(ally.rawValue)")
                    if level == 0 {
                        FX.shout(Loc.t("squad.full"), in: self.hud, at: self.heroHead + CGPoint(x: 0, y: 30 * self.u), size: 20 * self.u, color: Theme.gold, hold: 0.4, maxWidth: self.area.width * 0.4)
                        return
                    }
                    let idx = self.battle.allies.lastIndex { $0.id == ally && $0.level == level } ?? (self.battle.allies.count - 1)
                    // 1.0.2 (S1): the fighter visibly comes OUT of the loom. A copy flies from the reels to the slot
                    // on an arc in 0.28 s (inside this step's 0.55 s), and the standing fighter appears as it lands.
                    self.squadEntryDelay = 0.26
                    self.refreshSquad(fresh: idx); self.layoutEnemies(animated: true)
                    self.squadEntryDelay = 0
                    let (p, h) = self.squadSlot(idx)
                    self.flyFromLoom(art: Art.has(self.battle.allies[safe: idx]?.art ?? "") ? self.battle.allies[idx].art : ally.art, to: p, height: h)
                    let c = p + CGPoint(x: 0, y: h * 0.2)
                    if Art.has("vfx_summon_1") { FX.flipbook("vfx_summon", in: self.stage, at: c, width: h * 1.6, z: 18, frameTime: 0.12) }
                    else { FX.bloom("vfx_rays", in: self.stage, at: c, side: h * 1.5, z: 18, duration: 0.7, spin: 1) }
                    FX.rune(in: self.stage, at: c, side: h * 0.9, z: 19)
                    FX.smoke(in: self.stage, at: p, side: h * 0.8, z: 22, count: 2)
                    FX.burst(in: self.stage, at: p + CGPoint(x: 0, y: h * 0.5), count: new ? 14 : 10, radius: h * 0.7, size: 18 * self.u, z: 21, color: Theme.gold)
                    let text = new ? Loc.t("squad.join", name) : Loc.t("squad.merge", String(repeating: "★", count: level), name)
                    FX.shout(text, in: self.hud, at: p + CGPoint(x: 40 * self.u, y: h + 30 * self.u), size: 20 * self.u, color: Theme.gold, hold: 0.55, maxWidth: self.area.width * 0.45)
                    // Summon = a door of light opening; merge = a rising pop + chime that climbs with each ★.
                    if new { Sound.shared.play(.summon, volume: 0.9); Sound.shared.play(.open, volume: 0.5) }
                    else { Sound.shared.play(.mergeUp, volume: 0.8, pitch: 0.92 + 0.1 * Float(level)); Sound.shared.play(.chime, volume: 0.7, pitch: 0.95 + 0.12 * Float(level)) }
                    Haptics.hit(new ? 0.7 : 0.5)
                    if rarity >= 1 && new {
                        // The jackpot moment: golden 5%, starborn 0.5% (odds rise with every plain summon).
                        let star = rarity == 2
                        self.run(.wait(forDuration: 0.3)) { [weak self] in
                            guard let self else { return }
                            if star {
                                // The rarest summon gets its own 0.8 s cut-in (a tap skips it).
                                self.starbornCutIn(art: ally.art, text: Loc.t("squad.starborn", name))
                                Sound.shared.duck(for: 1.8); Sound.shared.play(.toll); Sound.shared.play(.fateFull); Sound.shared.play(.victory, volume: 1)
                                Haptics.hit(1)
                                return
                            }
                            FX.bloom("vfx_rays", in: self.hud, at: CGPoint(x: self.area.midX, y: self.area.midY + 40 * self.u), side: self.area.width * (star ? 0.9 : 0.6), z: 110, duration: star ? 1.8 : 1.1, spin: 1.2, peak: 0.9)
                            FX.shout(Loc.t(star ? "squad.starborn" : "squad.golden", name), in: self.hud, at: CGPoint(x: self.area.midX, y: self.area.midY + 60 * self.u),
                                     size: (star ? 40 : 32) * self.u, color: star ? UIColor(red: 0.75, green: 0.9, blue: 1, alpha: 1) : Theme.gold, z: 121, hold: star ? 1.1 : 0.7,
                                     maxWidth: self.area.width * 0.7, banner: "combo_banner")
                            FX.burst(in: self.hud, at: CGPoint(x: self.area.midX, y: self.area.midY + 40 * self.u), count: star ? 50 : 26, radius: self.area.width * 0.35, size: 26 * self.u, z: 111, color: Theme.gold)
                            if star { Sound.shared.duck(for: 1.8); Sound.shared.play(.toll); Sound.shared.play(.fateFull); Sound.shared.play(.victory, volume: 1) } else { Sound.shared.duck(for: 1.0); Sound.shared.play(.crit, volume: 0.9); Sound.shared.play(.coins, volume: 0.9, pitch: 1.1); Sound.shared.play(.chime, volume: 0.8, pitch: 1.25) }
                            Haptics.hit(1)
                        }
                    }
                })
                steps.append(.wait(forDuration: rarity >= 1 && new ? (rarity == 2 ? 1.8 : 1.1) : 0.55))   // star-born: 0.3 + a 1.5 s cut-in
            case .evolved(_, let into):
                steps.append(.run { [weak self] in
                    guard let self else { return }
                    let p = self.reel.position
                    FX.flipbook("vfx_evolve", in: self.stage, at: p, width: self.reel.frameSize.width * 0.6, z: 70)
                    FX.bloom("vfx_rays", in: self.stage, at: p, side: self.reel.frameSize.width, z: 64, duration: 1.0, spin: 0.8)
                    let s = Art.sprite(Catalog.symbol(into).art, side: self.reel.cw * 1.6)
                    s.position = p; s.zPosition = 72; s.setScale(0.1)
                    self.stage.addChild(s)
                    s.run(.sequence([.scale(to: 1.1, duration: 0.25), .scale(to: 1, duration: 0.1), .wait(forDuration: 0.6),
                                     .group([.fadeOut(withDuration: 0.25), .scale(to: 0.5, duration: 0.25)]), .removeFromParent()]))
                    Sound.shared.play(.evolve)
                    FX.shout(Loc.t("evolved"), in: self.hud, at: p + CGPoint(x: 0, y: self.reel.cw * 1.1), size: 34 * self.u, color: Theme.gold, hold: 0.6, maxWidth: self.reel.frameSize.width)
                    Haptics.hit(0.9)
                })
                steps.append(.wait(forDuration: 1.2))
            case .burnTick(let id, let amount), .poisonTick(let id, let amount):
                let isBurn: Bool = { if case .burnTick = ev { return true } else { return false } }()
                steps.append(.run { [weak self] in
                    guard let self, let v = self.enemyViews[id] else { return }
                    v.takeHit(amount)
                    Sound.shared.play(.hitMed2, volume: 0.45, pitch: isBurn ? 0.9 : 1.25)
                    FX.number("\(amount)", in: self.stage, at: v.headPoint, size: 22 * self.u, color: isBurn ? Theme.burn : Theme.poison)
                })
                steps.append(.wait(forDuration: 0.3))
            case .enemyDied(let id):
                steps.append(.run { [weak self] in
                    guard let self, let v = self.enemyViews[id] else { return }
                    FX.smoke(in: self.stage, at: v.position, side: v.calculateAccumulatedFrame().height * 0.7, z: v.zPosition + 1)
                    v.die(in: self.stage)
                    let boss = self.battle.enemies.first(where: { $0.id == id })?.def.tier == .boss
                    if boss {
                        // A boss falls with its own stinger: the music steps back, a heavy blow, the mega chord.
                        Sound.shared.duck(for: 2.6)
                        self.hitStop(0.22)
                        Sound.shared.play(.hitHeavy); Sound.shared.play(.mega); Sound.shared.play(.crumble)
                        FX.shake(self.stage, strength: 14 * self.u)
                        Haptics.hit(1)
                    } else {
                        self.hitStop(0.06)
                        Sound.shared.play(.enemyDie); Sound.shared.play(.crumble, volume: 0.6)
                        FX.shake(self.stage, strength: 7 * self.u)
                        Haptics.hit(0.9)
                    }
                })
                steps.append(.wait(forDuration: 0.4))
            case .overkill:
                steps.append(.run { [weak self] in
                    guard let self else { return }
                    let p = CGPoint(x: self.size.width * 0.72, y: self.size.height * 0.6)
                    // Overkill is a payoff: banner, rays, a shower of sparks and a heavy beat.
                    FX.bloom("vfx_rays", in: self.hud, at: p, side: 300 * self.u, z: 9, duration: 0.9, spin: 1.0, peak: 0.8)
                    FX.shout(Loc.t("overkill"), in: self.hud, at: p, size: 40 * self.u, color: Theme.damage, hold: 0.5, maxWidth: self.area.width * 0.45, banner: "combo_banner")
                    FX.burst(in: self.hud, at: p, count: 22, radius: 160 * self.u, size: 26 * self.u, z: 12)
                    FX.shake(self.stage, strength: 7 * self.u, duration: 0.3)
                    self.hitStop(0.12)
                    Haptics.hit(1); Sound.shared.play(.hitHeavy2, pitch: 0.85); Sound.shared.play(.stone, volume: 0.7, pitch: 0.8)
                })
                steps.append(.wait(forDuration: 0.5))
            case .enemyAttack(let id, let amount, let blocked):
                steps.append(.run { [weak self] in
                    guard let self, let v = self.enemyViews[id] else { return }
                    v.strike(toward: 64 * self.u) {
                        self.shownBlock = max(0, self.shownBlock - blocked)
                        self.shownHP -= amount
                        if amount > 0 {
                            self.hero.hurt()
                            FX.flipbook("vfx_slash", in: self.stage, at: self.heroChest, width: self.hero.height * 1.4, z: 60, rotation: .pi)
                            FX.number("-\(amount)", in: self.stage, at: self.heroHead, size: min(56, 24 + CGFloat(amount)) * self.u, color: Theme.damage)
                            FX.shake(self.stage, strength: min(12, 3 + CGFloat(amount) * 0.3) * self.u)
                            Haptics.hit(min(1, 0.4 + CGFloat(amount) / 25)); Sound.shared.play(.slash, volume: 0.8); Sound.shared.play(Sfx.hit(heavy: amount >= 10), pitch: 0.85)
                        } else {
                            self.hero.guardUp(); Sound.shared.play(.block, volume: 0.8)
                        }
                        if blocked > 0 {
                            // Several attackers in one turn: one «Blocked N» that counts up, beside the head and
                            // clear of the «-N» rising over it.
                            let dmgSize = min(56, 24 + CGFloat(amount)) * self.u
                            let dmgHalf = amount > 0 ? CGFloat("-\(amount)".count) * dmgSize * 0.3 : 0
                            self.blockedPop("hero", add: blocked, at: self.heroHead + CGPoint(x: max(28 * self.u, dmgHalf + 8 * self.u), y: 18 * self.u),
                                            leftAligned: true)
                        }
                        self.refreshHUD(animated: true)
                    }
                })
                steps.append(.wait(forDuration: 0.6))
            case .enemyBlock(let id, let amount):
                steps.append(.run { [weak self] in
                    guard let self, let v = self.enemyViews[id] else { return }
                    FX.flipbook("vfx_shield", in: self.stage, at: v.hitPoint, width: v.height * 1.3, z: 40, frameTime: 0.07)
                    Sound.shared.play(.shield, volume: 0.6, pitch: 0.9)
                    FX.number("+\(amount)", in: self.stage, at: v.headPoint, size: 20 * self.u, color: Theme.block)
                })
                steps.append(.wait(forDuration: 0.35))
            case .enemyBuff(let id, let amount):
                steps.append(.run { [weak self] in
                    guard let self, let v = self.enemyViews[id] else { return }
                    FX.bloom("status_strength", in: self.stage, at: v.hitPoint, side: v.height * 0.6, z: 40, duration: 0.5, peak: 0.7)
                    FX.number("+\(amount)", in: self.stage, at: v.headPoint, size: 20 * self.u, color: Theme.damage)
                    Sound.shared.play(.heavy, volume: 0.5, pitch: 0.7)
                })
                steps.append(.wait(forDuration: 0.35))
            case .enemyHeal(let id, let amount):
                steps.append(.run { [weak self] in
                    guard let self, let v = self.enemyViews[id] else { return }
                    v.heal(amount); Sound.shared.play(.heal, volume: 0.6, pitch: 0.85)
                    FX.flipbook("vfx_heal", in: self.stage, at: v.hitPoint, width: v.height * 1.4, z: 40)
                    FX.number("+\(amount)", in: self.stage, at: v.headPoint, size: 20 * self.u, color: Theme.heal)
                })
                steps.append(.wait(forDuration: 0.4))
            case .cursesAdded(let n):
                steps.append(.run { [weak self] in
                    guard let self else { return }
                    Sound.shared.play(.curse)
                    FX.flipbook("vfx_curse", in: self.stage, at: self.heroChest, width: self.hero.height * 1.4, z: 27)
                    FX.shout(Loc.t("curses", n), in: self.hud, at: self.reel.position, size: 28 * self.u, color: Theme.fate, hold: 0.4, maxWidth: self.reel.frameSize.width)
                })
                steps.append(.wait(forDuration: 0.45))
            case .hexed:
                steps.append(.run { [weak self] in
                    guard let self else { return }
                    Sound.shared.play(.hex)
                    FX.flipbook("vfx_curse", in: self.stage, at: self.reel.position, width: self.reel.frameSize.width * 0.5, z: 70)
                    FX.bloom("icon_hex", in: self.stage, at: self.reel.position, side: self.reel.ch * 2, z: 60, duration: 0.7, peak: 0.9)
                    FX.shout(Loc.t("hexed"), in: self.hud, at: self.reel.position, size: 30 * self.u, color: Theme.fate, hold: 0.35, maxWidth: self.reel.frameSize.width)
                })
                steps.append(.wait(forDuration: 0.45))
            case .fateDrained(let n):
                steps.append(.run { [weak self] in
                    guard let self else { return }
                    self.shownFate = max(0, self.shownFate - n); self.refreshHUD(animated: true)
                    Sound.shared.play(.curse, volume: 0.6, pitch: 1.2)
                    FX.number(Loc.t("drained", n), in: self.hud, at: self.fateFrame.position, size: 16 * self.u, color: Theme.fate)
                })
                steps.append(.wait(forDuration: 0.3))
            case .summoned:
                steps.append(.run { [weak self] in self?.layoutEnemies(animated: true) })
                steps.append(.wait(forDuration: 0.35))
            case .phase2(let id):
                steps.append(.run { [weak self] in
                    guard let self, let v = self.enemyViews[id] else { return }
                    FX.flash(v.body, color: Theme.damage, duration: 0.6)
                    self.hitStop(0.12)
                    Sound.shared.play(.phase); Sound.shared.play(.boom, volume: 0.9); Sound.shared.play(.bossEnter, volume: 0.7, pitch: 0.85)
                    FX.bloom("vfx_rays", in: self.stage, at: v.hitPoint, side: v.height * 2.4, z: 15, duration: 1.0, spin: -0.8, peak: 0.8)
                    FX.shout(Loc.t("phase2"), in: self.hud, at: CGPoint(x: self.size.width / 2, y: self.size.height * 0.62), size: 44 * self.u, color: Theme.damage, hold: 0.6, maxWidth: self.area.width * 0.8)
                    self.bossSays("boss.\(v.def.id).phase2", over: v)
                    FX.shake(self.stage, strength: 10 * self.u, duration: 0.5)
                    Haptics.hit(1)
                })
                steps.append(.wait(forDuration: 1.0))
            }
        }

        // 4. Settle: true values, new intents, new spin (or the end).
        steps.append(.run { [weak self] in self?.settle(after: after) })
        run(.sequence(steps), withKey: "play")
    }

    /// The squad standing in front of the hero (one sprite per ally, rebuilt on summons).
    private var squadViews: [SKSpriteNode] = []
    private var squadActIndex: [AllyID: Int] = [:]

    /// Centre of the first front-rank fighter: past the hero's real picture plus 6u of air (R11: the knight's sword
    /// touched the first soldier). Heroes have different widths, so it follows the hero's idle picture.
    private var squadFrontX: CGFloat { hero.position.x + hero.halfWidth + 6 * u + hero.height * 0.62 * 0.42 }

    /// The back rank's scale (0.7…1 of its usual size) and the gap between its `n` fighters. They stand at least
    /// 0.8 of a step apart; when the room left of the hero is short (iPad) the whole rank shrinks instead of
    /// crushing together (R11: the golem was two-thirds hidden).
    private func backRank(_ n: Int) -> (scale: CGFloat, gap: CGFloat) {
        let h = hero.height * 0.62, step = h * 0.62
        guard n > 1 else { return (1, step * 0.95) }
        let first = hero.position.x - hero.height * 0.5
        let edge = area.minX + 16 * u
        // (n - 1) gaps of 0.8 step and half of the last fighter must fit between the screen margin and the hero.
        let need = CGFloat(n - 1) * step * 0.8 + h * 0.88 * 0.42
        let k = min(1, max(0.7, (first - edge) / max(1, need)))
        let leftmost = edge + h * 0.88 * k * 0.42
        let gap = min(step * 0.95 * k, max(0, (first - leftmost) / CGFloat(n - 1)))
        return (k, gap)
    }

    private func squadSlot(_ i: Int) -> (CGPoint, CGFloat) {
        // Igor (playtest 2): fighters hid behind the hero and were tiny, so the front rank stands IN FRONT of the hero.
        // Playtest 3: one long row ran into the enemies. Igor (Dec 20): «под героем тоже ставить армию» — the squad is
        // now two ranks with depth: even indices = front rank right of the hero (on his feet line), odd = back rank
        // behind and left of the hero, a bit higher and smaller, drawn behind him. Max 6 → 3 + 3, half the old length.
        let h = hero.height * 0.62
        let step = h * 0.62
        let col = CGFloat(i / 2)
        if i % 2 == 0 {
            return (CGPoint(x: squadFrontX + col * step, y: hero.position.y), h)
        }
        let rank = backRank(battle.allies.count / 2)
        let first = hero.position.x - hero.height * 0.5
        let hk = h * 0.88 * rank.scale
        let x = max(area.minX + 16 * u + hk * 0.42, first - col * rank.gap)
        return (CGPoint(x: x, y: hero.position.y + h * 0.14), hk)
    }

    /// Draws the squad from the battle state. `fresh` = index of the member that just joined / merged.
    /// Rebuilds only the changed fighter when one joined or merged; the whole row only when the squad changed shape.
    private func refreshSquad(fresh: Int? = nil) {
        if let k = fresh, battle.allies.indices.contains(k), squadViews.count == battle.allies.count || squadViews.count == k {
            if k == squadViews.count && k % 2 == 1 {
                // A new fighter in the back rank can change that rank's gap and scale: the fighters so far are redrawn.
                for v in squadViews { v.removeFromParent() }
                squadViews = (0...k).map { makeSquadView($0, battle.allies[$0], fresh: $0 == k) }
                return
            }
            let v = makeSquadView(k, battle.allies[k], fresh: true)
            if k < squadViews.count { squadViews[k].removeFromParent(); squadViews[k] = v } else { squadViews.append(v) }
            return
        }
        for v in squadViews { v.removeFromParent() }
        squadViews = []
        for (i, a) in battle.allies.enumerated() { squadViews.append(makeSquadView(i, a, fresh: i == fresh)) }
    }

    /// Set only while a summon step seats its fighter: the fresh view waits for the flyer from the loom to land.
    private var squadEntryDelay: TimeInterval = 0

    /// A copy of the summoned fighter leaps from the middle of the reels to its place in the squad.
    private func flyFromLoom(art: String, to p: CGPoint, height h: CGFloat) {
        guard Art.has(art) else { return }
        let f = Art.sprite(art, height: h * 0.9)
        f.anchorPoint = CGPoint(x: 0.5, y: 0)
        let from = CGPoint(x: reel.position.x, y: reel.position.y)
        f.position = from; f.zPosition = 25; f.setScale(0.45); f.alpha = 0.9
        f.color = Theme.gold; f.colorBlendFactor = 0.5
        stage.addChild(f)
        let path = CGMutablePath()
        path.move(to: from)
        path.addQuadCurve(to: p, control: CGPoint(x: (from.x + p.x) / 2, y: max(from.y, p.y) + h * 1.1))
        let fly = SKAction.follow(path, asOffset: false, orientToPath: false, duration: 0.28)
        fly.timingMode = .easeIn
        f.run(.sequence([.group([fly, .scale(to: 1, duration: 0.28), .colorize(withColorBlendFactor: 0, duration: 0.28)]),
                         .run { [weak self] in
                             guard let self else { return }
                             FX.smoke(in: self.stage, at: p, side: h * 0.9, z: 22, count: 2)
                             Haptics.hit(0.35)
                         },
                         .removeFromParent()]))
    }

    private func makeSquadView(_ i: Int, _ a: AllyInstance, fresh: Bool) -> SKSpriteNode {
        do {
            // 1.0.2 (S2): a fighter's level reads by size as well as by its plaque: 1.0 / 1.05 / 1.10 of the slot height.
            // The height is scaled here, not the node: the breathing action below resets yScale to 1.
            let (p, h0) = squadSlot(i)
            let h = h0 * min(1.10, 1 + 0.05 * CGFloat(max(0, a.level - 1)))
            let art = Art.has(a.art) ? a.art : a.id.art
            let s = Art.sprite(art, height: h)
            s.anchorPoint = CGPoint(x: 0.5, y: 0)
            s.position = p
            s.zPosition = i % 2 == 0 ? 22 - CGFloat(i) * 0.01 : 19 - CGFloat(i) * 0.01   // front rank before the hero (20), back rank behind
            let r = a.rarity ?? 0
            if r == 1 { s.color = Theme.gold; s.colorBlendFactor = 0.28 }
            if r >= 1 {
                let aura = Art.sprite("vfx_rays", side: h * (r == 2 ? 1.4 : 1.0))
                aura.blendMode = .add; aura.alpha = r == 2 ? 0.7 : 0.4; aura.zPosition = -1
                aura.position = CGPoint(x: 0, y: h * 0.5)
                // Heat (R11): only a star-born fighter keeps the turning aura; a golden one glows still.
                if r == 2 {
                    aura.color = UIColor(red: 0.7, green: 0.85, blue: 1, alpha: 1); aura.colorBlendFactor = 0.6
                    aura.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 6)))
                }
                s.addChild(aura)
            }
            // "3★" instead of "★★★": the plaques of neighbours no longer run into each other.
            let stars = Theme.label("\(max(1, a.level))★", size: 13 * u, font: Theme.number,
                                    color: r == 2 ? UIColor(red: 0.75, green: 0.9, blue: 1, alpha: 1) : Theme.gold, stroke: 3)
            // Neighbours' plaques never touch: where the fighters stand closer than a plaque is wide (plus some air),
            // every second plaque of the rank sits one row higher.
            let plaqueW = max(stars.frame.width * 1.4, 30 * u)
            let front = i % 2 == 0
            let gap: CGFloat = front ? hero.height * 0.62 * 0.62 : backRank(battle.allies.count / 2).gap
            let air: CGFloat = front ? 2 : 6
            let crowded = gap < plaqueW + air * u
            let lift: CGFloat = (i / 2) % 2 == 1 && crowded ? 17 * u : 0
            stars.position = CGPoint(x: 0, y: h + 8 * u + lift)
            stars.zPosition = 2
            if a.level <= 1 { stars.isHidden = true }   // a fresh ★ needs no badge; fewer plaques, less clutter
            if Art.has("chip_preview") && a.level > 1 {
                // A small carved plaque behind the stars, so the level reads over any background.
                let pl = Art.sprite("chip_preview", width: plaqueW)
                pl.position = CGPoint(x: 0, y: stars.position.y + 1 * u); pl.zPosition = 1.5
                s.addChild(pl)
            }
            s.addChild(stars)
            stage.addChild(s)
            // Heat (R11): no warp grid on squad members. One cheap breathing action each, feet planted (anchor at the feet).
            // Calm (hot phone, Low Power, Reduce Motion): the squad stands still.
            let breath = SKAction.sequence([.scaleY(to: 1.02, duration: 1.1 + Double(i) * 0.09), .scaleY(to: 1, duration: 1.1 + Double(i) * 0.09)])
            breath.timingMode = .easeInEaseOut
            var idle: [SKAction] = []
            if fresh {
                if squadEntryDelay > 0 {
                    // Lands with the flyer: a quick squash and stretch instead of growing out of the floor.
                    s.yScale = 0.8; s.alpha = 0
                    idle.append(.wait(forDuration: squadEntryDelay))
                    idle.append(.group([.fadeIn(withDuration: 0.06), .sequence([.scaleY(to: 1.08, duration: 0.09), .scaleY(to: 1, duration: 0.1)])]))
                } else {
                    s.yScale = 0.05; s.alpha = 0
                    idle.append(.group([.fadeIn(withDuration: 0.15), .scaleY(to: 1, duration: 0.35)]))
                }
            } else {
                idle.append(.wait(forDuration: Double(i) * 0.23))
            }
            if !Director.shared.calm { idle.append(.repeatForever(breath)) }
            s.run(.sequence(idle), withKey: "idle")
            return s
        }
    }

    private var heroHead: CGPoint { hero.position + CGPoint(x: 0, y: hero.height * 0.95) }
    private var heroChest: CGPoint { hero.position + CGPoint(x: 0, y: hero.height * 0.5) }

    private func settle(after: Battle) {
        let b = battle
        Store.saveRun(Director.shared.run)   // every turn is saved: quitting mid-fight resumes this exact turn
        shownHP = b.hp; shownBlock = b.block; shownFate = b.fate
        shownGold = Director.shared.run.gold + b.goldGained
        for e in b.enemies {
            if let v = enemyViews[e.id] {
                if e.isAlive { v.shownHP = e.hp; v.update(e, animated: true) }
            }
        }
        refreshHUD(animated: true)
        switch b.phase {
        case .won: end(won: true)
        case .lost: end(won: false)
        case .player:
            reel.setHeld([], animated: true)
            // After a tap-to-finish the next spin is the short one with no tease: the player asked for the next move.
            // The spin itself runs at x2, not x8: the reels must still be seen to turn.
            if rushing { speed = max(2, CGFloat(Prefs.speed)) }
            reel.spin(columns: Array(0..<b.reel.cols), to: b.reel, fillers: fillers(), fast: rushing, tease: !rushing && worthTease(b.preview)) { [weak self] in
                guard let self else { return }
                self.endRush()
                self.busy = false
                self.reel.setSilenced(self.battle.preview.silenced); self.refreshLive()
                self.refreshHUD(animated: false)
                self.celebratePreview()
                if Director.shared.shot != nil { self.run(.wait(forDuration: 0.9)) { [weak self] in self?.tapStrike() } }
            }
        }
    }

    // MARK: Boss voice

    /// A boss line in a scroll over its head (entrance, phase 2, death). Missing keys show nothing.
    @discardableResult
    private func bossSays(_ key: String, over v: EnemyView) -> SKNode? {
        let line = Loc.t(key)
        guard line != key else { return nil }
        let box = SKNode()
        let text = Theme.paragraph("“" + line + "”", size: 15 * u, font: Theme.title, color: Theme.gold, stroke: 3, width: 250 * u, maxLines: 3)
        let n = CGFloat(max(1, text.children.count))
        let bg = Art.has("tooltip_scroll") ? Art.sprite("tooltip_scroll", width: 290 * u) : SKSpriteNode(color: UIColor(white: 0, alpha: 0.7), size: CGSize(width: 290 * u, height: 60 * u))
        bg.size.height = max(bg.size.height, (n * 18 + 26) * u)
        box.addChild(bg)
        text.position = CGPoint(x: 0, y: (n - 1) * 9 * u); text.zPosition = 1
        box.addChild(text)
        // Beside the boss on the hero's side, never over its body, face or HP bar.
        // Between the two fighters at the boss's chest height: clear of the boss's HP bar above its head
        // and of the hero, whose sprite sits at the far left.
        let heroRight = hero.position.x + hero.height * 0.3
        let bossLeft = v.position.x - v.height * 0.4
        let cx = min(max((heroRight + bossLeft) / 2, area.minX + 150 * u), area.maxX - 150 * u)
        // Top of the scroll stays under the boss's HP bar and status row (R10: it covered "6700/6700").
        let underBar = v.position.y + v.height * 0.55 - 56 * u - bg.size.height / 2
        box.position = CGPoint(x: cx, y: min(v.position.y + v.height * 0.25, area.maxY - 80 * u - bg.size.height / 2, underBar))
        box.zPosition = 150   // above HP bars and their numbers (R8: the HP label covered the line)
        box.alpha = 0; box.setScale(0.9)
        stage.addChild(box)
        // The lesson scroll above the reels steps aside while the boss speaks (they overlapped).
        hintBox.removeAction(forKey: "bossTalk")
        hintBox.run(.sequence([.fadeOut(withDuration: 0.15), .wait(forDuration: 3.1), .fadeIn(withDuration: 0.3)]), withKey: "bossTalk")
        box.run(.sequence([.group([.fadeIn(withDuration: 0.2), .scale(to: 1, duration: 0.2)]), .wait(forDuration: 2.8), .fadeOut(withDuration: 0.4), .removeFromParent()]))
        return box
    }

    /// Big outcomes earn a slow, glowing last reel: two or more lines, a line of 4+, or a set bonus.
    private func worthTease(_ p: SpinResult) -> Bool {
        p.combos.count >= 2 || p.combos.contains { $0.cells.count >= 4 } || !p.setsFired.isEmpty
    }

    /// The entrance's own nodes (the dim, the boss's line), cleared early when a tap skips it.
    private var entranceNodes: [SKNode] = []
    /// True once the entrance itself is on screen: from then on a tap skips it.
    private var entranceSkippable = false

    private func announceBoss() {
        guard let e = battle.enemies.first(where: { $0.def.tier == .boss }), let v = enemyViews[e.id] else {
            entrance = false; refreshControls()
            return
        }
        entrance = true; entranceSkippable = true; refreshControls()
        run(.sequence([.wait(forDuration: 4.6), .run { [weak self] in self?.endEntrance() }]), withKey: "bossEnd")
        // A two-second entrance: the room darkens around the boss, the music steps back, a heavy blow lands.
        let dim = SKSpriteNode(color: .black, size: CGSize(width: size.width * 1.2, height: size.height * 1.2))
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        dim.zPosition = v.zPosition - 0.5; dim.alpha = 0
        stage.addChild(dim)
        dim.run(.sequence([.fadeAlpha(to: 0.55, duration: 0.25), .wait(forDuration: 1.6), .fadeOut(withDuration: 0.4), .removeFromParent()]))
        entranceNodes = [dim]
        FX.bloom("vfx_rays", in: stage, at: v.hitPoint, side: v.height * 2.2, z: v.zPosition - 0.2, duration: 2.0, spin: 0.5, peak: 0.8)
        FX.shake(stage, strength: 8 * u, duration: 0.5)
        Sound.shared.duck(for: 2.2)
        Haptics.hit(1); Sound.shared.play(.bossEnter); Sound.shared.play(.hitHeavy, volume: 0.8, pitch: 0.8)
        if e.def.id == "boss_grave_bellringer" { Sound.shared.play(.toll, volume: 0.9, pitch: 0.8) }   // the bell boss enters on a bell
        v.fadeInfo(to: 1, after: 2.0, from: 0)
        let name = Loc.t("enemy.\(e.def.id)")
        FX.shout(name == "enemy.\(e.def.id)" ? Loc.t("boss") : name, in: hud, at: CGPoint(x: size.width / 2, y: size.height * 0.62),
                 size: 40 * u, color: Theme.damage, hold: 1.5, maxWidth: area.width * 0.8, banner: "combo_banner", tag: "bossIntro")
        let lineKey = "boss.\(e.def.id).enter"
        run(.sequence([.wait(forDuration: 1.9), .run { [weak self] in
            guard let self else { return }
            if let box = self.bossSays(lineKey, over: v) { self.entranceNodes.append(box) }
        }]), withKey: "bossLine")
    }

    private func endEntrance() {
        guard entrance else { return }
        entrance = false; entranceSkippable = false; entranceNodes = []
        refreshControls(); showLesson(pickLesson())
    }

    /// A tap during the boss entrance ends it at once: the banner, the dim and the line clear and the turn opens.
    private func skipEntrance() {
        guard entrance, entranceSkippable else { return }
        removeAction(forKey: "bossEnd"); removeAction(forKey: "bossLine")
        let out = SKAction.sequence([.fadeOut(withDuration: 0.12), .removeFromParent()])
        for n in entranceNodes where n.parent != nil {
            n.removeAllActions()
            n.run(out)
        }
        hud.enumerateChildNodes(withName: "bossIntro") { n, _ in
            n.removeAllActions()
            n.run(out)
        }
        for v in enemyViews.values { v.fadeInfo(to: 1, duration: 0.15) }
        // The lesson scroll stepped aside for the boss's line: it comes straight back.
        hintBox.removeAction(forKey: "bossTalk")
        hintBox.alpha = 1
        endEntrance()
    }

    // MARK: Star-born cut-in

    private var cutIn: SKNode?
    private var cutInStarted: TimeInterval = 0

    /// A star-born fighter joins (the rarest summon): a 0.8 s cut-in, skipped by a tap. The stage darkens a little,
    /// the fighter's own picture slides in large over additive rays, the usual line names it. The frame
    /// `ui_cutin_starborn` goes behind the fighter once that picture is in the bundle.
    private func starbornCutIn(art: String, text: String) {
        cutIn?.removeFromParent()
        let layer = SKNode()
        layer.zPosition = 390
        let mid = CGPoint(x: size.width / 2, y: size.height / 2)
        let dim = SKSpriteNode(color: .black, size: CGSize(width: size.width * 1.2, height: size.height * 1.2))
        dim.position = mid; dim.zPosition = 0; dim.alpha = 0
        dim.run(.fadeAlpha(to: 0.45, duration: 0.12))
        layer.addChild(dim)
        // The painted frame (1240 x 604): the fighter stands inside it, the line sits on its name plate.
        let framed = Art.has("ui_cutin_starborn")
        var frameH = area.height * 0.84
        let frameW0 = frameH * 1240 / 604
        if frameW0 > area.width - 32 { frameH *= (area.width - 32) / frameW0 }
        let tall = framed ? frameH * 0.6 : area.height * 0.6
        if Art.has("vfx_rays") {
            let rays = Art.sprite("vfx_rays", side: area.height * 1.5)
            rays.blendMode = .add
            rays.color = UIColor(red: 0.7, green: 0.85, blue: 1, alpha: 1); rays.colorBlendFactor = 0.6
            rays.position = mid; rays.zPosition = 1; rays.alpha = 0
            let peak: CGFloat = Prefs.flash ? 0.9 : 0.3
            rays.run(.group([.fadeAlpha(to: peak, duration: 0.15), .rotate(byAngle: 0.5, duration: 0.85)]))
            layer.addChild(rays)
        }
        if framed {
            let card = Art.sprite("ui_cutin_starborn", height: frameH)
            card.position = mid; card.zPosition = 2; card.alpha = 0
            card.run(.fadeIn(withDuration: 0.1))
            layer.addChild(card)
        }
        // In the frame the fighter stands between its top border and the name plate.
        let stand = CGPoint(x: mid.x, y: mid.y + (framed ? frameH * 0.0465 : 14 * u))
        if Art.has(art) {
            let s = Art.sprite(art, height: tall)
            s.zPosition = 3; s.alpha = 0
            if UIAccessibility.isReduceMotionEnabled {
                s.position = stand
                s.run(.fadeIn(withDuration: 0.12))
            } else {
                s.position = CGPoint(x: stand.x - area.width * 0.3, y: stand.y)
                let slide = SKAction.group([.fadeIn(withDuration: 0.1), .move(to: stand, duration: 0.16)])
                slide.timingMode = .easeOut
                s.run(.sequence([slide, .moveBy(x: 12 * u, y: 0, duration: 0.6)]))
            }
            layer.addChild(s)
        }
        let ice = UIColor(red: 0.75, green: 0.9, blue: 1, alpha: 1)
        if framed {
            // On the frame's name plate (its inner field is 0.29 x 0.098 of the frame, centred 0.315 below the middle):
            // one line where it fits, two in the long languages, never under 12 pt.
            let plateW = frameH * 1240 / 604 * 0.29
            let p = Theme.paragraph(text, size: min(17 * u, frameH * 0.058), font: Theme.title, color: ice, stroke: 3, width: plateW, maxLines: 1)
            let lineS = (p.children.first as? SKLabelNode)?.fontSize ?? 17 * u
            let extra = CGFloat(max(0, p.children.count - 1)) * lineS * 1.22
            p.position = CGPoint(x: mid.x, y: mid.y - frameH * 0.315 + extra / 2)
            p.zPosition = 5; p.alpha = 0
            p.run(.sequence([.wait(forDuration: 0.1), .fadeIn(withDuration: 0.1)]))
            layer.addChild(p)
        } else {
            let l = Theme.label(text, size: 32 * u, font: Theme.title, color: ice, stroke: 5)
            Theme.fit(l, width: area.width * 0.7)
            let k = l.xScale
            l.position = CGPoint(x: mid.x, y: stand.y - tall / 2 - 24 * u)
            l.zPosition = 5; l.alpha = 0
            l.setScale(1.6 * k)
            l.run(.sequence([.wait(forDuration: 0.1), .group([.fadeIn(withDuration: 0.08), .scale(to: k, duration: 0.14)])]))
            layer.addChild(l)
        }
        addChild(layer)
        // A star-born ally is the rare moment of the run: a rushed turn slows back down for it.
        let wasRushing = rushing
        if wasRushing { let at = strikeAt; endRush(); strikeAt = at }
        cutIn = layer
        cutInStarted = CACurrentMediaTime()
        layer.run(.sequence([.wait(forDuration: 1.27), .fadeOut(withDuration: 0.15), .run { [weak self, weak layer] in
            if let self, self.cutIn === layer { self.cutIn = nil }
        }, .removeFromParent()]), withKey: "life")
    }

    /// A tap closes the cut-in at once, and the turn's script catches up on the time it had left for it.
    private func skipCutIn() {
        guard let layer = cutIn else { return }
        cutIn = nil
        layer.removeAction(forKey: "life")
        layer.run(.sequence([.fadeOut(withDuration: 0.08), .removeFromParent()]))
        // The script waits 1.5 s (scene time) from the cut-in's start to the next step.
        let left = 1.5 - (CACurrentMediaTime() - cutInStarted) * Double(speed)
        guard left > 0.15, let script = action(forKey: "play") else { return }
        script.speed = 10
        run(.sequence([.wait(forDuration: left / 10 * 0.8), .run { [weak self] in self?.action(forKey: "play")?.speed = 1 }]), withKey: "playSpeed")
    }

    // MARK: Pause

    private func buildPauseButton(y: CGFloat) {
        let side = 48 * u
        let b = ButtonNode(art: Art.has("btn_round") ? "btn_round" : "btn_secondary", size: CGSize(width: side, height: side))
        let bars = SKNode()
        for dx in [-5.0, 5.0] {
            let r = SKSpriteNode(color: Theme.cream, size: CGSize(width: 5 * u, height: 18 * u))
            r.position = CGPoint(x: CGFloat(dx) * 1.2 * u, y: 0); bars.addChild(r)
        }
        bars.zPosition = 1
        b.addChild(bars)
        b.position = CGPoint(x: area.minX + side / 2 + 2 * u, y: y)
        b.zPosition = 45
        b.action = { [weak self] in self?.openPause() }
        hud.addChild(b)
        pauseButton = b
        // Battle speed on the battle screen itself (1.0.2, R2): it used to live only in the pause dialog, where a
        // newcomer never found it. One tap steps x1 -> x1.5 -> x2 -> x1; the choice is kept.
        let s = ButtonNode(art: Art.has("btn_round") ? "btn_round" : "btn_secondary", size: CGSize(width: side, height: side))
        s.position = CGPoint(x: b.position.x + side + 6 * u, y: y)
        s.zPosition = 45
        s.setCaption(Self.speedCaption(Prefs.speed), size: 20 * u)
        s.action = { [weak self, weak s] in
            guard let self else { return }
            let next: Double = Prefs.speed < 1.25 ? 1.5 : (Prefs.speed < 1.75 ? 2 : 1)
            Prefs.speed = next
            if !self.rushing { self.speed = CGFloat(next) }
            s?.setCaption(Self.speedCaption(next), size: 20 * self.u)
        }
        hud.addChild(s)
        speedButton = s
    }
    private static func speedCaption(_ v: Double) -> String { v < 1.25 ? "×1" : (v < 1.75 ? "×1.5" : "×2") }

    private func openPause() {
        guard pauseLayer == nil, canAct else { return }
        let layer = SKNode()
        layer.zPosition = 300
        let dim = SKSpriteNode(color: UIColor(white: 0, alpha: 0.65), size: size)
        dim.position = CGPoint(x: size.width / 2, y: size.height / 2)
        layer.addChild(dim)
        let panel = Art.has("panel_dialog") ? Art.sprite("panel_dialog", height: min(area.height * 0.8, 320 * u)) : SKSpriteNode(color: Theme.ink, size: CGSize(width: 360 * u, height: 300 * u))
        panel.position = dim.position
        layer.addChild(panel)
        let title = Theme.label(Loc.t("pause.title"), size: 28 * u, font: Theme.title, color: Theme.gold)
        title.position = CGPoint(x: dim.position.x, y: dim.position.y + panel.size.height * 0.3)
        layer.addChild(title)
        let items: [(String, () -> Void)] = [
            ("pause.resume", { [weak self] in self?.closePause() }),
            ("settings.title", { [weak self] in
                self?.closePause()
                let s = SettingsScene(); s.back = { Director.shared.route() }
                Director.shared.present(s)
            }),
            ("pause.abandon", { [weak self] in self?.confirmAbandon() }),
        ]
        var btns: [ButtonNode] = []
        for (i, it) in items.enumerated() {
            let b = ButtonNode(art: i == 0 ? "btn_primary" : "btn_secondary", size: CGSize(width: min(220 * u, panel.size.width * 0.62), height: 40 * u))
            b.setCaption(Loc.t(it.0), size: 17 * u)
            b.position = CGPoint(x: dim.position.x, y: dim.position.y + panel.size.height * 0.1 + 8 * u - CGFloat(i) * 46 * u)
            b.action = it.1
            layer.addChild(b)
            btns.append(b)
        }
        // Battle speed ×1 / ×1.5 / ×2 (R11). The chosen one wears the gold plate; the choice is kept.
        let speeds: [(String, Double)] = [("×1", 1), ("×1.5", 1.5), ("×2", 2)]
        let chosen = Prefs.speed
        let speedW = 64 * u
        let speedY = dim.position.y + panel.size.height * 0.1 + 8 * u - 3 * 46 * u + 1 * u
        for (i, s) in speeds.enumerated() {
            let value = s.1
            let on = abs(chosen - value) < 0.01
            let b = ButtonNode(art: on ? "btn_primary" : "btn_secondary", size: CGSize(width: speedW, height: 38 * u))
            b.setCaption(s.0, size: 16 * u)
            b.position = CGPoint(x: dim.position.x + (CGFloat(i) - 1) * (speedW + 8 * u), y: speedY)
            b.action = { [weak self] in
                guard let self else { return }
                Prefs.speed = value
                self.speed = CGFloat(value)
                self.speedButton?.setCaption(Self.speedCaption(value), size: 20 * self.u)
                self.closePause(); self.openPause()
            }
            layer.addChild(b)
            btns.append(b)
        }
        addChild(layer)
        pauseLayer = layer
        pauseButtons = btns
        stage.isPaused = true
    }

    private var pauseButtons: [ButtonNode] = []

    private func closePause() {
        pauseLayer?.removeFromParent(); pauseLayer = nil; pauseButtons = []
        stage.isPaused = false
    }

    private func confirmAbandon() {
        guard let layer = pauseLayer else { return }
        layer.children.filter { $0 is ButtonNode }.forEach { $0.removeFromParent() }
        let q = Theme.paragraph(Loc.t("pause.abandon_q"), size: 16 * u, font: Theme.title, color: Theme.cream, width: 300 * u, maxLines: 3)
        q.position = CGPoint(x: size.width / 2, y: size.height / 2 + 26 * u)
        layer.addChild(q)
        var btns: [ButtonNode] = []
        for (i, key) in ["confirm.yes", "confirm.no"].enumerated() {
            let b = ButtonNode(art: i == 0 ? "btn_secondary" : "btn_primary", size: CGSize(width: 130 * u, height: 44 * u))
            b.setCaption(Loc.t(key), size: 17 * u)
            b.position = CGPoint(x: size.width / 2 + (i == 0 ? -75 : 75) * u, y: size.height / 2 - 50 * u)
            b.action = i == 0 ? { [weak self] in
                self?.closePause()
                Director.shared.abandonRun()
            } : { [weak self] in self?.closePause(); self?.openPause() }
            layer.addChild(b)
            btns.append(b)
        }
        pauseButtons = btns
    }

    // MARK: End of battle

    private func end(won: Bool) {
        ended = true
        endRush()
        busy = false
        refreshControls()
        let center = CGPoint(x: size.width / 2, y: size.height * 0.55)
        if won, let boss = enemyViews.values.first(where: { $0.def.tier == .boss }) {
            bossSays("boss.\(boss.def.id).death", over: boss)
        }
        if won {
            hero.pose("victory", fade: 0.15)
            // The world dims and the hero stands in a spotlight (Igor: "dim the background on victory").
            let dim = SKSpriteNode(color: .black, size: CGSize(width: size.width * 3, height: size.height * 3))
            dim.position = CGPoint(x: size.width / 2, y: size.height / 2); dim.zPosition = 99; dim.alpha = 0
            stage.addChild(dim)
            dim.run(.fadeAlpha(to: 0.62, duration: 0.35))
            hero.zPosition = 100
            FX.bloom("vfx_rays", in: hud, at: center, side: area.width * 0.9, z: 10, duration: 2.2, spin: 1.2, peak: 0.85)
            FX.burst(in: hud, at: center, count: 40, radius: area.width * 0.45, size: 34 * u, z: 12)
            // One dark orchestral moment instead of two clashing jingles: the music fades, a low boom, then the brass.
            Sound.shared.fadeMusicOut(0.25)
            Haptics.hit(1); Sound.shared.play(.hitHeavy2, volume: 0.9, pitch: 0.6)
            let isBoss = enemyViews.values.contains(where: { $0.def.tier == .boss })
            // Boss: the full brass; a plain fight: a short win jingle (the fanfare was everywhere and stopped meaning anything).
            run(.wait(forDuration: 0.15)) { if isBoss { Sound.shared.play(.toll, volume: 0.9); Sound.shared.play(.boom, volume: 0.8); Sound.shared.play(.victory, volume: 0.7) } else { Sound.shared.play(.win, volume: 0.85) } }
            // The boss's golden thread of fate snaps (story beat), then a second wave of light.
            if isBoss, let boss = enemyViews.values.first(where: { $0.def.tier == .boss }), let par = boss.parent,
               Art.has("vfx_thread_snap_1") {
                let frames = (1...3).compactMap { Art.has("vfx_thread_snap_\($0)") ? Art.tex("vfx_thread_snap_\($0)") : nil }
                let snap = SKSpriteNode(texture: frames.first)
                let side = min(area.height * 0.95, area.width * 0.6)
                snap.size = CGSize(width: side, height: side)
                snap.position = boss.position; snap.zPosition = 101
                snap.blendMode = .add; snap.alpha = 0
                par.addChild(snap)
                snap.run(.sequence([.wait(forDuration: 0.25), .fadeIn(withDuration: 0.08),
                                    .animate(with: frames, timePerFrame: 0.16, resize: false, restore: false),
                                    .group([.fadeOut(withDuration: 0.7), .scale(to: 1.15, duration: 0.7)]), .removeFromParent()]))
                run(.wait(forDuration: 0.3)) { Sound.shared.play(.shatter, volume: 1); Haptics.hit(0.9) }
            }
            if isBoss {
                run(.wait(forDuration: 0.6)) { [weak self] in
                    guard let self else { return }
                    Haptics.hit(0.8)
                    FX.burst(in: self.hud, at: center, count: 50, radius: self.area.width * 0.55, size: 28 * self.u, z: 12, color: Theme.gold)
                }
            }
        } else {
            hero.pose("hurt", fade: 0.2)
            hero.run(.fadeAlpha(to: 0.5, duration: 0.6))
            Sound.shared.play(.defeat)
        }
        let banner = Art.sprite(won ? "banner_victory" : "banner_defeat", width: min(area.width * 0.6, 460 * u))
        banner.position = center + CGPoint(x: 0, y: area.height * 0.4)
        banner.zPosition = 120
        hud.addChild(banner)
        let drop = SKAction.move(to: center, duration: 0.45)
        drop.timingFunction = { t in
            // easeOutBack
            let c1: Float = 1.6, c3 = c1 + 1
            return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
        }
        banner.run(drop)
        let title = Theme.label(Loc.t(won ? "victory" : "defeat"), size: 40 * u, font: Theme.title, color: won ? Theme.gold : Theme.damage, stroke: 5)
        Theme.fit(title, width: banner.size.width * 0.55)
        title.zPosition = 1
        title.position = CGPoint(x: 0, y: banner.size.height * 0.02)
        banner.addChild(title)
        let tap = Theme.label(Loc.t("tap"), size: 15 * u, font: Theme.title, color: Theme.cream, stroke: 3)
        tap.position = CGPoint(x: center.x, y: center.y - banner.size.height * 0.62)
        tap.zPosition = 121
        tap.alpha = 0
        hud.addChild(tap)
        tap.run(.sequence([.wait(forDuration: 1.0), .repeatForever(.sequence([.fadeAlpha(to: 1, duration: 0.6), .fadeAlpha(to: 0.4, duration: 0.6)]))]))
        run(.wait(forDuration: 1.0)) { [weak self] in
            self?.readyToLeave = true
            if Director.shared.shot != nil { self?.run(.wait(forDuration: 1.5)) { self?.continueAfterEnd() } }
        }
    }

    private var readyToLeave = false

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touchStart = nil; touchColumn = nil }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}

    // A tap anywhere after the banner continues.

    func continueAfterEnd() {
        guard readyToLeave else { return }
        readyToLeave = false
        if battle.phase == .won && battle.enemies.contains(where: { $0.def.tier == .boss }) { Director.shared.askForRatingAfterBossWin() }
        Director.shared.battleEnded()
    }

    // MARK: Screenshot mode (CI)

    private func runShot(_ name: String) {
        switch name {
        case "strike", "store_battle", "store_boss":
            run(.wait(forDuration: name == "strike" ? 1.2 : 2.0)) { [weak self] in self?.tapStrike() }
        case "boss", "squad_boss":
            // The boss's intent tip is part of what reviewers check (R11: it covered the HP digits).
            run(.wait(forDuration: 6.2)) { [weak self] in
                guard let self, let e = self.battle.enemies.first(where: { $0.def.tier == .boss && $0.isAlive }),
                      let v = self.enemyViews[e.id] else { return }
                self.showTip(v.intentLine, over: v)
            }
        default: break
        }
    }
}

// Point maths used by the scene.
func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
func / (a: CGPoint, k: CGFloat) -> CGPoint { CGPoint(x: a.x / k, y: a.y / k) }
