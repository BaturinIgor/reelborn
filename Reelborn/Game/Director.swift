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
    /// True only for a run the player actually started or resumed (startRun / startDaily / resume).
    /// The placeholder run made at launch (`newRun`) is never saved or offered as Continue.
    private(set) var runStarted = false

    /// Launch arguments used by CI screenshots: -seed N, -hero knight, -shot NAME.
    let args = ProcessInfo.processInfo.arguments
    func arg(_ key: String) -> String? {
        guard let i = args.firstIndex(of: "-" + key), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
    var shot: String? { arg("shot") }

    func attach(_ v: SKView) { view = v; FrameGovernor.shared.attach(v) }

    // MARK: Frame rate and heat (FrameGovernor)

    /// True while the phone is hot (thermal state serious or worse), in Low Power Mode, or with Reduce Motion on:
    /// scenes skip decorative effects (motes, twinkles, idle pulses). Always false in CI screenshots.
    var calm: Bool { FrameGovernor.shared.calm }

    /// Keeps the full frame rate for at least `seconds` from now: for a long animation that plays without touches
    /// (a quiet screen drops to 30 fps three seconds after the last touch, six after it opened).
    func keepAwake(_ seconds: TimeInterval) { FrameGovernor.shared.keepAwake(seconds) }

    /// For a scene that knows when something is playing (the battle): `true` holds 60 fps, `false` lets the screen
    /// drop to 30 fps `idleAfter` seconds later.
    func setBusy(_ on: Bool, idleAfter: TimeInterval = 1.5) { FrameGovernor.shared.setBusy(on, idleAfter: idleAfter) }

    func start() {
        if shot != nil { startCapture() }
        newRun()
        // CI: -shot shop|rest|forge|event|treasure|elite|boss|reward|reward_elite jumps straight there.
        switch shot ?? "" {
        case "shop": run.debugEnter(.shop)
        case "rest": run.debugEnter(.rest)
        case "forge": run.debugEnter(.forge)
        case "event": run.debugEnter(.event)
        case "sphinx": run.debugEnter(.event); if case .event = run.screen { run.screen = .event("sphinx") }   // the longest choice list (R15)
        case "treasure": run.debugEnter(.treasure)
        case "elite": run.debugEnter(.elite)
        case "boss": run.debugEnter(.boss)
        case "boss2": run.debugBoss("boss_grave_bellringer")
        case "reward": run.debugReward(.fight)
        case "reward_elite": run.debugReward(.elite)
        case "home": present(HomeScene()); return
        case "home_weekly": let h = HomeScene(); h.weeklyCard = true; present(h); return
        case "home_practice": Store.profile.dailyBest[Self.today.key] = 780; present(HomeScene()); return
        case "select": present(HeroSelectScene()); return
        case "select_locked": Store.profile.unlockedHeroes = Set(HeroID.allCases); present(HeroSelectScene()); return
        case "stars": Store.profile.stardust = 120; present(ConstellationScene(hero: .knight)); return
        case let s where s.hasPrefix("stars_"):
            // Every hero's figure (Igor: they overlapped). All heroes unlocked so the tabs show too.
            Store.profile.stardust = 400
            Store.profile.unlockedHeroes = Set(HeroID.allCases)
            present(ConstellationScene(hero: HeroID(rawValue: String(s.dropFirst(6))) ?? .knight)); return
        case "map", "pause": break
        case "codex": present(CodexScene()); return
        case "hall_records":
            // A made-up board, so the Records tab can be checked without a Game Center account.
            let names = ["Mirelle", "OldGrum", "Vesper_7", "Tallow", "Quillon"]
            GameCenter.demo[GameCenter.weeklyBoard] = .init(top: names.enumerated().map { .init(rank: $0.offset + 1, name: $0.element, score: 9340 - 870 * $0.offset, me: false) },
                                                             me: .init(rank: 17, name: "Starborn", score: 4120, me: true), total: 58)
            GameCenter.demo[GameCenter.dailyBoard] = .init(top: names.reversed().enumerated().map { .init(rank: $0.offset + 1, name: $0.element, score: 7710 - 640 * $0.offset, me: $0.offset == 2) },
                                                            me: .init(rank: 3, name: "Tallow", score: 6430, me: true), total: 21)
            let h = HallScene(); h.tab = .records
            present(h); return
        case "hall":
            // A profile part of the way: some medals gold, some iron, one counted medal half full.
            Store.profile.milestones = [.fool, .magician, .hierophant, .lovers, .chariot, .hermit, .wheel, .sun]
            Store.profile.winsByHero = [.knight]; Store.profile.runs = 12; Store.profile.totalKills = 430
            present(HallScene()); return
        case "paywall": present(UnlockScene { [weak self] in self?.present(HomeScene()) }); return
        case "finale":
            run.stats.kills = 14; run.stats.biggestHit = 860; run.stats.combos = 9; run.stats.goldEarned = 212
            present(ActFinaleScene(cleared: 1) { [weak self] in self?.present(HomeScene()) }); return
        case "promo":
            run.allies = [AllyInstance(id: .swordsman, level: 3), AllyInstance(id: .archer, level: 2)]
            run.promotion = 0
        case "squad":
            run.allies = [AllyInstance(id: .swordsman, level: 3, cls: .berserker), AllyInstance(id: .archer, level: 2, rarity: 1),
                          AllyInstance(id: .priestess, level: 1), AllyInstance(id: .hound, level: 2), AllyInstance(id: .golem, level: 1, rarity: 2)]
            run.debugEnter(.elite)
        case "squad_boss":
            // A full squad of ★★★ against an act 2 boss with a minion: the busiest battle layout (playtest 3).
            run.allies = [AllyInstance(id: .swordsman, level: 3), AllyInstance(id: .priestess, level: 3), AllyInstance(id: .swordsman, level: 3),
                          AllyInstance(id: .swordsman, level: 2), AllyInstance(id: .archer, level: 3), AllyInstance(id: .golem, level: 2)]
            run.act = 2
            run.debugEnter(.boss)
        case "story": present(StoryScene(pages: StoryScene.intro + StoryScene.ending) { [weak self] in self?.present(HomeScene()) }); return
        case "settings", "settings_locked": present(SettingsScene()); return
        case "end", "end_practice":
            if shot == "end_practice" { Store.profile.bestScore = 99_999 }
            // A believable finished run, so the screenshot shows the real count-up (not a fresh run's zeros).
            run.debugReward(.fight)
            run.act = 3
            run.stats.kills = 41; run.stats.combos = 63; run.stats.biggestHit = 1108; run.stats.goldEarned = 612
            run.stats.bossesWon = 3; run.stats.elitesWon = 3; run.stats.nodesVisited = 30; run.stats.battlesWon = 17
            // One run short of «25 runs», so the medal plate shows on this frame too.
            Store.profile.runs = max(Store.profile.runs, 24)
            finishRun(won: true); return
        case "strike": break
        case "store_select":
            // App Store shots: every hero open, as a returning player sees it.
            Store.profile.unlockedHeroes = Set(HeroID.allCases)
            present(HeroSelectScene()); return
        case "store_battle", "store_boss":
            // App Store shots: a strong mid-run bag in act 2 (big numbers, evolved symbols, a full squad).
            run.act = 2
            run.gold = 240
            for id in ["flame_sword", "hellfire", "thunder_spear", "fortune_blade", "crown", "loaded_dice", "aegis", "wild", "wild", "reaper_scythe"] {
                _ = run.addSymbol(id, level: 2)
            }
            run.allies = [AllyInstance(id: .swordsman, level: 3, cls: .berserker), AllyInstance(id: .archer, level: 2, rarity: 1),
                          AllyInstance(id: .priestess, level: 2), AllyInstance(id: .golem, level: 2, rarity: 2)]
            run.debugEnter(shot == "store_boss" ? .boss : .elite)
        default:
            if shot == nil { present(HomeScene()); return }
        }
        route()
    }

    /// A saved run that a new run replaces still pays its stardust (Igor's playtest: a free player who cleared act 1,
    /// pressed Later on the unlock screen and started over got nothing). A cleared trial counts as a played run.
    private func recordReplacedRun() {
        guard shot == nil, let old = Store.loadRun() else { return }
        let trialCleared = old.act >= 2 && !Purchase.shared.unlocked
        let summary = RunSummary(run: old, daily: dailyKey(for: old))
        // A ranked run that is replaced still counts on its table: a free player's cleared trial ends here, and a
        // day's single attempt is spent whatever happened to it (R14).
        if trialCleared || summary.daily.map({ !$0.contains("-W") }) == true { submitRanked(summary, run: old) }
        _ = Store.profile.record(summary, arcanaSeen: old.arcana, abandoned: !trialCleared)
        Store.saveProfile()
    }

    /// A free player closes the run that cleared act 1 (R15, players panel: it paid nothing visible, the stardust and
    /// the new hero arrived silently inside the next run). Recorded once as a played run, the save is cleared, and the
    /// run-end screen shows what it earned. Buying from the offer instead still continues the run.
    func closeTrial(_ old: RunState) {
        let summary = RunSummary(run: old, daily: dailyKey(for: old))
        let before = Store.profile
        submitRanked(summary, run: old)
        let earned = Store.profile.record(summary, arcanaSeen: old.arcana, abandoned: false)
        Store.saveProfile()
        runStarted = false
        Store.saveRun(nil)
        let end = RunEndScene(summary: summary, earned: earned)
        end.trialCleared = true
        let had = Set(Achievement.earned(in: before).map(\.id))
        end.medals = Achievement.earned(in: Store.profile).filter { a in
            if case .arcana = a { return false }
            if case .starOfFate = a { return false }
            return !had.contains(a.id)
        }
        present(end)
    }

    /// Sends a ranked run's score to its table, if the run is a fair entry (R14): its own day or week is still
    /// running (checked again in GameCenter), it is the day's first attempt, and it was started on the equal
    /// start of this version (a 1.0.1 weekly resumed after the update carries the player's own stars).
    @discardableResult
    func submitRanked(_ s: RunSummary, run r: RunState) -> String? {
        guard shot == nil, let key = s.daily else { return nil }
        let weekly = key.contains("-W")
        let d = weekly ? Self.thisWeek : Self.today
        // Returns a short note for the run-end screen when the score stays off the table (R15).
        guard d.key == key else { return Loc.t(weekly ? "end.weekover" : "end.dayover") }
        guard r.seed == d.seed, r.hero == d.hero, r.omenLevel == d.omen, r.bonus == d.bonus() else { return nil }
        if !weekly && Store.profile.dailyBest[key] != nil { return Loc.t("end.practice") }
        GameCenter.submit(s.score, key: key)
        return nil
    }

    func startRun(hero: HeroID, omen: Int) {
        recordReplacedRun()
        let seed = UInt64.random(in: 1...UInt64.max / 2)
        run = RunState(hero: hero, seed: seed, omen: omen, bonus: Store.profile.runBonus(for: hero), firstRun: Store.profile.isFirstRun)
        runStarted = true
        // Not a daily: a stale daily seed must not mark this run as one.
        UserDefaults.standard.removeObject(forKey: "daily.seed")
        // The new run replaces the saved one only now that a hero is chosen.
        Store.saveRun(run)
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
    /// Only the first attempt of a day is scored: later ones are played but not recorded.
    func startDaily() {
        recordReplacedRun()
        let d = Self.today
        let ud = UserDefaults.standard
        // Every attempt of the day stays marked as the day's run (R14: a second attempt used to lose the mark, so
        // its win raised the hero's omens like a normal run). Only the first is scored: the profile keeps one
        // result per day, and `submitRanked` sends nothing once it is there.
        ud.set(d.key, forKey: "daily.attempt")
        ud.set(String(d.seed), forKey: "daily.seed")
        ud.set(d.key, forKey: "daily.key")
        // Equal start (1.0.2): the same hero (knight or witch, open to everyone) and the same stars for everyone.
        run = RunState(hero: d.hero, seed: d.seed, omen: d.omen, bonus: d.bonus())
        runStarted = true
        actShown = 0
        route()
    }

    /// Weekly trial: the same run for every player this week, two rules at once. Every attempt is scored and the
    /// week's best is kept, so it can be retried all week.
    func startWeekly() {
        recordReplacedRun()
        let d = Self.thisWeek
        let ud = UserDefaults.standard
        ud.set(String(d.seed), forKey: "daily.seed")
        ud.set(d.key, forKey: "daily.key")
        // The week's hero is the knight or the witch, open to every player, and is played even before the witch is
        // unlocked for normal runs: the same hero, map and rules for everyone.
        // The act finales are remembered by seed, and a weekly seed lasts all week: forget them so a retry shows them.
        for act in 1...3 { ud.removeObject(forKey: ActFinaleScene.key(seed: d.seed, act: act)) }
        run = RunState(hero: d.hero, seed: d.seed, omen: d.omen, bonus: d.bonus())
        runStarted = true
        actShown = 0
        route()
    }

    /// This week's trial (ISO week, same for every player).
    static var thisWeek: DailyRun {
        // UTC, not the phone's zone (1.0.2): one shared board needs one week for everyone; Game Center's weekly board
        // also turns over on Monday 00:00 UTC.
        var cal = Calendar(identifier: .iso8601); cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        return DailyRun(weekYear: c.yearForWeekOfYear ?? 2026, week: c.weekOfYear ?? 1)
    }

    /// Today's daily run (same for every player).
    static var today: DailyRun {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        let c = cal.dateComponents([.year, .month, .day], from: Date())
        return DailyRun(year: c.year ?? 2026, month: c.month ?? 1, day: c.day ?? 1)
    }

    var dailyKey: String? { run.flatMap { dailyKey(for: $0) } }
    func dailyKey(for r: RunState) -> String? {
        let ud = UserDefaults.standard
        guard ud.string(forKey: "daily.seed") == String(r.seed) else { return nil }
        return ud.string(forKey: "daily.key")
    }

    func resume(_ r: RunState) {
        run = r
        runStarted = true
        route()
    }

    /// Records the run in the profile and shows the summary.
    /// `abandoned`: the player gave up (stardust still counts, but not as a played run).
    func finishRun(won: Bool, abandoned: Bool = false) {
        if won { run.screen = .victory } else { run.screen = .defeat }
        let summary = RunSummary(run: run, daily: dailyKey)
        // 1.0.2 (R3): players who never clear act 1 were never asked for a rating. A second moment: a finished (not
        // abandoned) run, the third or later, that beats the personal best. Compared BEFORE the run is recorded.
        let before = Store.profile
        if shot == nil, !abandoned, dailyKey == nil, before.runs >= 2, summary.score > 0, summary.score > before.bestScore {
            UserDefaults.standard.set(true, forKey: Self.rateArmedKey)
        }
        // A ranked run goes on its table: every finished weekly attempt (the table keeps the best) and a day's
        // first attempt, given up or not. Before `record`, which marks the day as played.
        var rankNote: String?
        if !abandoned || dailyKey.map({ !$0.contains("-W") }) == true { rankNote = submitRanked(summary, run: run) }
        let earned = Store.profile.record(summary, arcanaSeen: run.arcana, abandoned: abandoned)
        Store.saveProfile()
        runStarted = false
        Store.saveRun(nil)
        let end = RunEndScene(summary: summary, earned: earned)
        end.rankNote = shot == "end_practice" ? Loc.t("end.practice") : rankNote
        // 1.0.2 (R8): the Star of Fate is a keepsake, never a roll: the first time each hero beats the Weaver.
        end.keepsake = won && run.act >= 3 && !before.winsByHero.contains(run.hero)
        let had = Set(Achievement.earned(in: before).map(\.id))
        end.medals = Achievement.earned(in: Store.profile).filter { a in
            if case .arcana = a { return false }
            if case .starOfFate = a { return false }
            return !had.contains(a.id)
        }
        // Beating the Weaver (act 3 boss) earns the ending pages first.
        if won && run.act >= 3 && shot == nil {
            let hero = run.hero
            present(StoryScene(pages: StoryScene.ending) { [weak self] in
                self?.present(StoryScene.heroEpilogue(hero: hero) { [weak self] in self?.present(end) })
            })
        }
        else if !won && shot == nil { present(StoryScene.defeat { [weak self] in self?.present(end) }) }
        else { present(end) }
    }

    // MARK: App Store rating

    private static let rateFirstClearKey = "rb.rate.act1Cleared"
    private static let rateArmedKey = "rb.rate.armed"
    private static let ratedVersionKey = "ratedVersion"

    /// Kept for BattleScene's call after a boss win. The rating prompt no longer shows there (it covered the reward
    /// and the act finale): it is armed by the first act-1 clear (`noteActCleared`) and shown on the Home screen.
    func askForRatingAfterBossWin() {}

    /// The first time ever the player clears act 1, the rating prompt is armed for their next return to Home.
    private func noteActCleared(_ act: Int) {
        guard shot == nil, act == 1 else { return }
        let d = UserDefaults.standard
        guard !d.bool(forKey: Self.rateFirstClearKey) else { return }
        d.set(true, forKey: Self.rateFirstClearKey)
        d.set(true, forKey: Self.rateArmedKey)
    }

    /// Called when the Home screen is shown during a session (not at launch). Asks for a rating once the player is
    /// back home after their first act-1 clear: at most once per app version, never on the unlock screen, never in CI.
    /// Set when the player says «Later» on the purchase screen: no rating request in that session (R12).
    var offerDeclined = false

    private func askForRatingOnHome() {
        guard shot == nil, !offerDeclined else { return }
        let d = UserDefaults.standard
        guard d.bool(forKey: Self.rateArmedKey) else { return }
        let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1"
        guard d.string(forKey: Self.ratedVersionKey) != ver else { d.set(false, forKey: Self.rateArmedKey); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            // Still on Home (the player did not tap on) and still armed (two quick returns ask once).
            guard let self, self.view?.scene is HomeScene, d.bool(forKey: Director.rateArmedKey),
                  let scene = self.view?.window?.windowScene else { return }
            d.set(false, forKey: Director.rateArmedKey)
            d.set(ver, forKey: Director.ratedVersionKey)
            AppStore.requestReview(in: scene)
        }
    }

    /// Pause menu > Abandon run: counts as a defeat (stardust for what was reached), save cleared.
    func abandonRun() {
        guard run != nil, runStarted else { return }
        finishRun(won: false, abandoned: true)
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


    /// Shows the scene for the run's current screen.
    func route() {
        // A fight saved after it was already won or lost (app killed on the victory banner or
        // during the last spin) cannot be played on: settle it now instead of loading a dead battle.
        if run.screen == .battle {
            if let b = run.battle, b.phase != .player { run.finishBattle() }
            else if run.battle == nil { run.screen = .map }
        }
        Store.saveRun(run)
        if run.promotion != nil {
            switch run.screen {
            case .reward, .map: present(PromotionScene()); return
            default: break
            }
        }
        switch run.screen {
        case .map:
            // Free trial = act 1. Acts 2–3 need the one-time unlock; the run waits, saved, on this screen.
            // The act-2 title card plays first: the new world is the hook, then the unlock.
            // The act just cleared gets its finale once (kept per run, so it does not replay on relaunch).
            if shot == nil && run.act >= 2 && run.act != actShown
                && !UserDefaults.standard.bool(forKey: ActFinaleScene.key(seed: run.seed, act: run.act - 1)) {
                noteActCleared(run.act - 1)
                present(ActFinaleScene(cleared: run.act - 1) { [weak self] in self?.route() })
                return
            }
            if shot == nil && run.act != actShown {
                actShown = run.act
                present(StoryScene.actCard(act: run.act) { [weak self] in self?.route() })
                return
            }
            if run.act >= 2 && !Purchase.shared.unlocked {
                // A free player's ranked run ends at this screen: its score goes on the table now (R14: dying in
                // act 1 got a place, clearing it got none).
                submitRanked(RunSummary(run: run, daily: dailyKey), run: run)
                present(UnlockScene { [weak self] in self?.route() })
                return
            }
            let m = MapScene()
            present(m)
            if shot != nil { m.autoPick() }
        case .battle: present(BattleScene())
        case .reward:
            if run.reward == nil { run.leaveNode(); route(); return }
            present(RewardScene())
        case .rest: present(RestScene())
        case .forge: present(ForgeScene())
        case .shop: present(ShopScene())
        case .treasure(let a, let g): present(TreasureScene(arcana: a, gold: g))
        case .event(let id): present(EventScene(event: id))
        case .victory: finishRun(won: true)
        case .defeat: finishRun(won: false)
        }
    }

    /// CI screenshot mode: the headless simulator stops presenting frames, so the app renders
    /// its own scene offscreen every 1.5 s into Documents/shots/NN.png (CI copies the folder).
    /// Beside each picture goes NN.json: every text, button and art sprite on screen with its rectangle
    /// (LayoutDump), which tools/ci/layout_check.py checks for overlaps, text off the screen and text under 12 pt.
    private func startCapture() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("shots")
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        shotDir = dir
        var n = 0
        PerfProbe.shared.start()
        // App Store battle shots are picked by eye from a dense run (the hit lands between two 1.5 s frames).
        let dense = shot == "store_battle" || shot == "store_boss"
        Timer.scheduledTimer(withTimeInterval: dense ? 0.5 : 1.5, repeats: true) { [weak self] t in
            let perf = dir.appendingPathComponent("perf.txt")
            guard let self, let v = self.view, let scene = v.scene else { PerfProbe.shared.write(to: perf); return }
            n += 1
            if n > (dense ? 44 : 16) { t.invalidate(); PerfProbe.shared.write(to: perf); return }
            self.capture(scene, in: v, name: String(format: "%02d", n), to: dir)
            PerfProbe.shared.write(to: perf)
        }
    }

    /// Folder of the CI screenshots; nil outside `-shot` mode.
    private var shotDir: URL?
    private var snapshots = 0
    private static let maxSnapshots = 12

    /// One picture and its layout dump, `name`.png and `name`.json.
    private func capture(_ scene: SKScene, in v: SKView, name: String, to dir: URL) {
        let dump = LayoutDump.dump(scene, tag: name)
        PerfProbe.shared.note(nodes: dump.nodes, acting: dump.acting)
        if let json = dump.json { try? json.write(to: dir.appendingPathComponent(name + ".json")) }
        guard let tex = v.texture(from: scene) else { return }
        let img = UIImage(cgImage: tex.cgImage())
        try? img.pngData()?.write(to: dir.appendingPathComponent(name + ".png"))
    }

    /// CI only (`-shot`): an extra picture and layout dump of a moment the 1.5 s timer would miss (the tally slam,
    /// a number popping up). Files are t_<tag>_<k>.png/.json, at most 12 per launch. Does nothing in the real game.
    /// The picture is taken right after the current frame's actions, so call it once the nodes are in place.
    func snapshot(_ tag: String) {
        guard let dir = shotDir, snapshots < Self.maxSnapshots else { return }
        snapshots += 1
        let clean = String(tag.filter { $0.isLetter || $0.isNumber }.prefix(24))
        let name = "t_" + clean + String(format: "_%02d", snapshots)
        DispatchQueue.main.async { [weak self] in
            guard let self, let v = self.view, let scene = v.scene else { return }
            self.capture(scene, in: v, name: name, to: dir)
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
        // A battle left in the middle of a rushed turn must not leave the small sounds muted.
        Sound.shared.rushing = false
        Art.purgeIfLarge()
        // A steady 60 fps while things move: 120 Hz left an 8 ms budget that payouts kept missing, and it heated the
        // phone (Igor's playtest).
        v.preferredFramesPerSecond = 60
        // A quiet screen drops to 30 fps by itself (FrameGovernor); the battle switches its own rate.
        FrameGovernor.shared.sceneChanged(selfManaged: scene is BattleScene)
        // Home shown again during a session (not at launch): the moment for the rating prompt, if one is due.
        if scene is HomeScene && v.scene != nil { askForRatingOnHome() }
        scene.size = v.bounds.size
        scene.scaleMode = .resizeFill
        let menu = scene is HomeScene || scene is HeroSelectScene || scene is SettingsScene
            || scene is CodexScene || scene is HallScene || scene is ConstellationScene || scene is RunEndScene || scene is StoryScene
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


/// CI performance probe: a 120 Hz main-thread heartbeat. A gap well over one tick means the main
/// thread was blocked (texture decode, scene build, layout) and the player would feel a hitch.
/// Also records peak memory footprint, and the largest node tree and number of nodes with running actions seen at a
/// capture. Written next to the screenshots; CI reports it per screen.
final class PerfProbe {
    static let shared = PerfProbe()
    private var timer: Timer?
    private var last = CACurrentMediaTime()
    private var ticks = 0, hitches = 0, freezes = 0
    private var worst: Double = 0
    private var peakMB: Double = 0
    /// Largest node tree seen at a capture, and the most nodes with running actions (R11: what the screens cost).
    private var maxNodes = 0, maxActing = 0

    func note(nodes: Int, acting: Int) {
        maxNodes = max(maxNodes, nodes)
        maxActing = max(maxActing, acting)
    }

    func start() {
        guard timer == nil else { return }
        last = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let gap = now - last
        last = now
        ticks += 1
        if gap > 0.05 { hitches += 1 }      // over 3 frames at 60 fps
        if gap > 0.25 { freezes += 1 }      // a visible freeze
        worst = max(worst, gap)
        if ticks % 30 == 0 { peakMB = max(peakMB, Self.footprintMB()) }
    }

    func write(to url: URL) {
        let s = String(format: "hitches>50ms %d  freezes>250ms %d  worst %.0f ms  peak memory %.0f MB  nodes %d  acting %d\n",
                       hitches, freezes, worst * 1000, max(peakMB, Self.footprintMB()), maxNodes, maxActing)
        try? s.write(to: url, atomically: true, encoding: .utf8)
    }

    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}
