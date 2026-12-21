import SpriteKit
import ReelbornCore

/// Illustrated story pages (Igor's 16:9 paintings): slow Ken Burns drift, the line on a scroll,
/// tap for the next page, Skip in the corner. Used for the intro before the first run and the
/// ending after the Weaver falls, plus single-page cards: act titles, defeat, hero origins.
/// A line whose text has a "\n" shows its first line as a gold title above the scroll.
final class StoryScene: SKScene, SafeScene {
    var safe = UIEdgeInsets.zero
    private let pages: [(art: String, key: String)]
    private let done: () -> Void
    /// Optional sub-rect (unit coordinates, origin bottom-left) of every page's painting.
    private let crop: CGRect?
    private var index = -1
    private var u: CGFloat = 1
    private var area = CGRect.zero
    private let pageNode = SKNode()
    private let hud = SKNode()
    private var busy = false
    private var finished = false
    /// First tap shows the whole page at once, the next one turns it.
    private var revealed = true
    private weak var current: SKNode?
    private weak var tapHint: SKNode?

    static let intro: [(art: String, key: String)] = [
        ("story_01_loom", "story.1"), ("story_02_cut", "story.2"), ("story_03_machine", "story.3"),
        ("story_04_oath", "story.4"), ("story_05_descent", "story.5")]
    static let ending: [(art: String, key: String)] = [
        ("story_07_victory", "story.end1"), ("story_08_dawn", "story.end2")]
    static let introSeenKey = "story.introSeen"

    init(pages: [(art: String, key: String)], crop: CGRect? = nil, done: @escaping () -> Void) {
        self.pages = pages.filter { Art.has($0.art) || ($0.art == "story_07_victory" && Art.has("story_06_weaver_rise")) }
        self.crop = crop
        self.done = done
        super.init(size: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        backgroundColor = .black
        if pageNode.parent == nil { addChild(pageNode); addChild(hud) }
        layout()
        if pages.isEmpty { finish() } else { next() }
    }

    func layout() {
        guard size.width > 10 else { return }
        let l = max(safe.left, 12), r = max(safe.right, 12)
        area = CGRect(x: l, y: max(safe.bottom, 8), width: size.width - l - r,
                      height: size.height - max(safe.bottom, 8) - max(safe.top, 8))
        u = min(area.height / 390, area.width / 760)
        hud.removeAllChildren()
        let skip = ButtonNode(art: "btn_secondary", size: CGSize(width: 150 * u, height: 40 * u))
        skip.setCaption(Loc.t(pages.count > 1 ? "story.skipall" : "story.skip"), size: 14 * u)
        skip.position = CGPoint(x: area.maxX - 78 * u, y: area.maxY - 24 * u)
        skip.zPosition = 50
        skip.action = { [weak self] in self?.finish() }
        hud.addChild(skip)
    }

    private func next() {
        guard !finished else { return }
        index += 1
        guard index < pages.count else { finish(); return }
        busy = true
        revealed = false
        let page = pages[index]
        let art = Art.has(page.art) ? page.art : "story_06_weaver_rise"
        let old = pageNode.children
        let p = SKNode()
        p.alpha = 0
        pageNode.addChild(p)
        current = p

        // Painting fills the screen, drifting slowly in (alternate directions page to page).
        var tex = Art.tex(art)
        if let c = crop, let t = tex { tex = SKTexture(rect: c, in: t) }
        let pic = SKSpriteNode(texture: tex)
        if let t = pic.texture {
            let k = max(size.width / t.size().width, size.height / t.size().height) * 1.08
            pic.size = CGSize(width: t.size().width * k, height: t.size().height * k)
        }
        let dir: CGFloat = index % 2 == 0 ? 1 : -1
        pic.position = CGPoint(x: size.width / 2 - dir * size.width * 0.02, y: size.height / 2)
        p.addChild(pic)
        pic.run(.group([.scale(to: 1.06, duration: 9), .moveBy(x: dir * size.width * 0.04, y: size.height * 0.01, duration: 9)]))

        // Line of text on Igor's scroll at the bottom.
        var text = Loc.t(page.key)
        var title: String?
        if let nl = text.firstIndex(of: "\n") {
            title = String(text[..<nl])
            text = String(text[text.index(after: nl)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let w = min(area.width * 0.8, 620 * u)
        let para = Theme.paragraph(text, size: 17 * u, font: Theme.title, color: Theme.cream, stroke: 3, width: w * 0.8, maxLines: 3)
        let lines = CGFloat(max(1, para.children.count))
        let scrollH = max(70 * u, lines * 22 * u + 40 * u)
        if Art.has("tooltip_scroll") {
            let scroll = SKSpriteNode(texture: Art.tex("tooltip_scroll"), size: CGSize(width: w, height: scrollH))
            scroll.position = CGPoint(x: area.midX, y: area.minY + scrollH / 2 + 6 * u)
            scroll.zPosition = 10
            p.addChild(scroll)
        } else {
            let shade = SKSpriteNode(color: UIColor(white: 0, alpha: 0.6), size: CGSize(width: size.width, height: scrollH))
            shade.position = CGPoint(x: size.width / 2, y: area.minY + scrollH / 2)
            shade.zPosition = 10
            p.addChild(shade)
        }
        para.position = CGPoint(x: area.midX, y: area.minY + scrollH / 2 + 6 * u + (lines - 1) * 11 * u)
        para.zPosition = 11
        p.addChild(para)
        if let title {
            let t = Theme.label(title, size: 30 * u, font: Theme.title, color: Theme.gold, stroke: 4)
            t.position = CGPoint(x: area.midX, y: area.minY + scrollH + (pages.count > 1 ? 68 : 52) * u)
            t.zPosition = 12
            Theme.fit(t, width: area.width * 0.9)
            t.alpha = 0
            t.name = "reveal"
            t.run(.sequence([.wait(forDuration: 0.3), .fadeIn(withDuration: 0.5)]))
            p.addChild(t)
        }
        // Words appear line by line.
        for (i, line) in para.children.enumerated() {
            line.alpha = 0
            line.name = "reveal"
            line.run(.sequence([.wait(forDuration: 0.5 + Double(i) * 0.45), .fadeIn(withDuration: 0.4)]))
        }
        let revealTime = 0.9 + Double(para.children.count) * 0.45
        // «Tap to continue ▸» once the words are in, with the page number.
        // R11: it sat on the scroll's right roller. Now centred above the scroll, over the page dots
        // (the dots already say which page this is, so the "3/7" is gone).
        let hint = Theme.label(Loc.t("story.tap"), size: max(Theme.minText, 13 * u), font: Theme.title, color: Theme.gold, stroke: 3)
        hint.verticalAlignmentMode = .center
        hint.position = CGPoint(x: area.midX, y: area.minY + scrollH + 32 * u)
        Theme.fit(hint, width: area.width * 0.6)
        hint.zPosition = 13
        hint.alpha = 0
        p.addChild(hint)
        tapHint = hint
        run(.sequence([.wait(forDuration: revealTime), .run { [weak self] in self?.reveal() }]), withKey: "reveal")
        // Page dots.
        for i in 0..<pages.count where pages.count > 1 {
            let d = SKShapeNode(circleOfRadius: 3.5 * u)
            d.fillColor = i == index ? Theme.gold : UIColor(white: 1, alpha: 0.3)
            d.strokeColor = .clear
            d.position = CGPoint(x: area.midX + (CGFloat(i) - CGFloat(pages.count - 1) / 2) * 14 * u, y: area.minY + scrollH + 14 * u)
            d.zPosition = 12
            p.addChild(d)
        }

        p.run(.fadeIn(withDuration: 0.6), withKey: "fade")
        for o in old { o.run(.sequence([.fadeOut(withDuration: 0.6), .removeFromParent()])) }
        Sound.shared.play(.page, volume: 0.6)
        run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in self?.busy = false }]))
        // Only the screenshot run turns pages by itself; a player reads at their own pace.
        removeAction(forKey: "auto")
        if Director.shared.shot != nil {
            run(.sequence([.wait(forDuration: 2.4), .run { [weak self] in self?.next() }]), withKey: "auto")
        }
    }

    /// Shows the whole page now (title and every line) and the «tap to continue» hint.
    private func reveal() {
        guard !revealed, let p = current else { return }
        revealed = true
        removeAction(forKey: "reveal")
        p.removeAction(forKey: "fade"); p.alpha = 1
        for n in p.children where n.name == "reveal" { n.removeAllActions(); n.alpha = 1 }
        if let h = tapHint {
            h.alpha = 1
            h.run(.repeatForever(.sequence([.fadeAlpha(to: 0.45, duration: 0.7), .fadeAlpha(to: 1, duration: 0.7)])))
        }
        busy = true
        run(.sequence([.wait(forDuration: 0.35), .run { [weak self] in self?.busy = false }]))
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        removeAllActions()
        run(.sequence([.fadeOut(withDuration: 0.4), .run { [weak self] in self?.done() }]))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first else { return }
        let p = t.location(in: self)
        for case let b as ButtonNode in hud.children where b.contains(p) { b.press(); b.action?(); return }
        guard !busy else { return }
        if revealed { next() } else { reveal() }
    }
}

extension StoryScene {
    /// The intro plays once, before the first run.
    static func introThen(_ next: @escaping () -> Void) -> SKScene? {
        guard !UserDefaults.standard.bool(forKey: introSeenKey) else { return nil }
        // Marked seen only once it has been watched (or skipped), not when it starts.
        return StoryScene(pages: intro, done: { UserDefaults.standard.set(true, forKey: introSeenKey); next() })
    }

    /// The intro again, on demand (Settings > Replay story).
    static func replayIntro(then next: @escaping () -> Void) -> SKScene { StoryScene(pages: intro, done: next) }

    /// Title card shown when an act begins (act 1...3): `story.act<n>`, a title line + 1–2 sentences.
    /// Painting: act 1 story_05_descent, act 2 bg_act2_battle, act 3 story_06_weaver_rise.
    static func actCard(act: Int, then next: @escaping () -> Void) -> SKScene {
        let n = min(max(act, 1), 3)
        let art = n == 1 ? "story_05_descent"
            : n == 2 ? (Art.has("bg_act2_battle") ? "bg_act2_battle" : "story_05_descent")
            : "story_06_weaver_rise"
        return StoryScene(pages: [(art, "story.act\(n)")], done: next)
    }

    /// Shown after a lost run: the Weaver re-spins the hero's thread (`story.defeat`), so the run starts over.
    static func defeat(then next: @escaping () -> Void) -> SKScene {
        StoryScene(pages: [(Art.has("story_01_loom") ? "story_01_loom" : "story_02_cut", "story.defeat")], done: next)
    }

    /// One-page origin story of a hero (`hero.<id>.origin`). Knight: story_04_oath; the other four use
    /// their quadrant of story_09_hero_stories (witch top-left, rogue top-right, necromancer
    /// bottom-left, alchemist bottom-right).
    static func heroOrigin(hero: HeroID, then next: @escaping () -> Void) -> SKScene {
        heroPage(hero: hero, key: "hero.\(hero.rawValue).origin", then: next)
    }

    /// The winning hero's own last page after the ending (`story.epi.<id>`), on that hero's painting.
    static func heroEpilogue(hero: HeroID, then next: @escaping () -> Void) -> SKScene {
        let art = "epilogue_\(hero.rawValue)"
        if Art.has(art) { return StoryScene(pages: [(art, "story.epi.\(hero.rawValue)")], done: next) }
        return heroPage(hero: hero, key: "story.epi.\(hero.rawValue)", then: next)
    }

    private static func heroPage(hero: HeroID, key: String, then next: @escaping () -> Void) -> SKScene {
        let quad: CGRect?
        switch hero {
        case .knight: quad = nil
        case .witch: quad = CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .rogue: quad = CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .necromancer: quad = CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .alchemist: quad = CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        }
        guard let q = quad, Art.has("story_09_hero_stories") else {
            return StoryScene(pages: [("story_04_oath", key)], done: next)
        }
        return StoryScene(pages: [("story_09_hero_stories", key)], crop: q, done: next)
    }
}
