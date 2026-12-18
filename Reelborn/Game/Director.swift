import SpriteKit
import StoreKit
import ReelbornCore

/// Owns the run and decides which scene is on screen.
/// Until the map / reward / shop screens exist, non-battle nodes are resolved automatically
/// (first fight node, reward gold taken) so the battle can be played end to end.
final class Director {
    static let shared = Director()
    private(set) weak var view: SKView?
    var run: RunState!

    /// Launch arguments used by CI screenshots: -seed N, -hero knight, -shot NAME.
    let args = ProcessInfo.processInfo.arguments
    func arg(_ key: String) -> String? {
        guard let i = args.firstIndex(of: "-" + key), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
    var shot: String? { arg("shot") }

    func attach(_ v: SKView) { view = v }

    func start() {
        if shot != nil { startCapture() }
        newRun()
        // CI: -shot shop|rest|forge|event|treasure|elite|boss|reward|reward_elite jumps straight there.
        switch shot ?? "" {
        case "shop": run.debugEnter(.shop)
        case "rest": run.debugEnter(.rest)
        case "forge": run.debugEnter(.forge)
        case "event": run.debugEnter(.event)
        case "treasure": run.debugEnter(.treasure)
        case "elite": run.debugEnter(.elite)
        case "boss": run.debugEnter(.boss)
        case "reward": run.debugReward(.fight)
        case "reward_elite": run.debugReward(.elite)
        case "home": present(HomeScene()); return
        case "select": present(HeroSelectScene()); return
        case "stars": Store.profile.stardust = 120; present(ConstellationScene(hero: .knight)); return
        case "codex": present(CodexScene()); return
        case "story": present(StoryScene(pages: StoryScene.intro + StoryScene.ending) { [weak self] in self?.present(HomeScene()) }); return
        case "settings": present(SettingsScene()); return
        case "end": run.debugReward(.fight); finishRun(won: true); return
        case "strike": break
        default:
            if shot == nil { present(HomeScene()); return }
        }
        route()
    }

    func startRun(hero: HeroID, omen: Int) {
        let seed = UInt64.random(in: 1...UInt64.max / 2)
        run = RunState(hero: hero, seed: seed, omen: omen, bonus: Store.profile.runBonus(for: hero))
        actShown = 0
        // The first time a hero is chosen, their origin page plays before the descent.
        let key = "origin.seen.\(hero.rawValue)"
        if shot == nil && !UserDefaults.standard.bool(forKey: key) {
            present(StoryScene.heroOrigin(hero: hero) { [weak self] in
                UserDefaults.standard.set(true, forKey: key)
                self?.route()
            })
            return
        }
        route()
    }

    /// Daily run: the same seed, hero and omen for every player today. The run remembers it is a daily
    /// by its seed, so a resumed daily still records its score for the day.
    func startDaily() {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
        let d = DailyRun(year: c.year ?? 2026, month: c.month ?? 1, day: c.day ?? 1)
        UserDefaults.standard.set(String(d.seed), forKey: "daily.seed")
        UserDefaults.standard.set(d.key, forKey: "daily.key")
        run = RunState(hero: d.hero, seed: d.seed, omen: d.omen, bonus: Store.profile.runBonus(for: d.hero))
        actShown = 0
        route()
    }

    private var dailyKey: String? {
        let ud = UserDefaults.standard
        guard let r = run, ud.string(forKey: "daily.seed") == String(r.seed) else { return nil }
        return ud.string(forKey: "daily.key")
    }

    func resume(_ r: RunState) {
        run = r
        route()
    }

    /// Records the run in the profile and shows the summary.
    func finishRun(won: Bool) {
        if won { run.screen = .victory } else { run.screen = .defeat }
        let summary = RunSummary(run: run, daily: dailyKey)
        let earned = Store.profile.record(summary, arcanaSeen: run.arcana)
        Store.saveProfile()
        Store.saveRun(nil)
        let end = RunEndScene(summary: summary, earned: earned)
        // Beating the Weaver (act 3 boss) earns the ending pages first.
        if won && run.act >= 3 { present(StoryScene(pages: StoryScene.ending) { [weak self] in self?.present(end) }) }
        else if !won && shot == nil { present(StoryScene.defeat { [weak self] in self?.present(end) }) }
        else { present(end) }
    }

    /// Asks for an App Store rating at a high point: right after the player beats a boss.
    /// At most once per app version, never on the first boss of the first run, never in CI shots.
    func askForRatingAfterBossWin() {
        guard shot == nil else { return }
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1"
        let d = UserDefaults.standard
        d.set(d.integer(forKey: "bossWins") + 1, forKey: "bossWins")
        guard d.integer(forKey: "bossWins") >= 2, d.string(forKey: "ratedVersion") != ver,
              let scene = view?.window?.windowScene else { return }
        d.set(ver, forKey: "ratedVersion")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { SKStoreReviewController.requestReview(in: scene) }
    }

    /// Pause menu > Abandon run: counts as a defeat (stardust for what was reached), save cleared.
    func abandonRun() {
        guard run != nil else { return }
        finishRun(won: false)
    }

    /// Act whose title card was last shown this session (a card plays once when an act's map first opens).
    private var actShown = 0

    func newRun() {
        let hero = arg("hero").flatMap(HeroID.init(rawValue:)) ?? .knight
        let seed = arg("seed").flatMap(UInt64.init) ?? UInt64.random(in: 1...UInt64.max / 2)
        run = RunState(hero: hero, seed: seed)
    }

    func relayout() {
        guard let v = view, let s = v.scene as? SafeScene else { return }
        s.safe = v.safeAreaInsets
        v.scene?.size = v.bounds.size
        s.layout()
    }


    /// Shows the scene for the run's current screen. Screens that have no scene yet
    /// (reward, shop, rest, forge, event, treasure) are resolved automatically for now.
    func route() {
        Store.saveRun(run)
        var guardSteps = 0
        while guardSteps < 40 {
            guardSteps += 1
            switch run.screen {
            case .map:
                if shot == nil && run.act != actShown {
                    actShown = run.act
                    present(StoryScene.actCard(act: run.act) { [weak self] in self?.route() })
                    return
                }
                let m = MapScene()
                present(m)
                if shot != nil { m.autoPick() }
                return
            case .battle:
                present(BattleScene()); return
            case .reward:
                present(RewardScene()); return
            case .rest: present(RestScene()); return
            case .forge: present(ForgeScene()); return
            case .shop: present(ShopScene()); return
            case .treasure(let a, let g): present(TreasureScene(arcana: a, gold: g)); return
            case .event(let id):
                present(EventScene(event: id)); return
            case .victory: finishRun(won: true); return
            case .defeat: finishRun(won: false); return
            default: run.leaveNode()
            }
        }
        // Should never happen; keep the player on a valid screen rather than starting a random run.
        run.screen = .map; present(MapScene())
    }

    /// CI screenshot mode: the headless simulator stops presenting frames, so the app renders
    /// its own scene offscreen every 1.5 s into Documents/shots/NN.png (CI copies the folder).
    private func startCapture() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("shots")
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var n = 0
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] t in
            guard let self, let v = self.view, let scene = v.scene else { return }
            n += 1
            if n > 16 { t.invalidate(); return }
            guard let tex = v.texture(from: scene) else { return }
            let img = UIImage(cgImage: tex.cgImage())
            try? img.pngData()?.write(to: dir.appendingPathComponent(String(format: "%02d.png", n)))
        }
    }

    func enter(_ nodeID: Int) {
        run.enter(nodeID)
        route()
    }

    func battleEnded() {
        run.finishBattle()
        route()
    }

    func present(_ scene: SKScene) {
        guard let v = view else { return }
        scene.size = v.bounds.size
        scene.scaleMode = .resizeFill
        let menu = scene is HomeScene || scene is HeroSelectScene || scene is SettingsScene
            || scene is CodexScene || scene is ConstellationScene || scene is RunEndScene || scene is StoryScene
        Sound.shared.music(scene is BattleScene ? "battle" : menu ? "menu" : "map")
        (scene as? SafeScene)?.safe = v.safeAreaInsets
        if v.scene == nil { v.presentScene(scene) }
        else { v.presentScene(scene, transition: .crossFade(withDuration: 0.45)) }
    }
}

/// Scenes that lay themselves out inside the safe area.
protocol SafeScene: AnyObject {
    var safe: UIEdgeInsets { get set }
    func layout()
}
extension BattleScene: SafeScene {}
extension MapScene: SafeScene {}
extension RewardScene: SafeScene {}
extension EventScene: SafeScene {}
