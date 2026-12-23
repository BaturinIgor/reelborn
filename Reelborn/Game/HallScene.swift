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
        if !earned { pic.color = UIColor(red: 0.10, green: 0.12, blue: 0.20, alpha: 1); pic.colorBlendFactor = 0.72 }
        b.addChild(pic)
        return b
    }

    override func build() {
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
        let gx0 = c.x - pw / 2 + pw * 0.366, gw = pw * 0.545, gy = c.y - ph * 0.338, gh = ph * 0.032
        let frac = CGFloat(g.have) / CGFloat(max(1, g.need))
        if frac > 0, let ft = Art.first(["hpbar_fill_shield", "hpbar_fill"]) {
            let fill = SKSpriteNode(texture: ft, size: CGSize(width: max(gh, gw * frac), height: gh))
            fill.anchorPoint = CGPoint(x: 0, y: 0.5)
            fill.position = CGPoint(x: gx0, y: gy); fill.zPosition = 5
            stage.addChild(fill)
        }
        if g.need > 1 {
            let n = Theme.label("\(g.have) / \(g.need)", size: max(Theme.minText, 12.5 * u), color: Theme.gold)
            n.position = CGPoint(x: tx, y: gy + ph * 0.085); n.zPosition = 6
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
        let back = ButtonNode(art: "btn_secondary", size: CGSize(width: 110 * u, height: 36 * u))
        Theme.set(back.caption, Loc.t("btn.back"), size: 14 * u, font: Theme.title)
        Theme.fit(back.caption, width: back.size.width * 0.8)
        back.caption.verticalAlignmentMode = .center
        back.position = CGPoint(x: area.minX + 58 * u, y: area.minY + 20 * u)
        back.zPosition = 6
        back.action = { Director.shared.present(HomeScene()) }
        stage.addChild(back); buttons.append(back)
    }
}
