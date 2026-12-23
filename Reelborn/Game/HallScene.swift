import SpriteKit
import ReelbornCore

/// The Hall of Glory (1.0.2): every achievement as a medal on one screen, no scrolling. Three rows of eleven:
/// the 22 arcana feats, then the five Stars of Fate and the six general medals. A medal not earned yet stands
/// in its iron frame with a darkened picture (greyed, never hidden) and still tells how to earn it.
/// All pictures are Igor's art: frames 416/424, panel 425, emblems 429, shine 426.
final class HallScene: MenuScene {
    override var showsRunBar: Bool { false }
    override var backgroundArt: [String] { ["bg_hall", "bg_codex", "bg_menu"] }
    override var titleKey: String { "hall.title" }
    private var selected: Achievement?
    enum Tab { case medals, records }
    var tab = Tab.medals
    /// The boards as last loaded; asked from Game Center once each time the hall opens.
    private var tables: [String: GameCenter.Table] = [:]
    private var asked = false
    /// Tables whose load came back with nothing (offline, Game Center unreachable).
    private var failed: Set<String> = []

    /// Medals the player has already seen as earned: a new one shines the next time the hall opens.
    private static let seenKey = "hall.seen"
    static var seen: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: seenKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: seenKey) }
    }
    /// How many earned medals the player has not looked at yet (the badge beside the Home button).
    static func fresh(in p: Profile) -> Int { Achievement.earned(in: p).filter { !seen.contains($0.id) }.count }

    static func art(_ a: Achievement) -> [String] {
        switch a {
        case .arcana(let m):
            let id: String
            switch m {
            case .highPriestess: id = "priestess"
            case .hangedMan: id = "hanged_man"
            default: id = m.rawValue
            }
            return ["arcana_\(id)", "arcana_back"]
        case .starOfFate(let h):
            let art = Heroes.all.first { $0.id == h }?.art ?? h.rawValue
            return ["\(art)_master", "hero_\(art)_master"]
        default: return ["ach_\(a.id)", "icon_rank_laurel"]
        }
    }
    static func name(_ a: Achievement) -> String {
        switch a {
        case .arcana(let m): return Loc.t("ms.\(m.rawValue)")
        case .starOfFate(let h): return Loc.t("end.keepsake", Loc.t("hero.\(h.rawValue)"))
        default: return Loc.t("ach.n.\(a.id)")
        }
    }
    static func how(_ a: Achievement) -> String {
        switch a {
        case .arcana(let m): return Loc.t("ach.d.\(m.rawValue)")
        case .starOfFate(let h): return Loc.t("ach.d.keepsake", Loc.t("hero.\(h.rawValue)"))
        default: return Loc.t("ach.d.\(a.id)")
        }
    }

    /// A medal: the frame (gold or iron) with the picture inside its round window.
    private func medal(_ a: Achievement, earned: Bool, side: CGFloat) -> ButtonNode {
        let b = ButtonNode(art: earned ? "medal_frame_empty" : (Art.has("medal_frame_locked") ? "medal_frame_locked" : "medal_frame_empty"),
                           size: CGSize(width: side, height: side))
        let pic = SKSpriteNode(texture: Art.first(Self.art(a)))
        if let t = pic.texture, t.size().width > 0, t.size().height > 0 {
            // The window is 0.72 of the frame. A round emblem fills it; a tall card or a figure fits inside its circle.
            let ts = t.size()
            let round = abs(ts.width / ts.height - 1) < 0.08
            let k = round ? side * 0.72 / ts.width : side * 0.78 / (ts.width * ts.width + ts.height * ts.height).squareRoot()
            pic.size = CGSize(width: ts.width * k, height: ts.height * k)
        }
        pic.zPosition = 0.5
        if !earned { pic.color = UIColor(red: 0.10, green: 0.12, blue: 0.20, alpha: 1); pic.colorBlendFactor = 0.55 }
        b.addChild(pic)
        return b
    }

    /// Two tabs on the title row, right of the title: Medals and Records.
    private func addTabs() {
        let w = 96 * u, h = 30 * u
        for (i, (t, key)) in [(Tab.records, "hall.records"), (Tab.medals, "hall.medals")].enumerated() {
            let b = ButtonNode(art: t == tab ? "btn_primary" : "btn_secondary", size: CGSize(width: w, height: h))
            Theme.set(b.caption, Loc.t(key), size: 13 * u, font: Theme.title)
            b.caption.verticalAlignmentMode = .center
            Theme.fit(b.caption, width: w * 0.8)
            b.position = CGPoint(x: area.maxX - w / 2 - 4 * u - CGFloat(i) * (w + 6 * u), y: area.maxY - 22 * u)
            b.zPosition = 6
            b.action = { [weak self] in guard let self, self.tab != t else { return }; self.tab = t; self.layout() }
            stage.addChild(b); buttons.append(b)
        }
    }

    private func addBack() {
        let back = ButtonNode(art: "btn_secondary", size: CGSize(width: 110 * u, height: 36 * u))
        Theme.set(back.caption, Loc.t("btn.back"), size: 14 * u, font: Theme.title)
        Theme.fit(back.caption, width: back.size.width * 0.8)
        back.caption.verticalAlignmentMode = .center
        back.position = CGPoint(x: area.minX + 58 * u, y: area.minY + 20 * u)
        back.zPosition = 6
        back.action = { Director.shared.present(HomeScene()) }
        stage.addChild(back); buttons.append(back)
    }

    /// One line of a board on its plate: place (a medal for the first three), name, score.
    private func row(_ r: GameCenter.Row?, name: String, score: Int?, width: CGFloat, at p: CGPoint) {
        let me = r?.me ?? true
        let art = me && Art.has("ui_rank_row_me") ? "ui_rank_row_me" : "ui_rank_row"
        let plate = Art.sprite(art, width: width)
        plate.position = p; plate.zPosition = 5
        stage.addChild(plate)
        let h = plate.size.height
        let sx = p.x - width / 2 + width * 0.09
        if let rank = r?.rank, rank >= 1, rank <= 3, Art.has("rank_medal_gold") {
            let m = Art.sprite(["rank_medal_gold", "rank_medal_silver", "rank_medal_bronze"][rank - 1], height: h * 0.98)
            m.position = CGPoint(x: sx, y: p.y); m.zPosition = 6
            stage.addChild(m)
        } else {
            let n = Theme.label(r.map { "\($0.rank)" } ?? "–", size: max(Theme.minText, h * 0.3), color: Theme.gold)
            n.verticalAlignmentMode = .center
            n.position = CGPoint(x: sx, y: p.y); n.zPosition = 6
            Theme.fit(n, width: h * 0.52)
            stage.addChild(n)
        }
        let nl = Theme.label(name, size: max(Theme.minText, h * 0.3), font: Theme.title, color: me ? Theme.gold : Theme.cream)
        nl.horizontalAlignmentMode = .left; nl.verticalAlignmentMode = .center
        nl.position = CGPoint(x: p.x - width / 2 + width * 0.2, y: p.y); nl.zPosition = 6
        Theme.fit(nl, width: width * 0.53)
        stage.addChild(nl)
        let sl = Theme.label(score.map { "\($0)" } ?? "–", size: max(Theme.minText, h * 0.28), color: Theme.gold)
        sl.verticalAlignmentMode = .center
        sl.position = CGPoint(x: p.x - width / 2 + width * 0.874, y: p.y); sl.zPosition = 6
        Theme.fit(sl, width: width * 0.15)
        stage.addChild(sl)
    }

    /// Records: the week's board on the left, the day's on the right. Four places and the player's own line.
    private func buildRecords() {
        let boards: [(String, String, String)] = [(GameCenter.weeklyBoard, "weekly", Director.thisWeek.key),
                                                  (GameCenter.dailyBoard, "daily", Director.today.key)]
        // Signing in (or out) while the tab is open loads the tables again.
        GameCenter.onChange = { [weak self] in
            guard let self, self.stage.parent != nil else { return }
            self.asked = false; self.tables = [:]; self.failed = []
            if self.tab == .records { self.layout() }
        }
        if !asked {
            asked = true
            GameCenter.resend()
            for (id, _, _) in boards {
                GameCenter.load(id, count: 5) { [weak self] t in
                    guard let self else { return }
                    if let t { self.tables[id] = t } else { self.failed.insert(id) }
                    if self.tab == .records, self.stage.parent != nil { self.layout() }
                }
            }
        }
        let top = area.maxY - 48 * u, bottom = area.minY + 46 * u
        let headH = 22 * u, gap = 3 * u
        let colW = min(area.width / 2 - 14 * u, 330 * u)
        let rowH = min((top - bottom - headH) / 5 - gap, colW * 146 / 814)
        let rowW = rowH * 814 / 146
        for (i, (id, key, period)) in boards.enumerated() {
            let cx = area.midX + (i == 0 ? -1 : 1) * (area.width / 4)
            let head = Theme.label(Loc.t(key), size: 16 * u, font: Theme.title, color: Theme.gold)
            head.position = CGPoint(x: cx, y: top - headH / 2); head.zPosition = 6
            Theme.fit(head, width: rowW)
            stage.addChild(head)
            let t = tables[id]
            let mine = t?.me
            // Five lines in all: without a place of the player's own, four places and the own line below them
            // (R14: five strangers and the own line made six, and the sixth covered Back).
            var lines: [GameCenter.Row] = Array((t?.top ?? []).prefix(mine == nil ? 4 : 5))
            // The player's own line always shows: in place if it is among the first, else as the fifth line.
            if let m = mine, !lines.contains(where: { $0.me }) { lines = Array(lines.prefix(4)) + [m] }
            var y = top - headH - rowH / 2
            for r in lines {
                row(r, name: r.name, score: r.score, width: rowW, at: CGPoint(x: cx, y: y))
                y -= rowH + gap
            }
            if mine == nil {
                // Not on the board (or no Game Center): the player's own best of this period, without a place.
                row(nil, name: GameCenter.playerName ?? Loc.t("hall.you"), score: GameCenter.best(for: period), width: rowW, at: CGPoint(x: cx, y: y))
                y -= rowH + gap
            }
            if lines.isEmpty {
                let canSign = GameCenter.canSignIn
                // Signed in: «nobody yet» only once the table really came back empty; a failed load says so.
                let text = !GameCenter.signedIn ? Loc.t("hall.signin") : t != nil ? Loc.t("hall.empty") : failed.contains(id) ? Loc.t("hall.offline") : ""
                let hint = Theme.paragraph(text, size: 13 * u,
                                           color: canSign ? Theme.gold : Theme.dim, width: rowW * 0.9, maxLines: 3)
                hint.position = CGPoint(x: cx, y: y - 4 * u); hint.zPosition = 6
                stage.addChild(hint)
                if canSign {
                    // Tapping the hint opens Apple's sign-in sheet (the one system screen the game allows).
                    let tap = ButtonNode(art: "", size: CGSize(width: rowW, height: 60 * u))
                    tap.position = CGPoint(x: cx, y: y - 16 * u); tap.zPosition = 7
                    tap.action = { GameCenter.signIn() }
                    stage.addChild(tap); buttons.append(tap)
                }
            }
        }
        let eqW = area.width - 2 * 128 * u
        let eq = Theme.paragraph(Loc.t("hall.equal"), size: max(Theme.minText, 12.5 * u), color: Theme.cream, width: eqW, maxLines: 2)
        eq.position = CGPoint(x: area.midX, y: area.minY + 26 * u); eq.zPosition = 6
        stage.addChild(eq)
    }

    override func build() {
        addTabs()
        if tab == .records { buildRecords(); addBack(); return }
        let p = Store.profile
        let all = Achievement.allCases
        let earned = Set(all.filter { $0.earned(in: p) })
        let seen = Self.seen
        let fresh = earned.filter { !seen.contains($0.id) }
        let sel = selected ?? all.first(where: { fresh.contains($0) }) ?? all.first(where: { !earned.contains($0) }) ?? all[0]

        // Grid: 3 rows of 11.
        let cols = 11, rows = (all.count + 10) / 11
        let pitch = min(area.width / CGFloat(cols), 66 * u)
        let side = pitch * 0.92
        let gridTop = area.maxY - 46 * u
        let x0 = area.midX - pitch * CGFloat(cols) / 2 + pitch / 2
        for (i, a) in all.enumerated() {
            let got = earned.contains(a)
            let b = medal(a, earned: got, side: side)
            b.position = CGPoint(x: x0 + CGFloat(i % cols) * pitch, y: gridTop - pitch / 2 - CGFloat(i / cols) * pitch)
            b.zPosition = a == sel ? 8 : 6
            if a == sel {
                b.setScale(1.12)
                // The chosen medal stands in a golden glow, so it reads at a glance which one the panel describes.
                if Art.has("vfx_rays") {
                    // Round rays (the tile highlight is square and stuck out past the round frame).
                    let ring = Art.sprite("vfx_rays", side: side * 1.9)
                    ring.alpha = 0.8
                    ring.blendMode = .add; ring.position = b.position; ring.zPosition = 5.5
                    if !Director.shared.calm { ring.run(.repeatForever(.sequence([.fadeAlpha(to: 0.45, duration: 0.7), .fadeAlpha(to: 0.8, duration: 0.7)]))) }
                    stage.addChild(ring)
                }
                if !Director.shared.calm { b.run(.repeatForever(.sequence([.scale(to: 1.16, duration: 0.7), .scale(to: 1.10, duration: 0.7)]))) }
            }
            b.action = { [weak self] in self?.selected = a; self?.layout() }
            stage.addChild(b); buttons.append(b)
            if animateIn, fresh.contains(a), Art.has("vfx_medal_shine") {
                // Newly earned: the star opens behind the medal once.
                let s = Art.sprite("vfx_medal_shine", side: side * 1.7)
                s.blendMode = .add; s.position = b.position; s.zPosition = 5; s.alpha = 0; s.setScale(0.5)
                let peak: CGFloat = Prefs.flash ? 0.95 : 0.35
                s.run(.sequence([.wait(forDuration: 0.25 + 0.08 * Double(i % cols)),
                                 .group([.fadeAlpha(to: peak, duration: 0.3), .scale(to: 1, duration: 0.45)]),
                                 .wait(forDuration: 0.5), .fadeOut(withDuration: 0.9), .removeFromParent()]))
                stage.addChild(s)
            }
        }
        if animateIn, !fresh.isEmpty, Director.shared.shot == nil {
            Self.seen = seen.union(fresh.map(\.id))
            Sound.shared.play(.sparkle)
        }

        // Detail panel under the grid: the chosen medal, its name, how to earn it, progress in the groove.
        let gridBottom = gridTop - pitch * CGFloat(rows)
        let free = gridBottom - area.minY
        let ph = min(free - 10 * u, 150 * u)
        let pw = ph * 863 / 352
        let c = CGPoint(x: area.midX, y: area.minY + 4 * u + ph / 2 + max(0, (free - 10 * u - ph) / 2))
        if Art.has("ui_hall_detail") {
            let panel = Art.sprite("ui_hall_detail", width: pw)
            panel.position = c; panel.zPosition = 4
            stage.addChild(panel)
        }
        let got = earned.contains(sel)
        let big = medal(sel, earned: got, side: ph * 0.66)
        big.position = CGPoint(x: c.x - pw / 2 + pw * 0.197, y: c.y + ph * 0.015); big.zPosition = 6
        stage.addChild(big)
        let tx0 = c.x - pw / 2 + pw * 0.36, tx1 = c.x - pw / 2 + pw * 0.93
        let tw = tx1 - tx0, tx = (tx0 + tx1) / 2
        let name = Theme.label(Self.name(sel), size: 17 * u, font: Theme.title, color: got ? Theme.gold : Theme.cream)
        name.position = CGPoint(x: tx, y: c.y + ph * 0.27); name.zPosition = 6
        Theme.fit(name, width: tw)
        stage.addChild(name)
        let how = Theme.paragraph(Self.how(sel), size: 13 * u, color: got ? Theme.cream : Theme.dim, width: tw, maxLines: 3)
        how.position = CGPoint(x: tx, y: c.y + ph * 0.10); how.zPosition = 6
        stage.addChild(how)
        // Progress: the groove fills with gold; a counted medal also shows its numbers above it.
        let g = sel.progress(in: p)
        let gx0 = c.x - pw / 2 + pw * 0.366, gw = pw * 0.545, gy = c.y - ph * 0.317, gh = ph * 0.032
        let frac = CGFloat(g.have) / CGFloat(max(1, g.need))
        if frac > 0, let ft = Art.first(["hpbar_fill_shield", "hpbar_fill"]) {
            let fill = SKSpriteNode(texture: ft, size: CGSize(width: max(gh, gw * frac), height: gh))
            fill.anchorPoint = CGPoint(x: 0, y: 0.5)
            fill.position = CGPoint(x: gx0, y: gy); fill.zPosition = 5
            stage.addChild(fill)
        }
        if g.need > 1 {
            let n = Theme.label("\(g.have) / \(g.need)", size: max(Theme.minText, 12.5 * u), color: Theme.gold)
            n.position = CGPoint(x: tx, y: gy + ph * 0.064); n.zPosition = 6
            stage.addChild(n)
        }

        let count = Theme.label("\(earned.count) / \(all.count)", size: 16 * u, color: Theme.gold)
        count.horizontalAlignmentMode = .right
        count.position = CGPoint(x: area.maxX - 8 * u, y: area.minY + 20 * u); count.zPosition = 6
        stage.addChild(count)
        if Art.has("icon_rank_laurel") {
            let l = Art.sprite("icon_rank_laurel", side: 30 * u)
            l.position = CGPoint(x: area.maxX - 8 * u - count.frame.width - 22 * u, y: count.position.y); l.zPosition = 6
            stage.addChild(l)
        }
        addBack()
    }
}

/// «Medal earned» plate (1.0.2): shown on the run-end screen for medals the screen does not already celebrate.
enum MedalToast {
    /// Shows the medals one after another in the top left corner of `area`; each stays about two seconds.
    static func show(_ medals: [Achievement], in stage: SKNode, area: CGRect, u: CGFloat, after delay: TimeInterval) {
        guard Art.has("toast_achievement") else { return }
        let w = min(area.width * 0.29 - 8 * u, 240 * u)
        var t = delay
        for a in medals.prefix(3) {
            let plate = Art.sprite("toast_achievement", width: w)
            let h = plate.size.height
            plate.position = CGPoint(x: area.minX + w / 2 + 2 * u, y: area.maxY - h / 2 - 4 * u)
            plate.zPosition = 40; plate.alpha = 0
            let pic = SKSpriteNode(texture: Art.first(HallScene.art(a)))
            if let ts = pic.texture?.size(), ts.width > 0, ts.height > 0 {
                let k = h * 0.56 / hypot(ts.width, ts.height) * 1.3
                pic.size = CGSize(width: ts.width * k, height: ts.height * k)
            }
            pic.position = CGPoint(x: -w / 2 + w * 0.1226, y: 0); pic.zPosition = 1
            plate.addChild(pic)
            let name = Theme.paragraph(HallScene.name(a), size: max(Theme.minText, 12.5 * u), font: Theme.title, color: Theme.gold,
                                       width: w * 0.6, maxLines: 2)
            // Lines run down from the first one: lift the block so it is centred on the plate's dark band.
            let ts = max(Theme.minText, 12.5 * u)
            name.position = CGPoint(x: -w / 2 + w * 0.57, y: h * 0.03 - ts * 0.35 + CGFloat(name.children.count - 1) * ts * 0.61)
            name.zPosition = 1
            plate.addChild(name)
            stage.addChild(plate)
            plate.run(.sequence([.wait(forDuration: t), .run { Sound.shared.play(.fateFull); Haptics.hit(0.4) },
                                 .fadeIn(withDuration: 0.25), .wait(forDuration: 2.1), .fadeOut(withDuration: 0.35), .removeFromParent()]))
            t += 2.8
        }
    }
}
