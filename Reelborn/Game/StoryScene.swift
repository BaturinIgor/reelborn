import SpriteKit

/// Illustrated story pages (Igor's 16:9 paintings): slow Ken Burns drift, the line on a scroll,
/// tap for the next page, Skip in the corner. Used for the intro before the first run and the
/// ending after the Weaver falls.
final class StoryScene: SKScene, SafeScene {
    var safe = UIEdgeInsets.zero
    private let pages: [(art: String, key: String)]
    private let done: () -> Void
    private var index = -1
    private var u: CGFloat = 1
    private var area = CGRect.zero
    private let pageNode = SKNode()
    private let hud = SKNode()
    private var busy = false
    private var finished = false

    static let intro: [(art: String, key: String)] = [
        ("story_01_loom", "story.1"), ("story_02_cut", "story.2"), ("story_03_machine", "story.3"),
        ("story_04_oath", "story.4"), ("story_05_descent", "story.5")]
    static let ending: [(art: String, key: String)] = [
        ("story_07_victory", "story.end1"), ("story_08_dawn", "story.end2")]
    static let introSeenKey = "story.introSeen"

    init(pages: [(art: String, key: String)], done: @escaping () -> Void) {
        self.pages = pages.filter { Art.has($0.art) || ($0.art == "story_07_victory" && Art.has("story_06_weaver_rise")) }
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
        let skip = ButtonNode(art: "btn_secondary", size: CGSize(width: 110 * u, height: 34 * u))
        skip.setCaption(Loc.t("story.skip"), size: 14 * u)
        skip.position = CGPoint(x: area.maxX - 60 * u, y: area.maxY - 22 * u)
        skip.zPosition = 50
        skip.action = { [weak self] in self?.finish() }
        hud.addChild(skip)
    }

    private func next() {
        guard !finished else { return }
        index += 1
        guard index < pages.count else { finish(); return }
        busy = true
        let page = pages[index]
        let art = Art.has(page.art) ? page.art : "story_06_weaver_rise"
        let old = pageNode.children
        let p = SKNode()
        p.alpha = 0
        pageNode.addChild(p)

        // Painting fills the screen, drifting slowly in (alternate directions page to page).
        let pic = SKSpriteNode(texture: Art.tex(art))
        if let t = pic.texture {
            let k = max(size.width / t.size().width, size.height / t.size().height) * 1.08
            pic.size = CGSize(width: t.size().width * k, height: t.size().height * k)
        }
        let dir: CGFloat = index % 2 == 0 ? 1 : -1
        pic.position = CGPoint(x: size.width / 2 - dir * size.width * 0.02, y: size.height / 2)
        p.addChild(pic)
        pic.run(.group([.scale(to: 1.06, duration: 9), .moveBy(x: dir * size.width * 0.04, y: size.height * 0.01, duration: 9)]))

        // Line of text on Igor's scroll at the bottom.
        let text = Loc.t(page.key)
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
        // Words appear line by line.
        for (i, line) in para.children.enumerated() {
            line.alpha = 0
            line.run(.sequence([.wait(forDuration: 0.5 + Double(i) * 0.45), .fadeIn(withDuration: 0.4)]))
        }
        // Page dots.
        for i in 0..<pages.count {
            let d = SKShapeNode(circleOfRadius: 3.5 * u)
            d.fillColor = i == index ? Theme.gold : UIColor(white: 1, alpha: 0.3)
            d.strokeColor = .clear
            d.position = CGPoint(x: area.midX + (CGFloat(i) - CGFloat(pages.count - 1) / 2) * 14 * u, y: area.minY + scrollH + 14 * u)
            d.zPosition = 12
            p.addChild(d)
        }

        p.run(.fadeIn(withDuration: 0.6))
        for o in old { o.run(.sequence([.fadeOut(withDuration: 0.6), .removeFromParent()])) }
        Sound.shared.play(.card, volume: 0.6)
        run(.sequence([.wait(forDuration: 0.8), .run { [weak self] in self?.busy = false }]))
        // Screenshots / idle: turn the page by itself after a while.
        removeAction(forKey: "auto")
        run(.sequence([.wait(forDuration: Director.shared.shot != nil ? 2.4 : 9)
                       , .run { [weak self] in self?.next() }]), withKey: "auto")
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
        if !busy { next() }
    }
}

extension StoryScene {
    /// The intro plays once, before the first run.
    static func introThen(_ next: @escaping () -> Void) -> SKScene? {
        guard !UserDefaults.standard.bool(forKey: introSeenKey) else { return nil }
        UserDefaults.standard.set(true, forKey: introSeenKey)
        return StoryScene(pages: intro, done: next)
    }
}
