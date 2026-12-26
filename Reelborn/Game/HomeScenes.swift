import SpriteKit
import ReelbornCore

/// Title screen: logo, Continue / New run, constellation, codex.
final class HomeScene: MenuScene {
    private var confirmNew = false
    /// The confirmation was asked by the Daily button (Yes starts the daily, not hero select).
    private var confirmDaily = false
    /// …or by the Weekly Trial button.
    private var confirmWeekly = false
    /// R15: the Weekly Trial's start card (hero, omen, both rules in words, the week's best) before the run starts.
    var weeklyCard = false
    override var showsRunBar: Bool { false }
    override var backgroundArt: [String] { ["bg_menu"] }
    override var titleKey: String { "" }

    override func build() {
        let logo = Art.sprite("logo", width: min(area.width * 0.5, 420 * u))
        logo.position = CGPoint(x: area.midX, y: area.maxY - logo.size.height / 2 - 6 * u)
        logo.zPosition = 5
        stage.addChild(logo)
        logo.run(.repeatForever(.sequence([.scale(to: 1.02, duration: 1.6), .scale(to: 1, duration: 1.6)])))

        let saved = Store.loadRun()
        if weeklyCard && !confirmNew { buildWeeklyCard(logo: logo, hasSave: saved != nil); return }
        var entries: [(String, String, () -> Void)] = []
        if confirmNew {
            // Starting over throws the saved run away: ask first.
            // R16: a free player's cleared act 1 is not «lost» by starting over: it pays out first, whichever button
            // asked (a daily or the weekly started over it used to pay silently).
            let trial = saved.map { $0.act >= 2 && !Purchase.shared.unlocked } ?? false
            let q = Theme.paragraph(Loc.t(trial ? "newrun.trial" : "newrun.q"), size: 16 * u, font: Theme.title, color: Theme.cream, width: min(360 * u, area.width * 0.5), maxLines: 3)
            q.position = CGPoint(x: area.midX, y: logo.position.y - logo.size.height / 2 - 18 * u)
            q.zPosition = 6
            stage.addChild(q)
            // The saved run is replaced only once the new run really starts (startRun / startDaily),
            // so Back from hero select keeps it.
            let daily = confirmDaily, weekly = confirmWeekly
            entries.append(("btn_secondary", Loc.t("confirm.yes"), {
                // R15: a cleared free act 1 pays out on screen first (stardust, medals, a new hero), then «Again».
                if trial, let r = saved { Director.shared.closeTrial(r) }
                else if weekly { Director.shared.startWeekly() } else if daily { Director.shared.startDaily() }
                else { Director.shared.present(HeroSelectScene()) }
            }))
            entries.append(("btn_primary", Loc.t("confirm.no"), { [weak self] in self?.confirmNew = false; self?.confirmDaily = false; self?.confirmWeekly = false; self?.weeklyCard = false; self?.layout() }))
        } else if let r = saved {
            entries.append(("btn_primary", r.act >= 2 && !Purchase.shared.unlocked ? Loc.t("home.continueAct", ["I", "II", "III"][min(r.act, 3) - 1]) : Loc.t("home.continue"), { Director.shared.resume(r) }))
            entries.append(("btn_secondary", Loc.t("home.new"), { [weak self] in self?.confirmNew = true; self?.confirmDaily = false; self?.confirmWeekly = false; self?.layout() }))
        } else {
            entries.append(("btn_primary", Loc.t("home.play"), {
                Director.shared.present(StoryScene.introThen { Director.shared.present(HeroSelectScene()) } ?? HeroSelectScene())
            }))
        }
        var dailyIndex: Int?
        // The daily appears after the first finished run, so a newcomer sees one clear way in.
        // A first run that cleared act 1 and waits at the offer is not counted yet: it opens them too (R13).
        if !confirmNew, Store.profile.runs > 0 || (saved?.act ?? 1) >= 2 || Director.shared.shot != nil {
            dailyIndex = entries.count
            let hasSave = saved != nil
            entries.append(("btn_secondary", Loc.t("daily"), { [weak self] in
                if hasSave { self?.confirmNew = true; self?.confirmDaily = true; self?.confirmWeekly = false; self?.layout() }
                else { Director.shared.startDaily() }
            }))
        }
        if !confirmNew { entries.append(("btn_secondary", Loc.t("home.stars"), { Director.shared.present(ConstellationScene(hero: Store.profile.lastHero)) }))
        entries.append(("btn_secondary", Loc.t("home.codex"), { Director.shared.present(CodexScene()) })) }
        var y = logo.position.y - logo.size.height / 2 - 14 * u - (confirmNew ? 50 * u : 0)

        let bw = min(260 * u, area.width * 0.34), bh = 44 * u, gap = 10 * u
        y -= bh / 2
        let room = y - area.minY - bh / 2
        let step = min(bh + gap, room / CGFloat(max(1, entries.count - 1)))
        let todayBest = Store.profile.dailyBest[Director.today.key]
        for (i, (art, text, act)) in entries.enumerated() {
            let b = ButtonNode(art: art, size: CGSize(width: bw, height: bh))
            Theme.set(b.caption, text, size: 18 * u, font: Theme.title)
            b.caption.verticalAlignmentMode = .center
            Theme.fit(b.caption, width: bw * 0.8)
            b.position = CGPoint(x: area.midX, y: y)
            b.zPosition = 6
            b.action = act
            stage.addChild(b); buttons.append(b)
            if i == dailyIndex {
                // The Weekly Trial stands left of the daily, on the same row: one run for everyone all week, two rules
                // at once, the week's best score under the button (1.0.1; it is what the App Store event points at).
                let week = Director.thisWeek
                let wx1 = b.position.x - bw / 2 - 12 * u
                let ww = min(bw, wx1 - area.minX - 8 * u)
                if ww >= 120 * u {
                    let hasSave = saved != nil
                    let wb = ButtonNode(art: "btn_secondary", size: CGSize(width: ww, height: bh))
                    Theme.set(wb.caption, Loc.t("weekly"), size: 18 * u, font: Theme.title)
                    wb.caption.verticalAlignmentMode = .center
                    Theme.fit(wb.caption, width: ww * 0.8)
                    wb.position = CGPoint(x: wx1 - ww / 2, y: y)
                    wb.zPosition = 6
                    wb.action = { [weak self] in self?.weeklyCard = true; self?.layout() }
                    _ = hasSave
                    stage.addChild(wb); buttons.append(wb)
                    let ws = max(Theme.minText, 12.5 * u)
                    let line: String
                    if let best = Store.profile.dailyBest[week.key] { line = Loc.t("weekly.best", best) }
                    else { line = Loc.t("rule.\(week.rule.rawValue)") + " + " + Loc.t("rule.\((week.rule2 ?? week.rule).rawValue)") }
                    let wl = Theme.block(Array(Theme.wrap(line, font: Theme.number, size: ws, width: ww).prefix(2)), size: ws, color: Theme.gold, width: ww)
                    wl.position = CGPoint(x: wb.position.x, y: y - bh / 2 - ws * 0.75); wl.zPosition = 6
                    stage.addChild(wl)
                }
            }
            if i == dailyIndex, let best = todayBest {
                let l = Theme.label(Loc.t("daily.best", best), size: 14 * u, color: Theme.gold)
                l.horizontalAlignmentMode = .left
                l.position = CGPoint(x: b.position.x + bw / 2 + 10 * u, y: y)
                l.zPosition = 6
                stage.addChild(l)
                // R15: the table keeps a day's first attempt; say so before the player starts another.
                let ps = max(Theme.minText, 12 * u)
                let pw = area.maxX - l.position.x - 4 * u
                let pl = Theme.block(Array(Theme.wrap(Loc.t("daily.practice"), font: Theme.number, size: ps, width: pw).prefix(3)), size: ps, color: Theme.fate, width: pw)
                // R16: two lines dropped the word «practice» itself in ten languages; three fit, the block hangs from the same top.
                let plLines = min(3, Theme.wrap(Loc.t("daily.practice"), font: Theme.number, size: ps, width: pw).count)
                pl.position = CGPoint(x: l.position.x + pw / 2, y: y - bh / 2 - ps * 0.75 - CGFloat(max(0, plLines - 2)) * ps * 0.6); pl.zPosition = 6
                stage.addChild(pl)
            } else if i == dailyIndex {
                // The rule of the day, so the daily reads as a fresh twist and not just another run.
                // R11: the title and its rule sit together on ONE plate, wrapped inside it (they floated over the arches).
                let rule = Director.today.rule
                let x0 = b.position.x + bw / 2 + 10 * u
                let plateW = max(120 * u, area.maxX - x0 - 4 * u), padX = 14 * u, padY = 10 * u
                let w = plateW - 2 * padX
                let ns = max(Theme.minText, 15 * u), ds = max(Theme.minText, 12 * u)
                let name = Theme.label(Loc.t("rule.\(rule.rawValue)"), size: ns, font: Theme.title, color: Theme.gold, stroke: 3)
                name.horizontalAlignmentMode = .left
                Theme.fit(name, width: w)
                // The description wraps under the name as left-aligned lines (a fitted label wrapped around its centre
                // and covered the name on phones: «Паломник» over «Иерофант и Умеренность…»).
                let dLines = Theme.wrap(Loc.t("ruled.\(rule.rawValue)"), font: Theme.number, size: ds, width: w)
                let desc = Theme.block(dLines, size: ds, color: Theme.cream, width: w)
                for case let l as SKLabelNode in desc.children { l.horizontalAlignmentMode = .left }
                let content = ns * 1.1 + 4 * u + CGFloat(max(1, dLines.count)) * ds * 1.22
                let plateH = content + 2 * padY
                if let pt = Art.tex("panel_large"), pt.size().height > 0 {
                    let plate = SKSpriteNode(texture: pt)
                    let baseW = plateH * pt.size().width / pt.size().height
                    plate.size = CGSize(width: baseW, height: plateH)
                    if plateW > baseW {
                        // Frame at its natural thickness; only the plain middle stretches (as ButtonNode does).
                        plate.centerRect = CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4)
                        plate.xScale = plateW / baseW
                    } else {
                        plate.size = CGSize(width: plateW, height: plateH)
                    }
                    plate.position = CGPoint(x: x0 + plateW / 2, y: y); plate.zPosition = 5.5
                    stage.addChild(plate)
                }
                name.position = CGPoint(x: x0 + padX, y: y + content / 2 - ns * 0.55); name.zPosition = 6
                desc.position = CGPoint(x: x0 + padX, y: name.position.y - ns * 0.55 - 4 * u - ds * 0.61); desc.zPosition = 6
                stage.addChild(name); stage.addChild(desc)
                if !Director.shared.calm {
                    name.run(.repeatForever(.sequence([.fadeAlpha(to: 0.7, duration: 1.1), .fadeAlpha(to: 1, duration: 1.1)])))
                }
            }
            y -= step
        }
        let dust = Theme.label("\(Store.profile.stardust)", size: 17 * u, color: Theme.fate)
        dust.horizontalAlignmentMode = .left
        dust.position = CGPoint(x: area.maxX - 70 * u, y: area.maxY - 22 * u)
        stage.addChild(dust)
        let di = Art.sprite("icon_stardust", side: 26 * u)
        di.position = CGPoint(x: dust.position.x - 16 * u, y: dust.position.y)
        stage.addChild(di)
        let gear = ButtonNode(art: "icon_settings", size: CGSize(width: 40 * u, height: 40 * u))
        gear.position = CGPoint(x: area.minX + 26 * u, y: area.maxY - 24 * u)
        gear.zPosition = 6
        gear.action = { Director.shared.present(SettingsScene()) }
        stage.addChild(gear); buttons.append(gear)
        // The Hall of Glory (1.0.2): the trophy medallion beside the gear, with how many medals are earned.
        // New medals waiting to be seen make it glow.
        if Art.has("icon_hall") {
            let hall = ButtonNode(art: "icon_hall", size: CGSize(width: 44 * u, height: 44 * u))
            hall.position = CGPoint(x: gear.position.x + 50 * u, y: gear.position.y)
            hall.zPosition = 6
            hall.action = { Director.shared.present(HallScene()) }
            stage.addChild(hall); buttons.append(hall)
            let prof = Store.profile
            let n = Theme.label("\(Achievement.earned(in: prof).count)/\(Achievement.allCases.count)", size: 14 * u, color: Theme.gold)
            n.horizontalAlignmentMode = .left
            n.position = CGPoint(x: hall.position.x + 26 * u, y: hall.position.y); n.zPosition = 6
            stage.addChild(n)
            if HallScene.fresh(in: prof) > 0, !Director.shared.calm {
                hall.run(.repeatForever(.sequence([.scale(to: 1.12, duration: 0.6), .scale(to: 1, duration: 0.6)])))
                FX.bloom("vfx_rays", in: stage, at: hall.position, side: 90 * u, z: 5, duration: 1.6, spin: 0.6, peak: 0.7)
            }
        }
    }
}

/// Sound and music switches plus the licence credits for the music and sound effects.
final class SettingsScene: MenuScene {
    override var showsRunBar: Bool { false }
    override var backgroundArt: [String] { ["bg_menu"] }
    override var titleKey: String { "settings.title" }

    override func build() {
        let snd = Sound.shared
        let w0 = min(200 * u, area.width * 0.26), h = min(170 * u, area.height * 0.42)
        let y = area.midY + h * 0.18
        let items: [(String, String, Bool, () -> Void)] = [
            (Art.has("icon_sound") ? "icon_sound" : "icon_settings", Loc.t("settings.sound"), snd.soundOn, { snd.soundOn.toggle() }),
            (Art.has("icon_music") ? "icon_music" : "icon_settings", Loc.t("settings.music"), snd.musicOn, { snd.musicOn.toggle() }),
            (Art.has("icon_haptics") ? "icon_haptics" : "icon_settings", Loc.t("set.haptics"), Prefs.haptics, { Prefs.haptics.toggle() }),
            (Art.has("icon_shake") ? "icon_shake" : "icon_settings", Loc.t("set.shake"), Prefs.shake, { Prefs.shake.toggle() }),
            (Art.has("icon_flashes") ? "icon_flashes" : "icon_settings", Loc.t("set.flash"), Prefs.flash, { Prefs.flash.toggle() }),
            (Art.has("icon_fast") ? "icon_fast" : "icon_settings", Loc.t("set.fast"), Prefs.fast, { Prefs.fast.toggle() }),
        ]
        let w = min(w0, (area.width - CGFloat(items.count - 1) * 12 * u) / CGFloat(items.count))
        for (i, it) in items.enumerated() {
            let x = area.midX + (CGFloat(i) - CGFloat(items.count - 1) / 2) * (w + 12 * u)
            let card = optionCard(icon: it.0, title: it.1, detail: Loc.t(it.2 ? "settings.on" : "settings.off"),
                                  frame: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)) { [weak self] in
                it.3()
                self?.layout()
            }
            // Off reads as off: the card dims, but stays tappable.
            // (Tinting the card itself painted a black box: the card is a plain container. Only its parts dim.)
            if !it.2 {
                for c in card.children {
                    c.alpha = 0.5
                    if let sp = c as? SKSpriteNode { sp.color = .black; sp.colorBlendFactor = 0.5 }
                }
            }
        }
        let credits = Theme.paragraph(Loc.t("settings.credits"), size: 12 * u, color: Theme.cream.withAlphaComponent(0.8),
                                      stroke: 2, width: area.width * 0.8, maxLines: 4)
        credits.position = CGPoint(x: area.midX, y: y - h / 2 - 14 * u)
        stage.addChild(credits)
        // Credits sits in its own slot above Leave (they used to share the bottom centre).
        let cr = ButtonNode(art: "btn_secondary", size: CGSize(width: 150 * u, height: 34 * u))
        cr.setCaption(Loc.t("set.credits"), size: 13 * u)
        cr.position = CGPoint(x: area.midX, y: area.minY + 78 * u)
        cr.zPosition = 5
        cr.action = { [weak self] in
            let back = self?.back ?? { Director.shared.present(HomeScene()) }
            Director.shared.present(CreditsScene { let s = SettingsScene(); s.back = back; Director.shared.present(s) })
        }
        stage.addChild(cr); buttons.append(cr)
        let story = ButtonNode(art: "btn_secondary", size: CGSize(width: 190 * u, height: 46 * u))
        story.setCaption(Loc.t("set.story"), size: 15 * u)
        story.position = CGPoint(x: area.maxX - 110 * u, y: area.minY + 34 * u)
        // Back to this Settings screen afterwards, keeping where its Leave goes (Home, or the run).
        story.action = { [weak self] in
            let back = self?.back ?? { Director.shared.present(HomeScene()) }
            Director.shared.present(StoryScene.replayIntro {
                let s = SettingsScene(); s.back = back
                Director.shared.present(s)
            })
        }
        story.zPosition = 5
        stage.addChild(story); buttons.append(story)
        let mail = ButtonNode(art: "btn_secondary", size: CGSize(width: 190 * u, height: 46 * u))
        mail.setCaption(Loc.t("set.feedback"), size: 15 * u)
        mail.position = CGPoint(x: area.minX + 110 * u, y: area.minY + 34 * u)
        mail.zPosition = 5
        mail.action = { Feedback.open() }
        stage.addChild(mail); buttons.append(mail)
        // 1.0.2: where the progress lives. Always shown; dim when iCloud is off on this device.
        let cloudOn = CloudSave.available || Director.shared.shot != nil
        let cloud = Theme.paragraph(Loc.t(cloudOn ? "set.icloud.on" : "set.icloud.off"), size: max(Theme.minText, 12 * u),
                                    color: cloudOn ? Theme.cream : Theme.dim, stroke: 2, width: 200 * u, maxLines: 2)
        cloud.position = CGPoint(x: area.minX + 108 * u, y: area.maxY - 16 * u)
        stage.addChild(cloud)
        // Free trial: unlock or restore the full game from here too (App Review looks for Restore).
        if !Purchase.shared.unlocked {
            let un = ButtonNode(art: "btn_primary", size: CGSize(width: 220 * u, height: 40 * u))
            un.setCaption(Loc.t("set.unlock"), size: 14 * u)
            un.position = CGPoint(x: area.maxX - 120 * u, y: area.maxY - 22 * u)
            un.zPosition = 5
            un.action = { [weak self] in
                let back = self?.back ?? { Director.shared.present(HomeScene()) }
                let pw = UnlockScene { let s = SettingsScene(); s.back = back; Director.shared.present(s) }; pw.laterReturns = true; Director.shared.present(pw)
            }
            stage.addChild(un); buttons.append(un)
        }
        leaveButton { [back] in back() }
    }

    /// Where Leave goes: Home by default, back into the run when opened from the pause menu.
    var back: () -> Void = { Director.shared.present(HomeScene()) }
}

/// Full music and sound credits (CC BY licences ask for them inside the app), read from Audio/CREDITS.txt.
final class CreditsScene: MenuScene {
    override var showsRunBar: Bool { false }
    override var backgroundArt: [String] { ["bg_menu"] }
    override var titleKey: String { "set.credits" }
    private let done: () -> Void
    init(done: @escaping () -> Void) { self.done = done; super.init(size: .zero) }
    required init?(coder: NSCoder) { fatalError() }

    override func build() {
        let url = Bundle.main.url(forResource: "CREDITS", withExtension: "txt", subdirectory: "Audio")
            ?? Bundle.main.url(forResource: "CREDITS", withExtension: "txt")
        let text = url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        let lines = text.components(separatedBy: "\n").filter { !$0.hasPrefix("===") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .dropFirst()   // the file's own title line
        let half = (lines.count + 1) / 2
        let colW = area.width * 0.47, ts = max(Theme.minText, 12 * u)
        for (c, chunk) in [Array(lines.prefix(half)), Array(lines.dropFirst(half))].enumerated() {
            var y = area.maxY - 56 * u
            for l in chunk {
                let t = l.trimmingCharacters(in: .whitespaces)
                let head = !l.hasPrefix(" ")
                let lab = Theme.label(t, size: ts, font: head ? Theme.title : Theme.number, color: head ? Theme.gold : Theme.cream, stroke: 2)
                lab.horizontalAlignmentMode = .left
                lab.position = CGPoint(x: area.minX + 8 * u + CGFloat(c) * (colW + area.width * 0.04), y: y)
                Theme.fit(lab, width: colW)
                stage.addChild(lab)
                y -= ts * 1.3
            }
        }
        leaveButton { [done] in done() }
    }
}

/// Pick a hero (locked ones show as dark silhouettes) and the Omen level, then start.
final class HeroSelectScene: MenuScene {
    override var showsRunBar: Bool { false }
    override var backgroundArt: [String] { ["bg_menu"] }
    override var titleKey: String { "select.title" }
    private var hero: HeroID = Store.profile.lastHero
    private var omen = -1   // -1: not chosen yet, the highest omen open to the hero is offered

    override func build() {
        let p = Store.profile
        if !(p.unlockedHeroes.contains(hero) || Purchase.shared.unlocked) || !Purchase.shared.heroOpen(hero) { hero = .knight }
        // The next rung is the default (R12: nobody found the omens, so a hero with stars won nine runs in ten).
        omen = omen < 0 ? p.maxOmen(for: hero) : min(omen, p.maxOmen(for: hero))
        let heroes = HeroID.allCases
        // R11: the cards end a little higher so the blurb below them can be two lines at 13 pt (it read as ~10 pt on SE).
        let top = area.maxY - 50 * u, bottom = area.minY + 130 * u
        let h = top - bottom
        let w = min(h * 0.62, (area.width - 4 * 12 * u) / 5)
        let total = 5 * w + 4 * 12 * u
        for (i, id) in heroes.enumerated() {
            let fr = CGRect(x: area.midX - total / 2 + CGFloat(i) * (w + 12 * u), y: bottom, width: w, height: h)
            let paid = !Purchase.shared.heroOpen(id)   // free trial: knight and witch only
            // The purchase promises «All 5 heroes»: a buyer gets them at once, without the run counts (R12: refund risk).
            let unlocked = (p.unlockedHeroes.contains(id) || Purchase.shared.unlocked) && !paid
            let b = ButtonNode(art: "panel_small", size: fr.size)
            b.position = CGPoint(x: fr.midX, y: fr.midY)
            let def = Heroes.hero(id)
            let pic = SKSpriteNode(texture: Art.first(["\(def.art)_master", "hero_\(def.art)_master"]))
            if let t = pic.texture { let k = min(fr.width * 0.86 / t.size().width, fr.height * 0.66 / t.size().height); pic.size = CGSize(width: t.size().width * k, height: t.size().height * k) }
            pic.position = CGPoint(x: 0, y: fr.height * 0.1); pic.zPosition = 1
            if !unlocked { pic.color = UIColor(red: 0.16, green: 0.13, blue: 0.24, alpha: 1); pic.colorBlendFactor = 0.85 }
            b.addChild(pic)
            let name = Theme.label(Loc.t("hero.\(id.rawValue)"), size: 15 * u, font: Theme.title, color: id == hero ? Theme.gold : Theme.cream)
            name.position = CGPoint(x: 0, y: -fr.height * 0.33); name.zPosition = 2
            Theme.fit(name, width: fr.width * 0.88)
            b.addChild(name)
            if !unlocked {
                let lock = Art.sprite("icon_locked", side: 34 * u); lock.position = CGPoint(x: 0, y: fr.height * 0.08); lock.zPosition = 3
                b.addChild(lock)
                // How to get this hero: the run count is always reachable, so show what is left of it.
                let need = Profile.unlockRuns   // witch 2, rogue 4, necromancer 6, alchemist 8
                let left = max(1, (need[id] ?? 1) - p.runs)
                let hint = Theme.paragraph(paid ? Loc.t("unlock.full") : Loc.t("unlock.runs", left), size: 12 * u, color: Theme.cream, width: fr.width * 0.84, maxLines: 3)
                hint.position = CGPoint(x: 0, y: -fr.height * 0.12); hint.zPosition = 3
                b.addChild(hint)
            }
            if id == hero {
                let glow = Art.sprite("vfx_rays", side: fr.width * 1.6); glow.blendMode = .add; glow.alpha = 0.35; glow.zPosition = -1
                glow.run(.repeatForever(.rotate(byAngle: .pi, duration: 8)))
                b.addChild(glow)
                b.setScale(1.04)
            }
            b.isEnabled = unlocked || paid
            if paid {
                b.action = { Purchase.offer { Director.shared.present(HeroSelectScene()) } }
            } else {
                b.action = { [weak self] in self?.hero = id; self?.omen = -1; self?.layout() }
            }
            stage.addChild(b); buttons.append(b)
        }
        // Hero blurb: up to two lines, centred in the band between the Begin row and the cards.
        let blurbS = max(Theme.minText + 1, 13.5 * u)
        let blurb = Theme.paragraph(Loc.t("hero.\(hero.rawValue).d"), size: blurbS, font: Theme.title, color: Theme.cream, stroke: 3,
                                    width: area.width * 0.92, maxLines: 2)
        let blurbLine = ((blurb.children.first as? SKLabelNode)?.fontSize ?? blurbS) * 1.22
        let bandBottom = area.minY + 64 * u + 23 * u + 4 * u, bandTop = bottom - 2 * u
        blurb.position = CGPoint(x: area.midX, y: (bandBottom + bandTop) / 2 + CGFloat(blurb.children.count - 1) * blurbLine / 2)
        blurb.zPosition = 4
        stage.addChild(blurb)

        // Omen picker.
        let maxO = p.maxOmen(for: hero)
        let oy = area.minY + 64 * u
        let ol = Theme.label(Loc.t("select.omen", omen), size: 16 * u, font: Theme.title, color: omen > 0 ? Theme.damage : Theme.dim)
        ol.position = CGPoint(x: area.midX - 170 * u, y: oy)
        stage.addChild(ol)
        for (dx, d) in [(-60 * u, -1), (60 * u, 1)] {
            let b = ButtonNode(art: d < 0 ? "nudge_down" : "nudge_up", size: CGSize(width: 30 * u, height: 30 * u))
            b.zRotation = -.pi / 2
            b.position = CGPoint(x: ol.position.x + dx * 1.6, y: oy)
            b.isEnabled = d < 0 ? omen > 0 : omen < maxO
            b.action = { [weak self] in self?.omen += d; self?.layout() }
            stage.addChild(b); buttons.append(b)
        }
        // What an omen is, in one line under the picker (the text existed since 1.0.1 and was never shown).
        let tipW = area.maxX - (area.minX + 136 * u) - 8 * u
        let tip = Theme.paragraph(Loc.t("omen.tip"), size: max(Theme.minText, 12.5 * u), color: Theme.dim, width: tipW, maxLines: 1)
        tip.position = CGPoint(x: area.minX + 136 * u + tipW / 2, y: area.minY + 24 * u)
        tip.zPosition = 4
        stage.addChild(tip)
        let start = ButtonNode(art: "btn_primary", size: CGSize(width: 210 * u, height: 46 * u))
        Theme.set(start.caption, Loc.t("select.start"), size: 19 * u, font: Theme.title)
        start.caption.verticalAlignmentMode = .center
        start.position = CGPoint(x: area.midX + 140 * u, y: oy)
        start.action = { [weak self] in
            guard let self else { return }
            Store.profile.lastHero = self.hero; Store.saveProfile()
            Director.shared.startRun(hero: self.hero, omen: self.omen)
        }
        stage.addChild(start); buttons.append(start)
        let back = ButtonNode(art: "btn_secondary", size: CGSize(width: 120 * u, height: 38 * u))
        Theme.set(back.caption, Loc.t("btn.back"), size: 15 * u, font: Theme.title)
        back.caption.verticalAlignmentMode = .center
        back.position = CGPoint(x: area.minX + 64 * u, y: area.minY + 22 * u)
        back.action = { Director.shared.present(HomeScene()) }
        stage.addChild(back); buttons.append(back)
    }
}

extension HomeScene {
    /// The week's trial in words before it starts: until R15 Home showed only the two rule names, not the hero, the
    /// omen or what the rules do («Glass Cannon» costs 10 max HP). Only existing strings, so all 22 languages have it.
    fileprivate func buildWeeklyCard(logo: SKSpriteNode, hasSave: Bool) {
        let week = Director.thisWeek
        let bw = min(220 * u, area.width * 0.3), bh = 44 * u
        let buttonsTop = area.minY + 4 * u + bh
        let w = min(500 * u, area.width * 0.7)
        let ts = 20 * u, hs = max(Theme.minText, 15 * u), ns = max(Theme.minText, 14 * u), ds = max(Theme.minText, 12.5 * u)
        var rows: [(String, CGFloat, String, UIColor)] = []   // text, size, font, colour
        rows.append((Loc.t("weekly"), ts, Theme.title, Theme.gold))
        rows.append((Loc.t("hero.\(week.hero.rawValue)") + "  ·  " + Loc.t("select.omen", week.omen), hs, Theme.title, Theme.cream))
        for r in [week.rule, week.rule2].compactMap({ $0 }) {
            rows.append((Loc.t("rule.\(r.rawValue)"), ns, Theme.title, Theme.gold))
            for line in Theme.wrap(Loc.t("ruled.\(r.rawValue)"), font: Theme.number, size: ds, width: w).prefix(3) {
                rows.append((line, ds, Theme.number, Theme.cream))
            }
        }
        if let best = Store.profile.dailyBest[week.key] { rows.append((Loc.t("weekly.best", best), hs, Theme.title, Theme.gold)) }
        let total = rows.reduce(CGFloat(0)) { $0 + $1.1 * 1.32 }
        // The plate's gold frame takes about 26 u above and below the text (first frames: the title sat on the frame).
        let pad = 28 * u
        var y = logo.position.y - logo.size.height / 2 - pad
        let foot = 12 * u   // R16: the last rule line sat on the plate's lower rail (SE, Thai descenders)
        if y - total - pad - foot < buttonsTop + 4 * u {
            // No room under the logo (small phones): the card takes the logo's place.
            logo.removeFromParent()
            y = min(area.maxY - pad, (area.maxY + buttonsTop) / 2 + (total + foot) / 2)
        }
        if let pt = Art.tex("panel_large") {
            let plate = SKSpriteNode(texture: pt)
            plate.centerRect = CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4)
            plate.size = CGSize(width: w + 80 * u, height: total + 2 * pad + foot)
            plate.position = CGPoint(x: area.midX, y: y - total / 2 - foot / 2)
            plate.zPosition = 5; plate.alpha = 0.94
            stage.addChild(plate)
        }
        for (text, size, font, color) in rows {
            let l = Theme.label(text, size: size, font: font, color: color, stroke: 3)
            l.verticalAlignmentMode = .center
            l.position = CGPoint(x: area.midX, y: y - size * 0.66); l.zPosition = 6
            Theme.fit(l, width: w)
            stage.addChild(l)
            y -= size * 1.32
        }
        let back = ButtonNode(art: "btn_secondary", size: CGSize(width: bw, height: bh))
        Theme.set(back.caption, Loc.t("btn.back"), size: 18 * u, font: Theme.title)
        back.caption.verticalAlignmentMode = .center
        back.position = CGPoint(x: area.midX - bw / 2 - 6 * u, y: area.minY + 4 * u + bh / 2); back.zPosition = 6
        back.action = { [weak self] in self?.weeklyCard = false; self?.layout() }
        stage.addChild(back); buttons.append(back)
        let go = ButtonNode(art: "btn_primary", size: CGSize(width: bw, height: bh))
        Theme.set(go.caption, Loc.t("select.start"), size: 18 * u, font: Theme.title)   // «Begin»: Home's «Continue» means a saved run
        go.caption.verticalAlignmentMode = .center
        go.position = CGPoint(x: area.midX + bw / 2 + 6 * u, y: back.position.y); go.zPosition = 6
        go.action = { [weak self] in
            // A saved run is asked about first, as before.
            if hasSave { self?.confirmNew = true; self?.confirmWeekly = true; self?.confirmDaily = false; self?.layout() }
            else { Director.shared.startWeekly() }
        }
        stage.addChild(go); buttons.append(go)
    }
}

/// End of a run: banner, numbers, stardust and anything newly unlocked.
final class RunEndScene: MenuScene {
    override var showsRunBar: Bool { false }
    let summary: RunSummary
    let earned: (stardust: Int, milestones: [Milestone], heroes: [HeroID])
    /// This hero's first win over the Weaver: the Star of Fate rises behind the banner and its card joins the stats.
    var keepsake = false
    /// Medals earned by this run that this screen does not already show (arcana and the Star of Fate have their own moment).
    var medals: [Achievement] = []
    /// A free player's run that cleared act 1 and was closed at the offer (R15): shown as a result, not a defeat.
    var trialCleared = false
    /// R15: why a ranked run did not go on its table (a day's second attempt, or the day turned), as a short stamp.
    var rankNote: String?
    private var toasted = false
    init(summary: RunSummary, earned: (stardust: Int, milestones: [Milestone], heroes: [HeroID])) {
        self.summary = summary; self.earned = earned; super.init(size: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var backgroundArt: [String] { ["bg_menu"] }
    override var titleKey: String { "" }

    override func build() {
        if !medals.isEmpty, !toasted { toasted = true; MedalToast.show(medals, in: stage, area: area, u: u, after: 1.6) }
        // R15: a free player's cleared act 1 is a result, not a defeat: «Act I Cleared» on the victory banner.
        let good = summary.won || trialCleared
        let banner = Art.sprite(good ? "banner_victory" : "banner_defeat", width: min(area.width * 0.42, 330 * u))
        banner.position = CGPoint(x: area.midX, y: area.maxY - banner.size.height / 2)
        banner.zPosition = 5
        stage.addChild(banner)
        let bt = Theme.label(trialCleared ? Loc.t("finale.title", "I") : Loc.t(summary.won ? "victory" : "defeat"), size: 30 * u, font: Theme.title, color: good ? Theme.gold : Theme.damage)
        Theme.fit(bt, width: banner.size.width * 0.62)
        bt.position = CGPoint(x: 0, y: banner.size.height * 0.02); bt.zPosition = 1
        Theme.fit(bt, width: banner.size.width * 0.55)
        banner.addChild(bt)
        if good { FX.bloom(keepsake ? "vfx_star_of_fate" : "vfx_rays", in: stage, at: banner.position, side: area.width * 0.7, z: 4, duration: keepsake ? 3.2 : 2.5, spin: keepsake ? 0.25 : 0.6, peak: 0.6) }
        let s = summary.stats
        let rows: [(String, String)] = [
            (Loc.t("end.reached"), Loc.t("end.act", summary.act)),
            (Loc.t("end.kills"), "\(s.kills)"),
            (Loc.t("end.combos"), "\(s.combos)"),
            (Loc.t("end.biggest"), "\(s.biggestHit)"),
            (Loc.t("end.gold"), "\(s.goldEarned)"),
            (Loc.t("end.score"), "\(summary.score)"),
        ]
        var y = banner.position.y - banner.size.height / 2 - 16 * u
        for (i, (k, v)) in rows.enumerated() {
            let a = Theme.label(k, size: 15 * u, font: Theme.title, color: Theme.cream, stroke: 3)
            a.horizontalAlignmentMode = .right; a.position = CGPoint(x: area.midX - 10 * u, y: y)
            let b = Theme.label(v, size: 17 * u, color: Theme.gold)
            b.horizontalAlignmentMode = .left; b.position = CGPoint(x: area.midX + 10 * u, y: y)
            let start = 0.25 + 0.32 * Double(i)
            for n in [a, b] { n.alpha = 0; n.run(.sequence([.wait(forDuration: start), .fadeIn(withDuration: 0.15)])); stage.addChild(n) }
            // Numbers count up with rising ticks, then land with a pop.
            if let target = Int(v), target > 0 {
                Theme.set(b, "0", size: 17 * u, color: Theme.gold)
                let dur = 0.28
                b.run(.sequence([.wait(forDuration: start),
                                 .customAction(withDuration: dur) { [weak self] node, t in
                                     guard let self, let l = node as? SKLabelNode else { return }
                                     let k = min(1, t / CGFloat(dur))
                                     Theme.set(l, "\(Int((Double(target) * Double(k)).rounded()))", size: 17 * self.u, color: Theme.gold)
                                 },
                                 .run { Sound.shared.play(.tick, volume: 0.6, pitch: Sound.step(i)) },
                                 .scale(to: 1.25, duration: 0.06), .scale(to: 1, duration: 0.08)]))
            }
            // A weekly attempt that sets the week's best is celebrated the same way (R14).
            let weekBest = rankNote == nil && (summary.daily.map { $0.contains("-W") && summary.score == (Store.profile.dailyBest[$0] ?? Int.max) } ?? false)   // == : an abandoned attempt is not recorded and must not be praised (R15)
            if i == rows.count - 1, summary.score > 0,
               weekBest || (summary.daily == nil && Store.profile.runs > 1 && summary.score >= Store.profile.bestScore) {
                let nb = Theme.label(Loc.t("end.newbest"), size: 15 * u, font: Theme.title, color: Theme.damage, stroke: 3)
                nb.horizontalAlignmentMode = .left
                nb.position = CGPoint(x: b.position.x + 70 * u, y: y); nb.zRotation = 0.12
                nb.alpha = 0; nb.setScale(2)
                nb.run(.sequence([.wait(forDuration: start + 0.45), .group([.fadeIn(withDuration: 0.1), .scale(to: 1, duration: 0.15)]),
                                  .run { Sound.shared.play(.heavy); Haptics.hit(0.6) }]))
                stage.addChild(nb)
            }
            if i == rows.count - 1, let note = rankNote, !weekBest {
                let nl = Theme.label(note, size: max(Theme.minText, 13 * u), font: Theme.title, color: Theme.fate, stroke: 3)
                nl.horizontalAlignmentMode = .left
                nl.position = CGPoint(x: b.position.x + 70 * u, y: y)
                Theme.fit(nl, width: 110 * u)
                nl.alpha = 0
                nl.run(.sequence([.wait(forDuration: start + 0.45), .fadeIn(withDuration: 0.2)]))
                stage.addChild(nl)
            }
            y -= 19 * u
        }
        let dust = Theme.label(Loc.t("end.stardust", earned.stardust), size: 22 * u, color: Theme.fate)
        dust.position = CGPoint(x: area.midX, y: y - 4 * u)
        dust.alpha = 0; dust.setScale(0.4)
        let dustAt = 0.35 + 0.32 * Double(rows.count)
        dust.run(.sequence([.wait(forDuration: dustAt), .group([.fadeIn(withDuration: 0.2), .scale(to: 1, duration: 0.3)]),
                            .run { Sound.shared.play(.fateFull); Haptics.hit(0.7) }]))
        if earned.stardust > 0 {
            run(.wait(forDuration: dustAt)) { [weak self] in
                guard let self else { return }
                FX.burst(in: self.stage, at: dust.position, count: 14, radius: 70 * self.u, size: 10 * self.u, color: Theme.fate)
            }
        }
        stage.addChild(dust)
        // R15 (sound): the star-ready chime waits for the keepsake's and the new hero's own sounds instead of landing
        // inside the fanfare.
        let cardsSound = (keepsake && Art.has("card_star_of_fate") ? 2.9 : 0) + (earned.heroes.contains { Purchase.shared.heroOpen($0) } ? (keepsake && Art.has("card_star_of_fate") ? 1.3 : 3.0) : 0)   // a hero alone plays the long fanfare; a locked hero is silent
        addNextStarBar(below: dust.position, appearAt: dustAt + 0.3, readyAfter: cardsSound > 0 ? dustAt + 0.6 + cardsSound : 0)
        // R11: everything beside the stats keeps clear of the astrolabe painted in the middle of bg_menu
        // (ring and side gems span ~35% of the picture's width): new heroes in a column on its left,
        // the arcana fan on its right.
        var dialHalf = area.width * 0.2
        if let t = Art.first(backgroundArt + ["bg_menu"]), t.size().width > 0, t.size().height > 0 {
            dialHalf = t.size().width * max(size.width / t.size().width, size.height / t.size().height) * 0.175
        }
        let leftRoom = max(90 * u, size.width / 2 - dialHalf - 8 * u - area.minX)
        let rightRoom = max(90 * u, area.maxX - (size.width / 2 + dialHalf + 8 * u))
        // A newly unlocked hero gets a card: portrait, name, a fanfare.
        // Free trial: a hero that needs the full game is never celebrated as "new" (it read as bait): it is shown
        // greyed with a padlock and «Full game», with no fanfare.
        let newHeroes = Array(earned.heroes.prefix(2))
        let showKeepsake = keepsake && Art.has("card_star_of_fate")
        let heroLabelW = min(170 * u, leftRoom - 8 * u)
        for (i, h) in newHeroes.enumerated() {
            let def = Heroes.all.first { $0.id == h }
            let paid = !Purchase.shared.heroOpen(h)
            let card = SKNode()
            let art = def?.art ?? "knight"
            let ph = newHeroes.count > 1 ? 78 * u : 92 * u
            let p = Art.sprite(Art.has("\(art)_master") ? "\(art)_master" : "hero_\(art)_master", height: ph)
            if p.size.width > heroLabelW, p.size.width > 0 { p.size = CGSize(width: heroLabelW, height: p.size.height * heroLabelW / p.size.width) }
            p.zPosition = 0
            card.addChild(p)
            let heroName = Loc.t("hero.\(h.rawValue)")
            let n = Theme.label(paid ? heroName + " · " + Loc.t("unlock.full") : Loc.t("end.newHero", heroName), size: 14 * u,
                                font: Theme.title, color: paid ? Theme.dim : Theme.gold, stroke: 3)
            n.position = CGPoint(x: 0, y: -ph / 2 - 12 * u); n.zPosition = 2
            Theme.fit(n, width: heroLabelW); card.addChild(n)
            if paid {
                p.color = UIColor(red: 0.16, green: 0.13, blue: 0.24, alpha: 1); p.colorBlendFactor = 0.85
                let lock = Art.sprite("icon_locked", side: 30 * u); lock.zPosition = 1
                card.addChild(lock)
            }
            // One card sits beside the stats; two stack in the column (side by side the second ran onto the dial).
            var cy = area.midY - 10 * u
            if newHeroes.count > 1 { cy += (i == 0 ? 62 : -48) * u }
            card.position = CGPoint(x: area.minX + leftRoom / 2, y: cy)
            card.zPosition = 6
            card.alpha = 0
            // The keepsake of a first win comes first, alone; the new heroes follow in the same column (R14: a first
            // win that also opened a hero never showed the keepsake at all).
            let at = dustAt + 0.5 + 0.3 * Double(i) + (showKeepsake ? 2.4 : 0)
            if paid {
                card.run(.sequence([.wait(forDuration: at), .fadeAlpha(to: 0.9, duration: 0.3)]))
            } else {
                card.setScale(0.3)
                card.run(.sequence([.wait(forDuration: at),
                                    .group([.fadeIn(withDuration: 0.2), .scale(to: 1.08, duration: 0.2)]), .scale(to: 1, duration: 0.1),
                                    .run { if i == 0 && !showKeepsake { Sound.shared.play(.fanfare, volume: 0.8) } else { Sound.shared.play(i == 0 ? .evolve : .sparkle) } }]))   // one fanfare a screen: after the keepsake's, the hero gets a shorter sound
            }
            stage.addChild(card)
        }
        if showKeepsake {
            let ch = min(150 * u, area.height * 0.5)
            let card = Art.sprite("card_star_of_fate", height: ch)
            let cw = min(leftRoom - 8 * u, 170 * u)
            if card.size.width > cw, card.size.width > 0 { card.size = CGSize(width: cw, height: card.size.height * cw / card.size.width) }
            card.position = CGPoint(x: area.minX + leftRoom / 2, y: area.midY - 2 * u); card.zPosition = 6
            let n = Theme.label(Loc.t("end.keepsake", Loc.t("hero.\(summary.hero.rawValue)")), size: 13 * u, font: Theme.title, color: Theme.gold, stroke: 3)
            n.position = CGPoint(x: 0, y: -card.size.height / 2 - 11 * u); n.zPosition = 2
            Theme.fit(n, width: cw); card.addChild(n)
            card.alpha = 0; card.setScale(0.3)
            var steps: [SKAction] = [.wait(forDuration: dustAt + 0.5),
                                     .group([.fadeIn(withDuration: 0.25), .scale(to: 1.08, duration: 0.25)]), .scale(to: 1, duration: 0.12),
                                     .run { Sound.shared.play(.fanfare, volume: 0.8); Haptics.hit(0.8) }]
            // New heroes share this column: the keepsake makes way for them.
            if !newHeroes.isEmpty { steps += [SKAction.wait(forDuration: 1.7), SKAction.fadeOut(withDuration: 0.3), SKAction.removeFromParent()] }
            card.run(.sequence(steps))
            stage.addChild(card)
        }
        // A milestone that unlocks a tarot card flips that card in on the right, with its name on the plate.
        // R11: each card covers only the outer tenth of the one under it, so every name plate (the middle half of
        // a card's foot) stays whole («ierophant» was cut by the Moon card); the fan shrinks to fit beside the dial.
        let unlockCards = earned.milestones.compactMap { m in ArcanaID.allCases.first { $0.milestone == m } }
        let fanCards = Array(unlockCards.prefix(3))
        var cardAspect: CGFloat = 0.65
        if let a0 = fanCards.first, let t = Art.tex(a0.art), t.size().height > 0 { cardAspect = t.size().width / t.size().height }
        let fanStep: CGFloat = 0.9
        let fanSpan = 1 + fanStep * CGFloat(max(0, fanCards.count - 1)) + 0.05   // in card widths, with room for the tilt
        let cardH = min(150 * u, area.height * 0.42, (rightRoom - 2 * u) / fanSpan / cardAspect)
        for (i, a) in fanCards.enumerated() {
            // R15: the name on the card's plate is 4.5% of its height (6 pt on SE): here the names go under the fan at full size.
            let c = Art.arcanaCard(a, height: cardH, named: false)
            let cw = c.size.width
            c.position = CGPoint(x: area.maxX - 2 * u - cw / 2 - CGFloat(i) * cw * fanStep, y: area.midY + 10 * u - CGFloat(i) * 6 * u)
            c.zPosition = 6 + CGFloat(i)
            c.zRotation = CGFloat(i) * 0.05
            c.xScale = 0.02; c.alpha = 0
            let at = dustAt + 0.6 + 0.35 * Double(i)
            c.run(.sequence([.wait(forDuration: at), .fadeIn(withDuration: 0.05),
                             .scaleX(to: 1.1, duration: 0.18), .scaleX(to: 1, duration: 0.08),
                             .run { Sound.shared.play(.sparkle); Haptics.hit(0.5) }]))
            stage.addChild(c)
            run(.wait(forDuration: at + 0.2)) { [weak self] in
                guard let self else { return }
                FX.burst(in: self.stage, at: c.position, count: 10, radius: cardH * 0.5, size: 9 * self.u, color: Theme.gold)
            }
        }
        if !fanCards.isEmpty {
            let ns = max(Theme.minText, 13 * u)
            let cw = cardH * cardAspect
            let fanW = cw * (1 + fanStep * CGFloat(fanCards.count - 1))
            let names = fanCards.reversed().map { Loc.t("arc.\($0.rawValue)").replacingOccurrences(of: " ", with: "\u{00A0}") }.joined(separator: "  ·  ")
            let lines = Array(Theme.wrap(names, font: Theme.title, size: ns, width: rightRoom - 4 * u).prefix(3))
            let fanBottom = area.midY + 10 * u - CGFloat(fanCards.count - 1) * 6 * u - cardH / 2
            for (k, line) in lines.enumerated() {
                let l = Theme.label(line, size: ns, font: Theme.title, color: Theme.gold, stroke: 3)
                l.position = CGPoint(x: area.maxX - 2 * u - fanW / 2, y: fanBottom - 6 * u - ns * (0.9 + 1.25 * CGFloat(k)))
                l.zPosition = 9; l.alpha = 0
                Theme.fit(l, width: rightRoom - 4 * u)
                l.run(.sequence([.wait(forDuration: dustAt + 0.9 + 0.35 * Double(fanCards.count - 1)), .fadeIn(withDuration: 0.25)]))
                stage.addChild(l)
            }
        }
        let shownArcana = Set(unlockCards.prefix(3).compactMap { $0.milestone })
        let extra: [String] = earned.milestones.filter { !shownArcana.contains($0) }.map { Loc.t("end.milestone", Loc.t("ms.\($0.rawValue)")) }
        if !extra.isEmpty {
            let e = Theme.label(extra.prefix(3).joined(separator: "  ·  "), size: 13 * u, font: Theme.title, color: Theme.gold, stroke: 3)
            e.position = CGPoint(x: area.midX, y: dust.position.y - 70 * u)
            Theme.fit(e, width: area.width * 0.9)
            stage.addChild(e)
        }
        let b = ButtonNode(art: "btn_primary", size: CGSize(width: 180 * u, height: 38 * u))
        Theme.set(b.caption, Loc.t("btn.continue"), size: 16 * u, font: Theme.title)
        b.caption.verticalAlignmentMode = .center
        b.position = CGPoint(x: area.maxX - 100 * u, y: area.minY + 20 * u)
        b.action = { Director.shared.present(HomeScene()) }
        stage.addChild(b); buttons.append(b)
        // 1.0.2 (S4): «one more run» in one tap. Same hero; after a win the next omen, after a loss the same one.
        // Not after a daily or weekly run (those have their own buttons) and not for a hero the trial does not play.
        if summary.daily == nil, Purchase.shared.heroOpen(summary.hero) {
            let hero = summary.hero
            let omen = min(Store.profile.maxOmen(for: hero), summary.omen + (summary.won ? 1 : 0))
            let a = ButtonNode(art: "btn_secondary", size: CGSize(width: 200 * u, height: 38 * u))
            a.setCaption(Loc.t("end.again", Loc.t("hero.\(hero.rawValue)")), size: 15 * u)
            a.position = CGPoint(x: b.position.x - 90 * u - 100 * u - 10 * u, y: b.position.y)
            a.action = { Director.shared.startRun(hero: hero, omen: omen) }
            stage.addChild(a); buttons.append(a)
        } else if let key = summary.daily, key.contains("-W"), key == Director.thisWeek.key {
            // The week's trial can be tried again all week: one tap, like a normal run (R14).
            let a = ButtonNode(art: "btn_secondary", size: CGSize(width: 200 * u, height: 38 * u))
            a.setCaption(Loc.t("end.again", Loc.t("hero.\(summary.hero.rawValue)")), size: 15 * u)
            a.position = CGPoint(x: b.position.x - 90 * u - 100 * u - 10 * u, y: b.position.y)
            a.action = { Director.shared.startWeekly() }
            stage.addChild(a); buttons.append(a)
        }
    }

    /// Progress to this hero's next constellation star: the bar fills from before this run to now, so every run visibly moves it.
    private func addNextStarBar(below p: CGPoint, appearAt t: TimeInterval, readyAfter: TimeInterval = 0) {
        let p0 = Store.profile
        // A free player's goal is never a star of the full game (R14: after the third star the bar counted toward a
        // star they cannot buy): the nearest medal takes its place.
        let stars = Constellation.talents(for: summary.hero)
        guard let next = stars.enumerated().first(where: { !p0.talents.contains($0.element.id) }).flatMap({ Purchase.shared.starOpen($0.offset) ? $0.element : nil }) else {
            // 1.0.2: a goal is always in sight. With every star lit, the nearest medal of the hall takes the bar's place.
            let open = Achievement.allCases.filter { !$0.earned(in: p0) }
            let near = open.max { x, y in
                let a = x.progress(in: p0), b = y.progress(in: p0)
                return a.have * b.need < b.have * a.need
            }
            guard let m = near else { return }
            let g = m.progress(in: p0)
            let text = Loc.t("end.nextmedal", HallScene.name(m)) + (g.need > 1 ? "  \(g.have) / \(g.need)" : "")
            let l = Theme.label(text, size: 13 * u, color: Theme.cream, stroke: 3)
            l.position = CGPoint(x: p.x, y: p.y - 34 * u); l.zPosition = 5; l.alpha = 0
            Theme.fit(l, width: 300 * u)
            stage.addChild(l)
            l.run(.sequence([.wait(forDuration: t), .fadeIn(withDuration: 0.2)]))
            return
        }
        let now = p0.stardust, before = max(0, now - earned.stardust)
        let w = 220 * u, h = 12 * u
        let node = SKNode(); node.position = CGPoint(x: p.x, y: p.y - 30 * u); node.alpha = 0; node.zPosition = 5
        let f0 = min(1, CGFloat(before) / CGFloat(next.cost)), f1 = min(1, CGFloat(now) / CGFloat(next.cost))
        // The bar is painted (art 433): a bronze frame with a star at its end and a stardust strip in its groove.
        // The strip is shown through a mask that grows from the left, so the stardust is revealed, not stretched.
        let fill = SKSpriteNode(color: .white, size: .zero)
        var labelY = -h - 6 * u
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        if let ft = Art.tex("ui_star_bar_frame"), let st = Art.tex("ui_star_bar_fill") {
            let fw = w * 1.06, fh = fw * ft.size().height / ft.size().width
            let gx0 = fw * (34.0 / 640 - 0.5), gw = fw * (543.0 / 640), gh = fh * (22.0 / 78)
            let strip = SKSpriteNode(texture: SKTexture(rect: CGRect(x: 0, y: 0.25, width: 1, height: 0.5), in: st), size: CGSize(width: gw, height: gh))
            strip.anchorPoint = CGPoint(x: 0, y: 0.5)
            // Over the frame: its groove is painted opaque, so the stardust lies in it, not under it.
            let crop = SKCropNode(); crop.position = CGPoint(x: gx0, y: 0); crop.zPosition = 2
            fill.size = CGSize(width: gw, height: gh * 1.2)
            crop.maskNode = fill; crop.addChild(strip); node.addChild(crop)
            let frame = SKSpriteNode(texture: ft, size: CGSize(width: fw, height: fh)); frame.zPosition = 1
            node.addChild(frame)
            labelY = -fh / 2 - 7 * u
        } else {
            fill.color = Theme.fate; fill.size = CGSize(width: w - 4 * u, height: h - 4 * u)
            fill.position = CGPoint(x: -w / 2 + 2 * u, y: 0); node.addChild(fill)
        }
        fill.xScale = max(0.001, f0)
        // A free player whose next star belongs to the full game is not told «a new star can be lit»: the bar and
        // the numbers stay, the celebration does not (the meeting called the old line bait).
        let index = Constellation.talents(for: summary.hero).firstIndex { $0.id == next.id } ?? 0
        let ready = now >= next.cost && Purchase.shared.starOpen(index)
        let text = ready ? Loc.t("end.starready") : Loc.t("end.nextstar", min(now, next.cost), next.cost)
        let l = Theme.label(text, size: 13 * u, color: ready ? Theme.gold : Theme.cream, stroke: 3)
        l.position = CGPoint(x: 0, y: labelY); Theme.fit(l, width: w + 60 * u); node.addChild(l)
        stage.addChild(node)
        node.run(.sequence([.wait(forDuration: t), .fadeIn(withDuration: 0.2)]))
        fill.run(.sequence([.wait(forDuration: t + 0.25), .scaleX(to: max(0.001, f1), duration: 0.9)]))
        if ready {
            let at = max(t + 1.15, readyAfter)
            l.run(.sequence([.wait(forDuration: at + 0.05), .repeatForever(.sequence([.scale(to: 1.08, duration: 0.5), .scale(to: 1, duration: 0.5)]))]))
            run(.wait(forDuration: at)) { [weak self] in
                guard let self else { return }
                Sound.shared.play(.fateFull); Haptics.hit(0.5)
                FX.burst(in: self.stage, at: node.position, count: 18, radius: 80 * self.u, size: 9 * self.u, color: Theme.gold)
            }
        }
    }
}

/// "Write to us": opens Mail with the game version, device and language already filled in.
enum Feedback {
    static let address = "dawnwell.app+reelborn@gmail.com"
    static func open() {
        let info = Bundle.main.infoDictionary
        let ver = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        let body = "\n\n—\nReelborn \(ver) · iOS \(UIDevice.current.systemVersion) · \(Loc.lang)"
        var c = URLComponents()
        c.scheme = "mailto"; c.path = address
        c.queryItems = [URLQueryItem(name: "subject", value: "Reelborn \(ver)"), URLQueryItem(name: "body", value: body)]
        guard let url = c.url else { return }
        // No mail app: copy the address so the player can still write to us.
        UIApplication.shared.open(url) { ok in
            guard !ok else { return }
            UIPasteboard.general.string = address
            if let scene = Director.shared.view?.scene {
                FX.shout(Loc.t("set.copied", address), in: scene, at: CGPoint(x: scene.size.width / 2, y: scene.size.height * 0.2),
                         size: 16, hold: 2.2, maxWidth: scene.size.width * 0.9)
            }
        }
    }
}
