import SpriteKit
import ReelbornCore

/// After the act 1 boss (the free trial): unlock acts 2–3 with one purchase, restore, or come back later.
/// The run stays saved, so buying later continues exactly here.
final class UnlockScene: MenuScene {
    override var showsRunBar: Bool { false }
    override var backgroundArt: [String] { ["bg_act2_battle", "bg_menu"] }
    override var titleKey: String { "unlock.title" }
    private let done: () -> Void
    private var status: OutlinedLabel?
    private var busy = false
    /// Opened from Settings: «Later» goes back there instead of Home.
    var laterReturns = false

    init(done: @escaping () -> Void) { self.done = done; super.init(size: .zero) }
    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        // A purchase approved later (Ask to Buy, a slow network) unlocks this screen too.
        NotificationCenter.default.addObserver(self, selector: #selector(unlockedElsewhere), name: Purchase.unlockedNote, object: nil)
    }
    override func willMove(from view: SKView) {
        NotificationCenter.default.removeObserver(self)
        super.willMove(from: view)
    }
    @objc private func unlockedElsewhere() {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.locked else { return }
            self.busy = false
            self.celebrate()
        }
    }

    override func build() {
        let ts = max(Theme.minText, 15 * u)
        // The act 2 boss waits in the dark behind the offer: what the trial ends on, and what the purchase opens.
        if Art.has("enemy_boss_tide_bishop") {
            let boss = Art.sprite("enemy_boss_tide_bishop", height: area.height * 0.72)
            boss.position = CGPoint(x: area.maxX - boss.size.width * 0.32, y: area.midY - 6 * u)
            boss.color = UIColor(red: 0.05, green: 0.08, blue: 0.16, alpha: 1); boss.colorBlendFactor = 0.93
            boss.alpha = 0; boss.zPosition = 1
            boss.run(.sequence([.wait(forDuration: 0.3), .fadeAlpha(to: 0.85, duration: 1.2),
                                .repeatForever(.sequence([.scaleY(to: 1.02, duration: 1.6), .scaleY(to: 1, duration: 1.6)]))]))
            stage.addChild(boss)
        }
        // Three promises on a dark plate, each with a gold star.
        let plateW = min(area.width * 0.62, 520 * u), plateH = 150 * u
        let plate = Art.has("panel_large") ? Art.sprite("panel_large", width: plateW) : SKSpriteNode(color: UIColor(white: 0, alpha: 0.6), size: .zero)
        plate.size = CGSize(width: plateW, height: plateH)
        plate.position = CGPoint(x: area.midX, y: area.midY + 46 * u)
        stage.addChild(plate)
        for (i, k) in ["unlock.b1", "unlock.b2", "unlock.b3"].enumerated() {
            let y = plate.position.y + plateH / 2 - 34 * u - CGFloat(i) * 40 * u
            let star = Art.sprite("map_star", side: 22 * u)
            star.position = CGPoint(x: plate.position.x - plateW / 2 + 34 * u, y: y)
            star.run(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.7 + Double(i) * 0.1), .scale(to: 1, duration: 0.7)])))
            stage.addChild(star)
            let l = Theme.label(Loc.t(k), size: ts, font: Theme.number, color: Theme.cream, stroke: 3)
            l.horizontalAlignmentMode = .left; l.verticalAlignmentMode = .center
            l.position = CGPoint(x: star.position.x + 22 * u, y: y)
            Theme.fit(l, width: plateW - 76 * u)
            stage.addChild(l)
        }

        let buy = ButtonNode(art: "btn_primary", size: CGSize(width: 260 * u, height: 54 * u))
        buy.setCaption(Purchase.shared.price.map { Loc.t("unlock.buy", $0) } ?? Loc.t("unlock.buy0"), size: 18 * u)
        buy.position = CGPoint(x: area.midX, y: plate.position.y - plateH / 2 - 44 * u)
        buy.zPosition = 5
        buy.run(.repeatForever(.sequence([.scale(to: 1.05, duration: 0.6), .scale(to: 1, duration: 0.6)])))
        buy.action = { [weak self] in self?.purchase() }
        stage.addChild(buy); buttons.append(buy)
        // Launch discount: one straight row under the button, centred as a group:
        // the full price struck through by a level bar, then "-40% launch price until Jan 8" in gold.
        var below: CGFloat = 40 * u
        if Purchase.launchUntil > Date(), Purchase.shared.product != nil {
            let df = DateFormatter(); df.locale = Locale(identifier: Loc.lang); df.setLocalizedDateFormatFromTemplate("d MMMM")
            let row = SKNode(); row.zPosition = 6
            let rs = max(Theme.minText, 14 * u)
            let deal = Theme.label(Loc.t("unlock.launch", df.string(from: Purchase.launchUntil)), size: rs,
                                   font: Theme.number, color: Theme.gold, stroke: 3)
            deal.horizontalAlignmentMode = .left; deal.verticalAlignmentMode = .center
            var x: CGFloat = 0
            if let full = Purchase.shared.fullPrice {
                let was = Theme.label(full, size: rs, font: Theme.number, color: Theme.cream, stroke: 3)
                was.horizontalAlignmentMode = .left; was.verticalAlignmentMode = .center
                was.alpha = 0.7
                row.addChild(was)
                let w = was.frame.width
                let bar = SKSpriteNode(color: Theme.damage, size: CGSize(width: w + 4 * u, height: max(2, 2 * u)))
                bar.position = CGPoint(x: w / 2, y: 0); bar.zPosition = 1
                row.addChild(bar)
                x = w + 10 * u
            }
            deal.position = CGPoint(x: x, y: 0)
            row.addChild(deal)
            let total = x + deal.frame.width
            let maxW = min(area.width * 0.7, 560 * u)
            let k = total > maxW ? maxW / total : 1
            row.setScale(k)
            row.position = CGPoint(x: area.midX - total * k / 2, y: buy.position.y - 38 * u)
            stage.addChild(row)
            below = 62 * u
        }

        let keep = Theme.label(Loc.t("unlock.keep"), size: max(Theme.minText, 13 * u), font: Theme.number, color: Theme.cream, stroke: 3)
        keep.position = CGPoint(x: area.midX, y: buy.position.y - below)
        Theme.fit(keep, width: min(area.width * 0.6, 520 * u))
        stage.addChild(keep)

        let st = Theme.label("", size: max(Theme.minText, 13 * u), font: Theme.number, color: Theme.gold, stroke: 3)
        st.position = CGPoint(x: area.midX, y: buy.position.y - below - 22 * u)
        stage.addChild(st); status = st

        let restore = ButtonNode(art: "btn_secondary", size: CGSize(width: 190 * u, height: 40 * u))
        restore.setCaption(Loc.t("unlock.restore"), size: 14 * u)
        restore.position = CGPoint(x: area.minX + 110 * u, y: area.minY + 22 * u)
        restore.zPosition = 5
        restore.action = { [weak self] in self?.restorePurchases() }
        stage.addChild(restore); buttons.append(restore)

        let later = ButtonNode(art: "btn_secondary", size: CGSize(width: 190 * u, height: 40 * u))
        later.setCaption(Loc.t("unlock.later"), size: 14 * u)
        later.position = CGPoint(x: area.maxX - 110 * u, y: area.minY + 22 * u)
        later.zPosition = 5
        later.action = { [weak self] in guard let self, !self.busy else { return }; if self.laterReturns { self.done() } else { Director.shared.present(HomeScene()) } }
        stage.addChild(later); buttons.append(later)

        if Purchase.shared.price == nil {
            Task { @MainActor [weak self] in
                await Purchase.shared.refresh()
                if let self, Purchase.shared.price != nil, !self.busy { self.layout() }
            }
        }
    }

    private func say(_ key: String) {
        guard let s = status else { return }
        Theme.set(s, key.isEmpty ? "" : Loc.t(key), size: max(Theme.minText, 13 * u), font: Theme.number, color: Theme.gold, stroke: 3)
    }

    private func purchase() {
        guard !busy else { return }
        busy = true; say("unlock.wait")
        Task { @MainActor [weak self] in
            let r = await Purchase.shared.buy()
            guard let self else { return }
            self.busy = false
            switch r {
            case .bought: self.celebrate()
            case .cancelled: self.say("")
            case .pending: self.say("unlock.pending")
            case .failed: self.say("unlock.fail")
            }
        }
    }

    private func restorePurchases() {
        guard !busy else { return }
        busy = true; say("unlock.wait")
        Task { @MainActor [weak self] in
            let ok = await Purchase.shared.restore()
            guard let self else { return }
            self.busy = false
            if ok { self.celebrate() } else { self.say("unlock.none") }
        }
    }

    private func celebrate() {
        guard !locked else { return }
        locked = true
        say("unlock.thanks")
        Haptics.hit(1); Sound.shared.play(.fanfare)
        let c = CGPoint(x: area.midX, y: area.midY)
        FX.bloom("vfx_rays", in: stage, at: c, side: area.width * 0.9, z: 50, duration: 1.6, spin: 1, peak: 0.8)
        FX.burst(in: stage, at: c, count: 40, radius: area.width * 0.4, size: 30 * u, z: 51, color: Theme.gold)
        run(.wait(forDuration: 1.6)) { [done] in done() }
    }
}
