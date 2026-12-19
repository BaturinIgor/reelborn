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
    public static let costs = [40, 55, 70, 90, 115, 145, 180, 215, 255, 300, 345, 395, 450, 510, 590]
    public static func isMajor(_ n: Int) -> Bool { n % 5 == 0 }

    /// How much a star is worth, in "max HP" points, normalised by the hero's own multipliers,
    /// so a unit test can hold the promise that every star beats the one before it.
    public static func value(_ b: RunStartBonus, hero: HeroID) -> Double {
        let k = multipliers(hero)
        return Double(b.maxHP) / k.hp + Double(b.gold) * 0.25 / k.gold + Double(b.fate) * 0.2 / k.fate
            + Double(b.extraSymbols.count) * 5 + b.shopDiscount * 120 + Double(b.removeStarting) * 6
            + Double(b.restHealBonus) * 0.8 / k.rest + (b.ally != nil ? 16 : 0) + Double(b.allyLevel) * 16
            + Double(b.arcana.count) * 16 + (b.extraSymbols.contains { $0.hasPrefix("summon_") } ? 5 : 0)
    }

    static func multipliers(_ hero: HeroID) -> (hp: Double, gold: Double, fate: Double, rest: Double) {
        let h = hero.rawValue
        return (["knight": 1.3, "witch": 1.0, "rogue": 1.6, "necromancer": 1.0, "alchemist": 0.5][h]!,
                ["knight": 1.0, "witch": 1.0, "rogue": 1.5, "necromancer": 1.0, "alchemist": 1.1][h]!,
                ["knight": 1.0, "witch": 1.5, "rogue": 1.1, "necromancer": 1.2, "alchemist": 1.0][h]!,
                hero == .alchemist ? 1.2 : 1.0)
    }

    public static func talents(for hero: HeroID) -> [Talent] {
        let h = hero.rawValue
        func t(_ n: Int, _ b: (inout RunStartBonus) -> Void) -> Talent {
            var bonus = RunStartBonus(); b(&bonus)
            return Talent(id: "\(h)_\(n)", cost: costs[n - 1], requires: n == 1 ? nil : "\(h)_\(n - 1)", bonus: bonus, art: "talent_k_\(((n - 1) % 8) + 1)")
        }
        let sig: String = ["knight": "longsword", "witch": "candle", "rogue": "horseshoe", "necromancer": "skull", "alchemist": "emerald"][h]!
        let ally: AllyID = ["knight": .swordsman, "witch": .battlemage, "rogue": .archer, "necromancer": .hound, "alchemist": .golem][h]!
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
        stats.damage / 10 + 50 * stats.bossesWon + 15 * stats.elitesWon + 5 * stats.battlesWon + (won ? 500 : 0) + omen * 40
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
        if s.won { wins += 1; winsByHero.insert(s.hero); omenBeaten[s.hero] = max(omenBeaten[s.hero] ?? -1, s.omen) }
        totalKills += s.stats.kills
        totalUltimates += s.stats.ultimates
        codexSymbols.formUnion(s.stats.symbolsOwned)
        codexEnemies.formUnion(s.stats.enemiesMet)
        codexArcana.formUnion(arcanaSeen)
        bestScore = max(bestScore, s.score)
        // One scored attempt per day: later attempts on the same day are played but not recorded.
        if let d = s.daily, dailyBest[d] == nil { dailyBest[d] = s.score }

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
        hero = HeroID.allCases[r.int(HeroID.allCases.count)]
        omen = 2 + r.int(5)
        rule = DailyRule.allCases[r.int(DailyRule.allCases.count)]
    }
    public var rule: DailyRule = .goldenDay
    /// The day's hero if the player has unlocked it, else a seeded pick among their unlocked heroes.
    public func hero(among unlocked: Set<HeroID>) -> HeroID {
        if unlocked.contains(hero) { return hero }
        let pool = HeroID.allCases.filter { unlocked.contains($0) }
        guard !pool.isEmpty else { return .knight }
        return pool[Int(seed % UInt64(pool.count))]
    }

    /// The day's start bonus: the hero's constellation plus the rule of the day.
    public func bonus(from profile: Profile) -> RunStartBonus {
        var b = profile.runBonus(for: hero)
        rule.apply(to: &b)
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
