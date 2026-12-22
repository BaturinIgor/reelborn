// Four kinds of player for the balance simulation (`reelsim tiers`), and a simulated "player life":
// run 1, 2, 3 … with the stars bought from the stardust those runs really earned.
// The strong tier is the bot in Bot.swift, unchanged; the other three are written here.

/// How well the simulated player plays. Each tier models a habit real players have, not random noise.
public enum BotTier: String, Codable, CaseIterable {
    /// First hours: no holds planned, Reweave and Nudge used rarely and at random, takes the rarest reward,
    /// never reads enemy intents, never removes a symbol, spends gold at the first shop.
    case novice
    /// Knows the rules: holds what already lines up, Reweaves a reel with no line, takes rewards that match the
    /// bag's most common tag, looks for block when a big hit is coming.
    case regular
    /// The bot the game was tuned with (Bot.swift). Default everywhere.
    case strong
    /// Strong, plus: one turn of lookahead on lethal and defence, squad merges and a thin bag as a plan,
    /// the ultimate kept for the elite or boss ahead.
    case expert

    /// The `skill` the strong bot's code reads (how often it searches for the better hold or nudge).
    public var skill: Double {
        switch self {
        case .novice: return 0.2
        case .regular: return 0.6
        case .strong: return 0.8
        case .expert: return 1.0
        }
    }
}

/// The free trial as the app sells it. Mirrors `Purchase.trialHeroes` and `Purchase.trialStars`
/// (Reelborn/Game/Purchase.swift) and the act-2 unlock gate in `Director.route`: keep the three in step.
public enum TrialRules {
    public static let heroes: [HeroID] = [.knight, .witch]
    /// Stars per constellation a free player can light.
    public static let stars = 3
    /// The trial ends when the map of this act opens (act 1 is free).
    public static let paywallAct = 2
}

/// One fight of a bot run, for the balance report.
public struct BotFight: Equatable {
    public var act: Int
    /// 1-based node number in its act (14 = the boss).
    public var node: Int
    public var kind: NodeKind
    public var turns: Int
    public var won: Bool
    /// The fight reached the turn where enemies enrage.
    public var enraged: Bool
    /// Lost fights: the enemy that dealt the last hit ("self_damage" or "turn_cap" when there was none). "" when won.
    public var killer: String
}

public struct BotRunLog: Equatable {
    public var fights: [BotFight] = []
    public init() {}

    /// Call with the finished battle, before `RunState.finishBattle()`.
    mutating func add(_ b: Battle, run: RunState) {
        let kind: NodeKind = run.position.map { run.map.node($0).kind } ?? .fight
        var killer = ""
        if b.phase == .lost {
            if b.hp > 0 {
                killer = "turn_cap"
            } else {
                killer = "self_damage"
                for ev in b.events.reversed() {
                    if case let .enemyAttack(id, _, _) = ev {
                        killer = b.enemies.first(where: { $0.id == id })?.defID ?? "unknown"
                        break
                    }
                }
            }
        }
        fights.append(BotFight(act: run.act, node: run.currentFloor + 1, kind: kind, turns: b.turn, won: b.phase == .won,
                               enraged: b.turn >= b.enrageTurn, killer: killer))
    }
}

/// One run of a simulated player's life.
public struct BotLifeRun: Equatable {
    /// 1 = the player's first run ever.
    public var index: Int
    public var clearedAct1: Bool
    /// Beat the last boss (never true in the trial, which stops after act 1).
    public var won: Bool
    /// Act the run died in; 0 = it did not die.
    public var deathAct: Int
    /// 1-based node number of the death in that act (14 = the boss); 0 = it did not die.
    public var deathNode: Int
    /// Enemy that dealt the last hit, or "event" for a lost gamble; "" = it did not die.
    public var killer: String
    public var turns: Int
    public var fights: Int
    public var nodes: Int
    /// Fights that reached the enrage turn.
    public var enragedFights: Int
    /// Stardust this run earned, milestones included.
    public var stardust: Int
    /// Stars of this hero owned after spending that stardust.
    public var stars: Int
    /// The omen this run was played at.
    public var omen: Int

    public init(index: Int, run: RunState, log: BotRunLog, stardust: Int, stars: Int) {
        self.index = index
        omen = run.omenLevel
        clearedAct1 = run.act >= 2 || run.screen == .victory
        won = run.screen == .victory
        deathAct = 0; deathNode = 0; killer = ""
        if run.screen == .defeat {
            deathAct = run.act
            deathNode = run.currentFloor + 1
            if let last = log.fights.last, !last.won { killer = last.killer } else { killer = "event" }
        }
        // A lost fight never reaches `finishBattle`'s bookkeeping for won fights, so count fights from the log.
        turns = log.fights.reduce(0) { $0 + $1.turns }
        fights = log.fights.count
        nodes = run.stats.nodesVisited
        enragedFights = log.fights.filter { $0.enraged }.count
        self.stardust = stardust
        self.stars = stars
    }
}

/// A simulated player's life: `runs` runs in a row with one hero at omen 0. After each run the stardust it earned
/// (milestones included, exactly as `Profile.record` pays it) buys the cheapest star it can afford; stars unlock in
/// order and cost more each time, so the cheapest is always the next one. The first run is a first-ever run
/// (`RunState.firstRun`). `trial`: the free trial, i.e. the run stops when act 1 is cleared and only the first
/// `TrialRules.stars` stars can be bought.
public enum BotLife {
    /// `climbOmens`: the player takes the highest omen open to this hero on every run (the habit the app's default
    /// will teach), instead of staying at omen 0 forever.
    public static func play(tier: BotTier, hero: HeroID, runs: Int, seed: UInt64, trial: Bool, climbOmens: Bool = false) -> [BotLifeRun] {
        var profile = Profile()
        let bot = Bot(tier: tier)
        let talents = Constellation.talents(for: hero)
        let starLimit = trial ? min(TrialRules.stars, talents.count) : talents.count
        var out: [BotLifeRun] = []
        for k in 1...max(1, runs) {
            let runSeed: UInt64 = seed &* 2_654_435_761 &+ UInt64(k) &* 7919 &+ 17
            let botSeed: UInt64 = seed &* 40_503 &+ UInt64(k) &* 31 &+ 5
            let omen = climbOmens && !trial ? profile.maxOmen(for: hero) : 0
            var run = RunState(hero: hero, seed: runSeed, omen: omen, bonus: profile.runBonus(for: hero), firstRun: profile.isFirstRun)
            var rng = SeededRNG(seed: botSeed)
            var log = BotRunLog()
            bot.playRun(&run, rng: &rng, stopAtAct: trial ? TrialRules.paywallAct : 4, log: &log)
            // A trial run that cleared act 1 waits at the paywall; the app records it (not as abandoned) when the
            // next run replaces it, so its stardust is in the bank before the next run starts.
            let earned = profile.record(RunSummary(run: run), arcanaSeen: run.arcana)
            var owned = 0
            for i in 0..<starLimit {
                if profile.talents.contains(talents[i].id) || profile.buy(talent: talents[i].id, hero: hero) { owned += 1 } else { break }
            }
            out.append(BotLifeRun(index: k, run: run, log: log, stardust: earned.stardust, stars: owned))
        }
        return out
    }
}

// MARK: - Tier play

extension Bot {
    /// Damage the shown intents will deal this turn before the hero's block, computed the way the battle does it.
    static func incoming(_ b: Battle) -> Int {
        var total = 0
        for e in b.aliveEnemies where e.intent.kind == .attack || e.intent.kind == .attackBlock {
            let d = e.def
            let bossK: Double = d.tier == .boss ? Balance.bossDamage(d.act) : 1
            let k: Double = Balance.damage(d.act) * b.omen.enemyDamage * bossK * b.enrage
            var weak = e.weaken
            for _ in 0..<max(1, e.intent.times) {
                let raw = max(0, e.intent.value + e.strength - weak)
                weak = 0
                total += max(0, Int((Double(raw) * k).rounded()))
            }
        }
        return total
    }

    /// Target like the strong bot: the enemy this reel can kill, else the one that hits hardest.
    static func aim(_ b: inout Battle) {
        let alive = b.aliveEnemies
        let dmg = b.preview.total.damage * b.numberScale
        if let kill = alive.filter({ $0.hp + $0.block <= dmg }).max(by: { $0.intent.value < $1.intent.value }) {
            b.setTarget(kill.id)
        } else if let hard = alive.max(by: { $0.intent.value * $0.intent.times < $1.intent.value * $1.intent.times }) {
            b.setTarget(hard.id)
        }
    }

    /// One turn of a novice, regular or expert (the strong bot's turn is `playTurn` itself). Always ends in a Strike.
    func playTierTurn(_ b: inout Battle, rng: inout SeededRNG) {
        switch tier {
        case .novice: noviceTurn(&b, rng: &rng)
        case .regular: regularTurn(&b, rng: &rng)
        case .expert: expertTurn(&b, rng: &rng)
        case .strong: b.commit()   // never reached: `playTurn` plays the strong turn
        }
    }

    // MARK: Novice

    /// Presses the glowing ultimate as soon as it lights, never retargets, never reads intents.
    /// Reweave and Nudge are rare and unplanned: random columns, even when the reel was already good.
    func noviceTurn(_ b: inout Battle, rng: inout SeededRNG) {
        if b.ultReady { b.armUltimate() }
        if b.respinsLeft > 0, rng.chance(0.3) {
            b.held = []
            for c in 0..<b.reel.cols where rng.chance(0.25) { b.toggleHold(c) }
            b.respin()
        }
        if b.nudgesLeft > 0, rng.chance(0.2) {
            let col = rng.int(b.reel.cols)
            let up = rng.chance(0.5)
            b.nudge(col: col, up: up)
        }
        b.commit()
    }

    // MARK: Regular

    /// Greedy, one step at a time: Reweave only a poor preview (no line, or too little block under a big attack),
    /// keeping what already lines up; then the nudge that reads best on the preview.
    func regularTurn(_ b: inout Battle, rng: inout SeededRNG) {
        Self.aim(&b)
        if b.ultReady { b.armUltimate() }
        let danger = Self.incoming(b)
        // A "big" attack takes a third of the hero's current HP or more: then block comes before damage.
        let big = danger > 0 && danger * 3 >= b.hp
        while b.respinsLeft > 0 {
            let p = b.preview
            let short = big && p.total.block * 2 < danger
            if !p.combos.isEmpty && !short { break }
            let holds = Self.regularHolds(b, result: p, wantBlock: short)
            // A lit line is not thrown away to look for block the reel does not even show.
            if !p.combos.isEmpty && holds.isEmpty { break }
            b.held = []
            for c in holds { b.toggleHold(c) }
            b.respin()
        }
        if b.nudgesLeft > 0, rng.chance(skill) {
            var best = Self.plainScore(b, danger: danger, big: big)
            var bestMove: (Int, Bool)?
            for c in 0..<b.reel.cols { for up in [true, false] {
                var t = b
                if t.nudge(col: c, up: up) { let s = Self.plainScore(t, danger: danger, big: big); if s > best { best = s; bestMove = (c, up) } }
            } }
            if let m = bestMove { b.nudge(col: m.0, up: m.1) }
        }
        b.commit()
    }

    /// Columns a regular player keeps: under a big attack the ones that carry block; otherwise the columns of a
    /// lit line, or of the symbol family the reel shows most.
    static func regularHolds(_ b: Battle, result: SpinResult, wantBlock: Bool) -> [Int] {
        var cols = Set<Int>()
        if wantBlock {
            for (cell, e) in result.perCell where e.block > 0 { cols.insert(cell.col) }
            return cols.sorted()
        }
        for combo in result.combos { for c in combo.cells { cols.insert(c.col) } }
        if !cols.isEmpty { return cols.sorted() }
        var count: [String: Int] = [:]
        for cell in b.reel.cells {
            let d = Catalog.symbol(b.reel.at(cell).defID)
            if !d.isCurse { count[d.family, default: 0] += 1 }
        }
        // Ties go to the alphabetically first family, so the same reel always gives the same holds.
        guard let top = count.max(by: { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) })?.key else { return [] }
        for cell in b.reel.cells where Catalog.symbol(b.reel.at(cell).defID).family == top { cols.insert(cell.col) }
        return cols.sorted()
    }

    /// What a regular player reads off the preview: damage first; block counts only against a big hit.
    static func plainScore(_ b: Battle, danger: Int, big: Bool) -> Double {
        let e = b.preview.total
        let lowHP = b.hp * 2 < b.maxHP
        var v = Double(e.damage) + Double(e.aoe * b.aliveEnemies.count)
        v += Double(min(e.block, danger)) * (big ? 1.5 : 0.4)
        v += Double(e.heal) * (lowHP ? 1.0 : 0.3)
        v += Double(e.poison + e.burn) + Double(e.fate) * 0.2 + Double(e.gold) * 0.2
        v -= Double(e.selfDamage) * 1.5
        return v
    }

    // MARK: Expert

    enum Foresight { case win, loss, open }

    /// One turn ahead: what striking with this reel leads to. Only what a player can work out from the preview
    /// and the shown intents is read (won, lost), never the next spin.
    static func peek(_ b: Battle) -> Foresight {
        var t = b
        t.commit()
        if t.phase == .won { return .win }
        if t.phase == .lost { return .loss }
        return .open
    }

    /// Value of striking with this reel, read one turn ahead: a win beats everything, a loss is the worst;
    /// otherwise the hit itself plus the HP the hero keeps once the enemies have answered.
    static func foresight(_ b: Battle) -> Double {
        var t = b
        t.commit()
        if t.phase == .won { return 100_000 + Double(t.hp) }
        if t.phase == .lost { return -100_000 }
        var e = b.preview.total
        let targetHP = (b.enemies.first(where: { $0.id == b.target && $0.isAlive })?.hp ?? 0) / max(1, b.numberScale)
        e.damage = min(e.damage, targetHP + 15)
        let lowHP = b.hp * 3 < b.maxHP
        // HP kept: the incoming damage that did not land (blocked, weakened, its dealer killed), plus healing, minus self damage.
        let kept = Double(t.hp - b.hp + incoming(b))
        var v = Double(e.damage) + Double(e.aoe * b.aliveEnemies.count)
        v += kept * (lowHP ? 1.6 : 1.2)
        v += Double(e.gold) * 0.4 + Double(e.fate) * 0.3
        v += Double(e.poison) * 1.5 + Double(e.burn) * 1.2 + Double(e.weaken) * 0.3
        return v
    }

    /// The strong bot's turn with one turn of lookahead: a reel that wins is struck as it is, a reel that loses
    /// is always respun (keeping block and healing), and the nudge is chosen by what the enemies' answer leaves.
    func expertTurn(_ b: inout Battle, rng: inout SeededRNG) {
        Self.aim(&b)
        // The ultimate: spent at once on elites and bosses. In a normal fight it is kept when an elite or boss is
        // one or two nodes ahead (`bankUltimate`), unless the hero would otherwise die this turn.
        if b.ultReady {
            let special = b.enemies.contains(where: { $0.def.tier != .normal })
            if special || !bankUltimate || Self.incoming(b) >= b.hp { b.armUltimate() }
        }
        while b.respinsLeft > 0 {
            let now = Self.peek(b)
            if now == .win { break }
            let losing = now == .loss
            if !losing && Self.score(b) > Double(b.reel.cols * b.reel.rows) * 1.6 { break }
            let result = b.preview
            var keep = [Double](repeating: 0, count: b.reel.cols)
            for cell in b.reel.cells {
                let e = result.perCell[cell] ?? Effect.none
                if losing { keep[cell.col] += Double(e.block + e.heal) * 2 + e.value * 0.25 } else { keep[cell.col] += e.value }
            }
            var comboCols = Set<Int>()
            for combo in result.combos { for c in combo.cells { comboCols.insert(c.col) } }
            let avg = keep.reduce(0, +) / Double(max(1, b.reel.cols))
            b.held = []
            for c in 0..<b.reel.cols where (!losing && comboCols.contains(c)) || keep[c] > avg * 1.25 { b.toggleHold(c) }
            if !losing && b.held.count >= b.reel.cols - 1 { break }
            b.respin()
        }
        if b.nudgesLeft > 0 {
            var best = Self.foresight(b)
            var bestMove: (Int, Bool)?
            if best < 100_000 {
                // Rank every nudge by the strong bot's score, then look one turn ahead at the best three.
                var options: [(score: Double, col: Int, up: Bool)] = []
                for c in 0..<b.reel.cols { for up in [true, false] {
                    var t = b
                    if t.nudge(col: c, up: up) { options.append((score: Self.score(t), col: c, up: up)) }
                } }
                var tried = 0
                while tried < 3 && !options.isEmpty {
                    var k = 0
                    for i in options.indices where options[i].score > options[k].score { k = i }
                    let o = options.remove(at: k)
                    tried += 1
                    var t = b
                    t.nudge(col: o.col, up: o.up)
                    let v = Self.foresight(t)
                    if v > best { best = v; bestMove = (o.col, o.up) }
                }
            }
            if let m = bestMove { b.nudge(col: m.0, up: m.1) }
        }
        b.commit()
    }

    /// True when an elite or the boss is one or two nodes past the current one, on any path.
    static func eliteOrBossAhead(_ run: RunState) -> Bool {
        guard let p = run.position else { return false }
        var frontier = run.map.node(p).next
        for _ in 0..<2 {
            var further: [Int] = []
            for id in frontier {
                let n = run.map.node(id)
                if n.kind == .elite || n.kind == .boss { return true }
                further += n.next
            }
            frontier = further
        }
        return false
    }

    /// ★★★ class for the ally waiting for one: the class whose effect is worth more (0 = first, 1 = second).
    static func betterClass(_ run: RunState) -> Int {
        guard let k = run.promotion, run.allies.indices.contains(k) else { return 0 }
        let a = run.allies[k]
        let base = a.id.effect(level: a.level)
        let pair = a.id.classes
        let squad = run.allies.count
        return pair.1.shape(base, squad: squad).value > pair.0.shape(base, squad: squad).value ? 1 : 0
    }

    // MARK: Between fights

    func tierNode(_ opts: [MapNode], run: RunState, rng: inout SeededRNG) -> MapNode {
        switch tier {
        case .novice:
            // Taps whatever looks interesting: no plan for HP or gold.
            return opts[rng.int(opts.count)]
        case .regular:
            // Like the strong bot, but a little overconfident about elites and quicker to shop.
            let hpFrac = Double(run.hp) / Double(max(1, run.maxHP))
            func want(_ n: MapNode) -> Double {
                switch n.kind {
                case .rest: return hpFrac < 0.5 ? 10 : 2
                case .elite: return hpFrac > 0.6 ? 6 : 0.5
                case .shop: return run.gold >= 100 ? 7 : 1
                case .forge: return 5
                case .event: return 4
                case .fight: return hpFrac > 0.4 ? 5 : 2
                case .treasure, .boss: return 10
                }
            }
            return opts.max { want($0) < want($1) } ?? opts[0]
        case .strong, .expert:
            return chooseNode(opts, run: run)
        }
    }

    /// The rarest of the offered symbols (the first one on a tie).
    static func rarest(_ ids: [String]) -> String? {
        var best: String? = nil
        for id in ids {
            if let b = best {
                if Catalog.symbol(id).rarity > Catalog.symbol(b).rarity { best = id }
            } else {
                best = id
            }
        }
        return best
    }

    /// The tag most symbols in the bag share (curses and wilds aside); ties go to the alphabetically first tag.
    static func commonTag(_ run: RunState) -> Tag? {
        var count: [Tag: Int] = [:]
        for s in run.bag {
            let d = Catalog.symbol(s.defID)
            if d.isCurse { continue }
            for t in d.tags where t != .wild { count[t, default: 0] += 1 }
        }
        return count.max(by: { $0.value < $1.value || ($0.value == $1.value && $0.key.rawValue > $1.key.rawValue) })?.key
    }

    /// The strong bot's symbol value plus the expert's two plans: deepen the family that already makes lines, and
    /// collect one unit's summon symbols so its merges (★ → ★★★) keep coming.
    static func plannedValue(_ id: String, _ run: RunState) -> Double {
        let d = Catalog.symbol(id)
        var v = symbolValue(id, run)
        if d.isCurse { return v }
        let sameFamily = run.bag.filter { Catalog.symbol($0.defID).family == d.family }.count
        if sameFamily >= 3 { v += 1.0 }
        if AllyID.summoned(by: d.family) != nil { v += sameFamily >= 2 ? 2.5 : 0.5 }
        return v
    }

    /// Bag thinning: a curse first; else the lowest-valued plain symbol, alone in its family before any other
    /// (a lone symbol never makes a line). Summon symbols, upgraded symbols and rares are part of a plan and stay.
    static func thinTarget(_ run: RunState) -> Int? {
        if let curse = run.bag.first(where: { Catalog.symbol($0.defID).isCurse }) { return curse.id }
        guard run.nonCurseCount > RunState.minBagSize else { return nil }
        var families: [String: Int] = [:]
        for s in run.bag { families[Catalog.symbol(s.defID).family, default: 0] += 1 }
        var target: Int? = nil
        var worst = Double.greatestFiniteMagnitude
        for s in run.bag {
            let d = Catalog.symbol(s.defID)
            if AllyID.summoned(by: d.family) != nil || s.level >= 2 || d.rarity >= .rare { continue }
            let together = (families[d.family] ?? 0) > 1
            if together && d.rarity != .common { continue }
            let v = symbolValue(s.defID, run) + (together ? 3.0 : 0.0)
            if v < worst { worst = v; target = s.id }
        }
        return target
    }

    /// The squad member to train at a rest site: the one closest to ★★★ (the promotion is the big step).
    static func trainee(_ run: RunState) -> Int? {
        var best: Int? = nil
        for k in run.allies.indices where run.allies[k].level < 3 {
            if let b = best {
                if run.allies[k].level > run.allies[b].level { best = k }
            } else {
                best = k
            }
        }
        return best
    }

    static func isHeal(_ item: ShopItem) -> Bool {
        if case .heal = item.kind { return true }
        return false
    }

    /// Reward screen for novice, regular and expert. Always leaves the screen.
    func tierReward(_ run: inout RunState) {
        let offered = run.reward?.symbols ?? []
        var pick: String? = nil
        switch tier {
        case .novice:
            // Takes the shiniest one, every time.
            pick = Self.rarest(offered)
        case .regular:
            // Takes what matches the bag's most common tag; if nothing does, the rarest, until the bag holds 20.
            var matching: [String] = []
            if let tag = Self.commonTag(run) { matching = offered.filter { Catalog.symbol($0).tags.contains(tag) } }
            if !matching.isEmpty {
                pick = Self.rarest(matching)
            } else if run.bag.count < 20 {
                pick = Self.rarest(offered)
            }
        case .expert:
            // Keeps the bag thin: takes a symbol only when it fits the plan (or the bag is still small).
            let best = offered.max { Self.plannedValue($0, run) < Self.plannedValue($1, run) }
            if let s = best, Self.plannedValue(s, run) > 5.0 || run.bag.count < 11 { pick = s }
        case .strong:
            break
        }
        run.takeReward(symbol: pick)
    }

    /// Shop for novice, regular and expert (the caller leaves the node).
    func tierShop(_ run: inout RunState) {
        switch tier {
        case .novice:
            // Spends gold as soon as it can, top to bottom. Never removes a symbol; a potion only when hurt.
            for (k, item) in run.shop.enumerated() where !item.sold {
                switch item.kind {
                case .remove: break
                case .heal: if run.hp < run.maxHP { run.buy(k) }
                default: run.buy(k)
                }
            }
        case .regular:
            // Removes a curse but never a real symbol; then cards and fighters, one symbol that fits the bag,
            // a potion below half HP.
            if let k = run.shop.firstIndex(where: { $0.kind == .remove }),
               let curse = run.bag.first(where: { Catalog.symbol($0.defID).isCurse }) {
                run.buy(k, removing: curse.id)
            }
            for (k, item) in run.shop.enumerated() where !item.sold {
                switch item.kind {
                case .arcana, .ally: run.buy(k)
                default: break
                }
            }
            if let tag = Self.commonTag(run) {
                var cheapest: Int? = nil
                for k in run.shop.indices where !run.shop[k].sold {
                    if case let .symbol(s) = run.shop[k].kind, Catalog.symbol(s).tags.contains(tag) {
                        if let c = cheapest {
                            if run.shop[k].price < run.shop[c].price { cheapest = k }
                        } else {
                            cheapest = k
                        }
                    }
                }
                if let c = cheapest { run.buy(c) }
            }
            if run.hp * 2 < run.maxHP, let h = run.shop.firstIndex(where: { Self.isHeal($0) }) { run.buy(h) }
        case .expert:
            let removal = run.shop.firstIndex(where: { $0.kind == .remove })
            // A curse goes first, whatever else is on sale.
            if let k = removal, let curse = run.bag.first(where: { Catalog.symbol($0.defID).isCurse }) {
                run.buy(k, removing: curse.id)
            }
            // Fighters before cards while the squad is small (a fighter acts every turn and can merge), cards first after.
            let allyFirst = run.allies.count < 3
            for pass in 0..<2 {
                let wantAlly = (pass == 0) == allyFirst
                for (k, item) in run.shop.enumerated() where !item.sold {
                    switch item.kind {
                    case .ally: if wantAlly { run.buy(k) }
                    case .arcana: if !wantAlly { run.buy(k) }
                    default: break
                    }
                }
            }
            // Then thin the bag with what is left.
            if let k = removal, !run.shop[k].sold, run.gold >= run.shop[k].price, run.bag.count > RunState.minBagSize + 1,
               let t = Self.thinTarget(run) {
                run.buy(k, removing: t)
            }
            // One symbol, and only one that fits the plan.
            var bestIndex: Int? = nil
            var bestValue = 5.0
            for k in run.shop.indices where !run.shop[k].sold {
                if case let .symbol(s) = run.shop[k].kind {
                    let v = Self.plannedValue(s, run)
                    if v > bestValue { bestValue = v; bestIndex = k }
                }
            }
            if let k = bestIndex { run.buy(k) }
            if run.hp * 2 < run.maxHP, let h = run.shop.firstIndex(where: { Self.isHeal($0) }) { run.buy(h) }
        case .strong:
            shop(&run)
        }
    }

    /// Rest site for novice, regular and expert. Always leaves the screen.
    func tierRest(_ run: inout RunState) {
        func upgradable(_ s: SymbolInstance) -> Bool { s.level < 2 && !Catalog.symbol(s.defID).isCurse }
        switch tier {
        case .novice:
            // Rests unless nearly full; otherwise sharpens the first symbol in the bag.
            if run.hp * 100 < run.maxHP * 90 {
                run.rest(heal: true)
            } else if let w = run.bag.first(where: { upgradable($0) }) {
                run.rest(heal: false, upgrade: w.id)
            } else {
                run.rest(heal: true)
            }
        case .regular:
            // Heals below 60%; otherwise sharpens a symbol of the bag's main tag.
            if run.hp * 100 < run.maxHP * 60 {
                run.rest(heal: true)
            } else {
                var fits: SymbolInstance? = nil
                if let tag = Self.commonTag(run) {
                    fits = run.bag.first(where: { upgradable($0) && Catalog.symbol($0.defID).tags.contains(tag) })
                }
                if let w = fits ?? run.bag.first(where: { upgradable($0) }) {
                    run.rest(heal: false, upgrade: w.id)
                } else {
                    run.rest(heal: true)
                }
            }
        case .expert:
            // Heals below 55%; with HP to spare trains the fighter closest to ★★★; otherwise sharpens the best symbol.
            let candidates = run.bag.filter { upgradable($0) }
            if run.hp * 100 < run.maxHP * 55 {
                run.rest(heal: true)
            } else if run.hp * 100 >= run.maxHP * 70, let k = Self.trainee(run) {
                run.rest(heal: false, trainAlly: k)
            } else if let w = candidates.max(by: { Self.plannedValue($0.defID, run) < Self.plannedValue($1.defID, run) }) {
                run.rest(heal: false, upgrade: w.id)
            } else {
                run.rest(heal: true)
            }
            while run.promotion != nil { run.promote(Self.betterClass(run)) }
        case .strong:
            run.rest(heal: true)   // never reached: `playRun` plays the strong rest
        }
    }

    /// Forge for the novice: any of the three offers, without weighing the max-HP price of a bigger machine.
    func noviceForge(_ run: inout RunState, rng: inout SeededRNG) {
        let roll = rng.int(3)
        if roll == 0, run.canExpandRows {
            run.forge(addRow: true)
        } else if roll == 1, run.canExpandColumns {
            run.forge(addColumn: true)
        } else if let w = run.bag.first(where: { $0.level < 2 && !Catalog.symbol($0.defID).isCurse }) {
            run.forge(upgrade: w.id)
        } else {
            run.leaveNode()
        }
    }

    /// Event for the novice: any choice it can pay for.
    func noviceEvent(_ run: inout RunState, id: String, rng: inout SeededRNG) {
        let ev = Events.event(id)
        let open = ev.choices.indices.filter { run.canChoose(event: id, choice: $0) }
        let choice = open.isEmpty ? ev.choices.count - 1 : open[rng.int(open.count)]
        run.choose(event: id, choice: choice)
    }
}
