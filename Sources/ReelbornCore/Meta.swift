/// One node of a hero's constellation (meta talents bought with stardust).
public struct Talent: Codable, Equatable, Identifiable {
    public var id: String
    public var cost: Int
    /// Talents unlock in order along the constellation; this one needs `requires` first.
    public var requires: String?
    public var bonus: RunStartBonus
    public var art: String
}

public enum Constellation {
    /// 15 stars per hero. Costs grow ~25% per star and every star is worth more than the one before it,
    /// so the constellation fills over roughly 20–25 runs of one hero instead of two. Stars 5, 10 and 15
    /// are the big ones (★). Each hero leans on its own stat: knight HP, witch fate, rogue gold,
    /// necromancer a thinner bag, alchemist rests.
    /// Each star costs more and gives more than the one before (Igor, Dec 19: smooth over the whole game, every upgrade bigger).
    /// R11: the three free-trial stars cost 30/45/60 (were 40/55/70), so a regular trial player lights all three
    /// within runs 2–3: a death near floor 8 pays 2·9 + 5 (Fool) = 23 dust, an act-1 clear 2·14 + 20 + 4 per elite = 52,
    /// plus 15 (Hierophant) and 7 (Magician) the first time. The total per hero is 3 725 (−0.8%).
    public static let costs = [30, 45, 60, 90, 115, 145, 180, 215, 255, 300, 345, 395, 450, 510, 590]
    public static func isMajor(_ n: Int) -> Bool { n % 5 == 0 }

    // What a star's effects cost in gold at the run's own shop prices (R11: the old weights priced a symbol at
    // 5 max HP, so the "every star beats the last" test passed while the real value fell at stars 5, 7, 9, 11, 13).
    /// Gold per max-HP point: the shop heals 20 HP for 30 gold once; max HP is refilled at every rest and after each boss.
    public static let hpValue = 3.0
    /// Gold per starting fate point: fate has no shop price; events pay gold and fate at about one for one.
    public static let fateValue = 1.0
    /// Gold a run spends in shops (R9 mass report: knight and necromancer earn 816–876 at omen 0), so −5% is worth 35.
    public static let shopSpend = 700.0
    /// Gold per +1% rest heal: about three rests a run, each +0.6 HP, at the shop's 1.5 gold per healed HP.
    public static let restValue = 2.8
    /// Gold per removed starting symbol: the first shop removal costs 50 (`RunState.removePrice`).
    public static let removeValue = 50.0
    /// An ally level is worth half the ally's shop price (two merges take a new ally to ★★★).
    public static let allyLevelShare = 0.5

    /// How much a star is worth in gold coins at shop prices: symbols, the ally and arcana at their real prices,
    /// the rest by the weights above. A unit test holds the promise that every star beats the one before it.
    public static func value(_ b: RunStartBonus, hero: HeroID) -> Double {
        var v = Double(b.maxHP) * hpValue + Double(b.gold) + Double(b.fate) * fateValue
        for s in b.extraSymbols { v += Double(Catalog.symbol(s).rarity.shopPrice) }
        v += b.shopDiscount * shopSpend + Double(b.restHealBonus) * restValue + Double(b.removeStarting) * removeValue
        if let a = b.ally { v += Double(a.price) }
        v += Double(b.allyLevel) * Double(starAlly(hero).price) * allyLevelShare
        for a in b.arcana { v += Double(a.shopPrice) }
        return v
    }

    /// The fighter a hero's constellation calls (star 10) and trains (star 14).
    static func starAlly(_ hero: HeroID) -> AllyID {
        switch hero {
        case .knight: return .swordsman
        case .witch: return .battlemage
        case .rogue: return .archer
        case .necromancer: return .hound
        case .alchemist: return .golem
        }
    }

    /// Gold added on top of a star's own effects (star number → coins). At shop prices these stars were worth less
    /// than the star before them; the order of the stars is saved by index, so the dip is filled with gold instead
    /// of reordering (R11 meeting). Each amount lifts the star at least 3 gold above its predecessor.
    static let goldTopUp: [HeroID: [Int: Int]] = [
        .knight: [5: 20, 7: 25, 9: 30, 11: 30, 13: 65, 14: 55],
        .witch: [7: 40, 8: 20, 9: 15, 11: 40, 13: 80, 14: 35],
        .rogue: [5: 14, 7: 5, 9: 31, 11: 15, 13: 31, 14: 38],
        .necromancer: [7: 35, 8: 15, 9: 20, 11: 40, 13: 60, 14: 30],
        .alchemist: [5: 20, 7: 35, 9: 60, 11: 50, 13: 85, 14: 65],
    ]

    static func multipliers(_ hero: HeroID) -> (hp: Double, gold: Double, fate: Double, rest: Double) {
        let h = hero.rawValue
        return (["knight": 1.3, "witch": 1.0, "rogue": 1.6, "necromancer": 1.0, "alchemist": 0.5][h]!,
                ["knight": 1.0, "witch": 1.0, "rogue": 1.5, "necromancer": 1.0, "alchemist": 1.1][h]!,
                ["knight": 1.0, "witch": 1.5, "rogue": 1.1, "necromancer": 1.2, "alchemist": 1.0][h]!,
                hero == .alchemist ? 1.2 : 1.0)
    }

    public static func talents(for hero: HeroID) -> [Talent] { talents(for: hero, topUps: true) }

    /// `topUps: false` gives the stars without the gold top-ups (tests compare the two).
    static func talents(for hero: HeroID, topUps: Bool) -> [Talent] {
        let h = hero.rawValue
        let extraGold: [Int: Int] = topUps ? (goldTopUp[hero] ?? [:]) : [:]
        func t(_ n: Int, _ b: (inout RunStartBonus) -> Void) -> Talent {
            var bonus = RunStartBonus(); b(&bonus)
            bonus.gold += extraGold[n] ?? 0
            return Talent(id: "\(h)_\(n)", cost: costs[n - 1], requires: n == 1 ? nil : "\(h)_\(n - 1)", bonus: bonus, art: "talent_k_\(((n - 1) % 8) + 1)")
        }
        // The rogue's signature was the horseshoe (gold and fate, no damage): three of them in the starting bag made
        // him WEAKER with every such star (R11 bots: expert rogue won 64% of first runs and 30% with seven stars).
        // Throwing knives belong to his dagger family and hit harder with every dagger on the reel.
        let sig: String = ["knight": "longsword", "witch": "fireball", "rogue": "throwing_knives", "necromancer": "skull", "alchemist": "emerald"][h]!
        let ally = starAlly(hero)
        let (hpK, goldK, fateK, _) = multipliers(hero)
        func hp(_ v: Int) -> Int { Int((Double(v) * hpK).rounded()) }
        func gold(_ v: Int) -> Int { Int((Double(v) * goldK).rounded()) }
        func fate(_ v: Int) -> Int { Int((Double(v) * fateK).rounded()) }
        let restK = hero == .alchemist ? 1.2 : 1.0
        return [
            t(1) { $0.maxHP = hp(3) },
            t(2) { $0.gold = gold(16) },
            t(3) { $0.fate = fate(25) },
            t(4) { $0.extraSymbols = [sig]; $0.gold = gold(4) },
            t(5) { $0.shopDiscount = 0.05; $0.gold = gold(12) },
            t(6) { $0.removeStarting = 1; $0.fate = fate(25) },
            t(7) { $0.maxHP = hp(7); $0.gold = gold(30) },
            t(8) { $0.extraSymbols = [sig]; $0.restHealBonus = Int(5 * restK); $0.gold = gold(28) },
            t(9) { $0.maxHP = hp(9); $0.fate = fate(40) },
            t(10) { $0.ally = ally; $0.gold = gold(12) },
            t(11) { $0.shopDiscount = 0.05; $0.maxHP = hp(8); $0.gold = gold(30) },
            t(12) { $0.removeStarting = 1; $0.extraSymbols = [sig]; $0.fate = fate(60) },
            t(13) { $0.maxHP = hp(12); $0.restHealBonus = Int(5 * restK); $0.gold = gold(50) },
            t(14) { $0.allyLevel = 1; $0.maxHP = hp(6); $0.fate = fate(50) },
            t(15) { $0.arcana = [.fool]; $0.extraSymbols = [ally.summonSymbol]; $0.maxHP = hp(8) },
        ]
    }
}

/// The 22 major arcana are the game's milestones: each one is a goal with a stardust prize.
public enum Milestone: String, Codable, CaseIterable {
    case fool, magician, highPriestess, empress, emperor, hierophant, lovers, chariot, strength, hermit, wheel
    case justice, hangedMan, death, temperance, devil, tower, star, moon, sun, judgement, world

    public var reward: Int { 5 + 2 * (Milestone.allCases.firstIndex(of: self) ?? 0) }
    public var art: String { "milestone_\(rawValue)" }
}

public struct RunSummary: Codable, Equatable {
    public var hero: HeroID
    public var omen: Int
    public var won: Bool
    public var act: Int
    public var floor: Int
    public var stats: RunStats
    public var allies: Int
    public var finalHP: Int
    public var daily: String?

    public init(run: RunState, daily: String? = nil) {
        hero = run.hero; omen = run.omenLevel; won = run.screen == .victory; act = run.act
        floor = run.currentFloor; stats = run.stats; allies = run.allies.count; finalHP = run.hp; self.daily = daily
    }

    /// Stardust earned. Every run gives something, so a loss still moves the constellation.
    public var stardust: Int {
        let s = stats
        let base = 2 * s.nodesVisited + 4 * s.elitesWon + 20 * s.bossesWon + (won ? 40 + 8 * omen : 0)
        return Int((Double(base) * (1 + 0.1 * Double(omen))).rounded())
    }

    public var score: Int {
        if daily != nil { return rankScore }
        return stats.damage / 10 + 50 * stats.bossesWon + 15 * stats.elitesWon + 5 * stats.battlesWon + (won ? 500 : 0) + omen * 40
    }

    /// The score of a ranked run (daily, weekly): what goes on the board (1.0.2). Everyone plays the same hero, map,
    /// omen and start, so it counts how far the run got and how cleanly, never raw damage (act 3 damage is ×100 and
    /// would drown everything else). How far: bosses, elites, fights, the win. How cleanly, for a win only: health
    /// left and few turns. Combos break ties among runs that fell at the same place.
    public var rankScore: Int {
        var s = 1000 * stats.bossesWon + 150 * stats.elitesWon + 40 * stats.battlesWon + 3 * min(stats.combos, 200)
        if won { s += 3000 + 5 * max(0, finalHP) + max(0, 2000 - 10 * stats.turns) }
        return s
    }
}

public struct Profile: Codable, Equatable {
    /// Save format version (see `SaveSchema`). Decoding fills missing fields with defaults (SaveCompat.swift).
    public var schemaVersion = SaveSchema.current
    public var stardust = 0
    public var talents: Set<String> = []
    public var unlockedHeroes: Set<HeroID> = [.knight]
    public var lastHero: HeroID = .knight
    /// Highest omen beaten per hero; the next one unlocks.
    public var omenBeaten: [HeroID: Int] = [:]
    public var milestones: Set<Milestone> = []
    public var codexSymbols: Set<String> = []
    public var codexEnemies: Set<String> = []
    public var codexArcana: Set<ArcanaID> = []
    public var runs = 0
    public var wins = 0
    public var totalKills = 0
    public var totalUltimates = 0
    public var winsByHero: Set<HeroID> = []
    public var dailyBest: [String: Int] = [:]
    public var bestScore = 0
    public init() {}

    /// Stardust ever spent on stars (the sum of the costs of every lit star).
    public var stardustSpent: Int {
        HeroID.allCases.reduce(0) { sum, h in sum + Constellation.talents(for: h).filter { talents.contains($0.id) }.reduce(0) { $0 + $1.cost } }
    }

    /// Two copies of one player's profile (this device and iCloud) joined into one. Nothing is ever lost: sets are
    /// united, counters and records take the larger value. Stardust is the tricky part: taking the larger purse
    /// would refund every star lit on the other device, so the purse is «the most ever earned on either copy,
    /// minus what the united stars cost», never below zero. The result is the same whichever copy is `self`.
    public func merged(with o: Profile) -> Profile {
        var m = self
        m.schemaVersion = max(schemaVersion, o.schemaVersion)
        m.talents = talents.union(o.talents)
        m.unlockedHeroes = unlockedHeroes.union(o.unlockedHeroes)
        m.milestones = milestones.union(o.milestones)
        m.codexSymbols = codexSymbols.union(o.codexSymbols)
        m.codexEnemies = codexEnemies.union(o.codexEnemies)
        m.codexArcana = codexArcana.union(o.codexArcana)
        m.winsByHero = winsByHero.union(o.winsByHero)
        m.omenBeaten = omenBeaten.merging(o.omenBeaten) { max($0, $1) }
        m.dailyBest = dailyBest.merging(o.dailyBest) { max($0, $1) }
        m.runs = max(runs, o.runs); m.wins = max(wins, o.wins)
        m.totalKills = max(totalKills, o.totalKills); m.totalUltimates = max(totalUltimates, o.totalUltimates)
        m.bestScore = max(bestScore, o.bestScore)
        // The copy that has played more runs names the last hero (a tie keeps the smaller raw id, so order does not matter).
        if o.runs > runs || (o.runs == runs && o.lastHero.rawValue < lastHero.rawValue) { m.lastHero = o.lastHero }
        let earned = max(stardust + stardustSpent, o.stardust + o.stardustSpent)
        m.stardust = max(0, earned - m.stardustSpent)
        return m
    }

    /// True until the first finished run is recorded: the app starts that run with `RunState(…, firstRun: true)`,
    /// which shortens its opening fight (`Balance.firstFightHP`).
    public var isFirstRun: Bool { runs == 0 }

    public func maxOmen(for hero: HeroID) -> Int { min(20, (omenBeaten[hero] ?? -1) + 1) }

    public func runBonus(for hero: HeroID) -> RunStartBonus {
        var b = RunStartBonus()
        for t in Constellation.talents(for: hero) where talents.contains(t.id) {
            b.maxHP += t.bonus.maxHP; b.gold += t.bonus.gold; b.fate += t.bonus.fate
            b.extraSymbols += t.bonus.extraSymbols; b.arcana += t.bonus.arcana
            if let a = t.bonus.ally { b.ally = a }
            b.shopDiscount += t.bonus.shopDiscount; b.restHealBonus += t.bonus.restHealBonus
            b.removeStarting += t.bonus.removeStarting
            b.allyLevel += t.bonus.allyLevel
        }
        b.unlockedArcana = ArcanaID.unlocked(by: milestones)
        return b
    }

    @discardableResult
    public mutating func buy(talent id: String, hero: HeroID) -> Bool {
        guard let t = Constellation.talents(for: hero).first(where: { $0.id == id }), !talents.contains(id),
              stardust >= t.cost, t.requires.map { talents.contains($0) } ?? true else { return false }
        stardust -= t.cost
        talents.insert(id)
        return true
    }

    /// Runs needed to unlock each hero (or the boss / win condition in `record`). The hero select hint reads these.
    public static let unlockRuns: [HeroID: Int] = [.witch: 2, .rogue: 4, .necromancer: 6, .alchemist: 8]

    /// True once today's daily has a recorded score: only the first attempt of a day is scored.
    public func dailyPlayed(_ key: String) -> Bool { dailyBest[key] != nil }

    /// Record a finished run. Returns what was newly earned so the UI can celebrate each one.
    /// An abandoned run still gives stardust for what was reached, but does not count as a played run
    /// (so abandoning cannot farm hero unlocks or run-count milestones).
    public mutating func record(_ s: RunSummary, arcanaSeen: [ArcanaID] = [], abandoned: Bool = false) -> (stardust: Int, milestones: [Milestone], heroes: [HeroID]) {
        if !abandoned { runs += 1 }
        if s.won {
            wins += 1; winsByHero.insert(s.hero)
            // A daily or weekly win is played at an omen the game chose (up to 9): it does not open the hero's next
            // rung, or hero select would offer omen 10 to someone who never climbed there (R13).
            if s.daily == nil { omenBeaten[s.hero] = max(omenBeaten[s.hero] ?? -1, s.omen) }
        }
        totalKills += s.stats.kills
        totalUltimates += s.stats.ultimates
        codexSymbols.formUnion(s.stats.symbolsOwned)
        codexEnemies.formUnion(s.stats.enemiesMet)
        codexArcana.formUnion(arcanaSeen)
        // A ranked run is scored on its own scale (rankScore): it never moves the best score of normal runs.
        if s.daily == nil { bestScore = max(bestScore, s.score) }
        // One scored attempt per day: later attempts on the same day are played but not recorded.
        if let d = s.daily {
            // A day's run is scored once; a weekly trial («2026-W52») keeps the best of every attempt.
            // A weekly attempt that was given up is not a result (R14: it showed a best the table never got and
            // earned the weekly medal for nothing). A day's one attempt is spent even when given up.
            if d.contains("-W") { if !abandoned { dailyBest[d] = max(dailyBest[d] ?? 0, s.score) } }
            else if dailyBest[d] == nil { dailyBest[d] = s.score }
        }

        var newM: [Milestone] = []
        func check(_ m: Milestone, _ ok: Bool) { if ok && !milestones.contains(m) { milestones.insert(m); newM.append(m) } }
        check(.fool, true)
        check(.magician, s.stats.combos >= 30)
        check(.highPriestess, s.stats.evolutions >= 1)
        check(.empress, codexSymbols.count >= 25)
        check(.emperor, s.stats.elitesWon >= 3)
        check(.hierophant, s.stats.bossesWon >= 1)
        check(.lovers, s.allies >= 3)
        check(.chariot, s.stats.oneTurnWins >= 1)
        check(.strength, s.stats.biggestHit >= 20000)
        check(.hermit, s.stats.nodesVisited >= 20)
        check(.wheel, runs >= 10)
        check(.justice, s.stats.cursesRemoved >= 3)
        check(.hangedMan, !s.won && s.act == 3)
        check(.death, totalKills >= 300)
        check(.temperance, s.won && s.finalHP <= 10)
        check(.devil, codexEnemies.count >= 20)
        check(.tower, totalUltimates >= 25)
        check(.star, s.stats.combos >= 80)
        check(.moon, s.stats.bossesWon >= 2)
        check(.sun, s.won)
        check(.judgement, s.won && s.omen >= 10)
        check(.world, winsByHero.count >= HeroID.allCases.count)

        var newH: [HeroID] = []
        func unlock(_ h: HeroID, _ ok: Bool) { if ok && !unlockedHeroes.contains(h) { unlockedHeroes.insert(h); newH.append(h) } }
        func need(_ h: HeroID) -> Int { Self.unlockRuns[h] ?? Int.max }
        unlock(.witch, s.stats.bossesWon >= 1 || runs >= need(.witch))
        unlock(.rogue, s.stats.bossesWon >= 2 || runs >= need(.rogue))
        unlock(.necromancer, wins >= 1 || runs >= need(.necromancer))
        unlock(.alchemist, wins >= 2 || runs >= need(.alchemist))

        let earned = s.stardust + newM.reduce(0) { $0 + $1.reward }
        stardust += earned
        return (earned, newM, newH)
    }
}

/// Daily run: same seed, hero and omen for everyone that day.
public struct DailyRun: Codable, Equatable {
    public var key: String
    public var seed: UInt64
    public var hero: HeroID
    public var omen: Int

    public init(year: Int, month: Int, day: Int) {
        func pad(_ v: Int) -> String { v < 10 ? "0\(v)" : "\(v)" }
        key = "\(year)-\(pad(month))-\(pad(day))"
        seed = SeededRNG.dailySeed(year: year, month: month, day: day)
        var r = SeededRNG(seed: seed)
        // Knight or witch only (1.0.2, R14): the day's table is shared, so the day's hero must be one every player
        // has. A paid hero used to be swapped for free players, who then posted to the same table.
        // R16: the heroes take turns by the calendar (the even draw ran in streaks: the witch five days in a row,
        // then the knight nine). The roll is still made, so the rest of the day's sequence keeps its place.
        // Changed before the first public build with boards, so no live day moves.
        _ = r.int(HeroID.allCases.count * 2)
        let a = (14 - month) / 12, yy = year + 4800 - a, mm = month + 12 * a - 3
        let dayNumber = day + (153 * mm + 2) / 5 + 365 * yy + yy / 4 - yy / 100 + yy / 400   // days on the civil calendar
        hero = dayNumber % 2 == 0 ? .knight : .witch
        omen = 2 + r.int(5)
        // R15: the same five rules as the weekly. Cursed Riches (act 1 cleared in 16–29% of runs) and the Arsenal cost
        // the day's only scored attempt; changed before the first public build with boards, so no live day moves.
        let rules = DailyRule.allCases.filter { $0 != .cursedRiches && $0 != .arsenal }
        rule = rules[r.int(rules.count)]
    }
    public var rule: DailyRule = .goldenDay
    /// A weekly trial plays with two rules at once; nil on a daily run.
    public var rule2: DailyRule?
    public var isWeekly: Bool { rule2 != nil }

    /// Weekly trial: one run for every player for a whole ISO week, at a higher omen and with two rules at once.
    /// Every attempt counts and the week's best score is kept (`Profile.dailyBest` under the week's key).
    public init(weekYear: Int, week: Int) {
        key = "\(weekYear)-W\(week < 10 ? "0" : "")\(week)"
        seed = SeededRNG.dailySeed(year: weekYear, month: 13, day: week) ^ 0x5745_454B   // never a day's seed
        var r = SeededRNG(seed: seed)
        // Knight or witch only: the heroes every player has, so the week's hero really is the same for everyone
        // (a paid hero was swapped for free players, R13). The roll keeps its place in the sequence.
        _ = r.int(HeroID.allCases.count * 2)
        hero = (weekYear + week) % 2 == 0 ? .knight : .witch   // R16: taking turns week by week (the draw gave the knight 17 weeks of 26)
        // 1.0.2: omen 5–7 (was 7–9). With the equal start (three stars for everyone) the bots give, over 26 weeks:
        // regular player clears act 1 in 70% of attempts and wins 29% (at 7–9: 60% and 15%), novice 38% and 3%,
        // expert 96% and 54% (weekly.txt, a0b7274).
        omen = 5 + r.int(3)
        // Cursed Riches at omen 7–9 with a second rule on top left the witch 1 act-1 clear in 9 (R13 design panel).
        // The Arsenal is out as well (R14): its three daggers dilute the bag, and at omen 6 it won 9% of runs where
        // the other rules won 18–48%.
        let rules = DailyRule.allCases.filter { $0 != .cursedRiches && $0 != .arsenal }
        let first = r.int(rules.count)
        rule = rules[first]
        rule2 = rules[(first + 1 + r.int(rules.count - 1)) % rules.count]
    }
    /// The start bonus of a ranked run (daily or weekly): the SAME for every player. The player's own stars do not
    /// count here (1.0.2, meeting-103: a board on personal stars would rank hours and purchases, not play). Everyone
    /// gets the hero's first three stars (the ones a free player can light), every achievement arcana in the pool,
    /// and the rules of the day. `hero`: the hero actually played (a daily swaps a hero the player does not own).
    public func bonus(for played: HeroID? = nil) -> RunStartBonus {
        var preset = Profile()
        let stars = Constellation.talents(for: played ?? hero).prefix(TrialRules.stars)
        preset.talents = Set(stars.map(\.id))
        preset.milestones = Set(Milestone.allCases)
        var b = preset.runBonus(for: played ?? hero)
        rule.apply(to: &b)
        rule2?.apply(to: &b)
        return b
    }
}

/// The rule of the day: every daily run is played with one twist, the same for every player.
public enum DailyRule: String, Codable, CaseIterable {
    case goldenDay, glassCannon, luckyDay, arsenal, starfall, cursedRiches, pilgrim

    public func apply(to b: inout RunStartBonus) {
        func card(_ a: ArcanaID) { if !b.arcana.contains(a) { b.arcana.append(a) } }
        switch self {
        case .goldenDay: b.gold += 150
        case .glassCannon: card(.devil); b.maxHP -= 10
        case .luckyDay: card(.moon); card(.wheel)
        case .arsenal: b.extraSymbols += ["dagger", "dagger", "dagger"]
        case .starfall: card(.star); b.fate += 50
        case .cursedRiches: b.extraSymbols += ["curse_chain", "curse_eye"]; b.gold += 220
        case .pilgrim: card(.hierophant); card(.temperance); b.maxHP += 15
        }
    }
}
