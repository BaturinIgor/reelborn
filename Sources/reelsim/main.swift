import ReelbornCore
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

extension String {
    func padding(_ n: Int) -> String { count >= n ? self : self + String(repeating: " ", count: n - count) }
}

// Balance and run-length report. Usage: reelsim [runsPerHero]
let runs = CommandLine.arguments.count > 1 ? Int(CommandLine.arguments[1]) ?? 200 : 200

// Hero mode: reelsim 150 heroes → win% per hero for several max-HP offsets at omen 0.
if CommandLine.arguments.count > 2, CommandLine.arguments[2] == "heroes" {
    print("hero         " + [-15, -10, -5, 0, 5, 10, 15].map { "\($0)".padding(6) }.joined())
    for hero in HeroID.allCases {
        var line = hero.rawValue.padding(13)
        for off in [-15, -10, -5, 0, 5, 10, 15] {
            Heroes.hpOffset = [hero: off]
            var wins = 0
            for i in 0..<runs {
                var run = RunState(hero: hero, seed: UInt64(i * 7919 + 17), omen: 0)
                var rng = SeededRNG(seed: UInt64(i * 31 + 5))
                Bot(skill: 0.8).playRun(&run, rng: &rng)
                if run.screen == .victory { wins += 1 }
            }
            line += "\(wins * 100 / runs)%".padding(6)
        }
        print(line)
    }
    Heroes.hpOffset = [:]
    exit(0)
}

// Mass mode: reelsim <runsPerConfig> mass <shard> <shards> → CSV lines for the 200k-run check.
// Config = hero × omen {0,5,10,15,20} × meta {none, full constellation}. Each shard plays its slice of seeds.
if CommandLine.arguments.count > 4, CommandLine.arguments[2] == "mass" {
    let shard = Int(CommandLine.arguments[3]) ?? 0, shards = max(1, Int(CommandLine.arguments[4]) ?? 1)
    var full = Profile(); full.stardust = 1_000_000
    for h in HeroID.allCases { for t in Constellation.talents(for: h) { _ = full.buy(talent: t.id, hero: h) } }
    for hero in HeroID.allCases { for omen in [0, 5, 10, 15, 20] { for meta in [0, 1] {
        var wins = 0, d1 = 0, d2 = 0, d3 = 0, stuck = 0, turns = 0, gold = 0, maxHit = 0, dust = 0, n = 0
        var battleTurnsMax = 0, curses = 0
        var i = shard
        while i < runs {
            let bonus = meta == 1 ? full.runBonus(for: hero) : RunStartBonus()
            var run = RunState(hero: hero, seed: UInt64(i) &* 2_654_435_761 &+ UInt64(omen * 7 + meta), omen: omen, bonus: bonus)
            var rng = SeededRNG(seed: UInt64(i) &* 40_503 &+ 11)
            Bot(skill: 0.8).playRun(&run, rng: &rng)
            n += 1; turns += run.stats.turns; gold += run.stats.goldEarned; maxHit = max(maxHit, run.stats.biggestHit)
            dust += RunSummary(run: run).stardust
            battleTurnsMax = max(battleTurnsMax, run.stats.turns / max(1, run.stats.battlesWon + 1))
            curses += run.bag.filter { Catalog.symbol($0.defID).isCurse }.count
            switch run.screen {
            case .victory: wins += 1
            case .defeat: if run.act == 1 { d1 += 1 } else if run.act == 2 { d2 += 1 } else { d3 += 1 }
            default: stuck += 1
            }
            i += shards
        }
        print("\(hero.rawValue),\(omen),\(meta),\(n),\(wins),\(d1),\(d2),\(d3),\(stuck),\(turns),\(gold),\(maxHit),\(dust),\(battleTurnsMax),\(curses)")
    } } }
    exit(0)
}

// Stuck mode: reelsim 2000 stuck → print the state of runs the bot could not finish (first 25).
if CommandLine.arguments.count > 2, CommandLine.arguments[2] == "stuck" {
    var shown = 0, count = 0
    for hero in HeroID.allCases { for omen in [0, 5, 10, 15, 20] {
        for i in 0..<runs where shown < 25 {
            var run = RunState(hero: hero, seed: UInt64(i) &* 2_654_435_761 &+ UInt64(omen * 7), omen: omen)
            var rng = SeededRNG(seed: UInt64(i) &* 40_503 &+ 11)
            Bot(skill: 0.8).playRun(&run, rng: &rng)
            if run.screen != .victory && run.screen != .defeat {
                count += 1; shown += 1
                print("STUCK \(hero.rawValue) omen \(omen) seed \(i): screen \(run.screen) act \(run.act) floor \(run.currentFloor) hp \(run.hp)/\(run.maxHP) gold \(run.gold) nodes \(run.availableNodes.count) bag \(run.bag.count) allies \(run.allies.count) promo \(String(describing: run.promotion)) battlePhase \(String(describing: run.battle?.phase)) reward \(run.reward != nil)")
            }
        }
    } }
    print("stuck total (shown up to 25): \(count)")
    exit(0)
}

// Tune mode: reelsim 120 tune → win% per hero, omen 0/5/10/15/20, without and with a full constellation.
if CommandLine.arguments.count > 2, CommandLine.arguments[2] == "tune" {
    var full = Profile(); full.stardust = 1_000_000
    for h in HeroID.allCases { for t in Constellation.talents(for: h) { _ = full.buy(talent: t.id, hero: h) } }
    print("meta  omen  " + HeroID.allCases.map { $0.rawValue.padding(13) }.joined() + "avgTurns")
    for meta in [0, 1] { for omen in [0, 5, 10, 15, 20] {
        var line = (meta == 1 ? "full" : "none").padding(6) + "\(omen)".padding(6)
        var turns = 0, total = 0
        for hero in HeroID.allCases {
            var wins = 0
            for i in 0..<runs {
                let bonus = meta == 1 ? full.runBonus(for: hero) : RunStartBonus()
                var run = RunState(hero: hero, seed: UInt64(i * 7919 + omen * 104_729 + 17), omen: omen, bonus: bonus)
                var rng = SeededRNG(seed: UInt64(i * 31 + 5))
                Bot(skill: 0.8).playRun(&run, rng: &rng)
                if run.screen == .victory { wins += 1 }
                turns += run.stats.turns; total += 1
            }
            line += "\(wins * 100 / runs)%".padding(13)
        }
        print(line + "\(turns / max(1, total))")
    } }
    exit(0)
}

// Sweep mode: reelsim 120 sweep  → tries several enemy HP/damage scales at omen 0 and 10.
if CommandLine.arguments.count > 2, CommandLine.arguments[2] == "sweep" {
    print("hpScale dmgScale omen  win%  diedAct1  diedAct2  turns/run  bossTurns")
    let configs: [([Double], [Double])] = [
        ([3.8, 3.1, 3.2], [0.9, 0.75, 0.9]), ([3.8, 3.0, 3.4], [0.9, 0.7, 0.95]), ([4.2, 3.3, 3.4], [0.85, 0.72, 0.9])]
    for (hp, dmg) in configs {
        Balance.enemyHP = hp; Balance.enemyDamage = dmg
        for omen in [0, 10] {
            var wins = 0, d1 = 0, d2 = 0, turns = 0, total = 0
            for hero in HeroID.allCases { for i in 0..<runs {
                var run = RunState(hero: hero, seed: UInt64(i * 7919 + omen * 104_729 + 17), omen: omen)
                var rng = SeededRNG(seed: UInt64(i * 31 + 5))
                Bot(skill: 0.8).playRun(&run, rng: &rng)
                total += 1; turns += run.stats.turns
                if run.screen == .victory { wins += 1 } else if run.act == 1 { d1 += 1 } else if run.act == 2 { d2 += 1 }
            } }
            print("\(hp)     \(dmg)      \(omen)    \(wins * 100 / total)%   \(d1 * 100 / total)%       \(d2 * 100 / total)%       \(turns / total)")
        }
    }
    exit(0)
}
// Tiers mode: reelsim 200 tiers [runsPerLife] → four kinds of player (novice, regular, strong, expert) living through
// their first runs, with the stars their own stardust buys. First the free trial (act 1, two heroes, three stars),
// then the full game. Read with tools/sim/README.md.
// Weekly mode: reelsim 60 weekly → how each kind of player does in the Weekly Trial with the equal start,
// at the week's own omen and a few lower ones. 26 weeks of 2027, `runs` players per week.
if CommandLine.arguments.count > 2, CommandLine.arguments[2] == "weekly" {
    print("WEEKLY TRIAL, equal start (first \(TrialRules.stars) stars for everyone): 26 weeks, \(runs) players per week")
    print("tier     omen      act1   act2   won")
    for tier in BotTier.allCases {
        for off in [0, -2, -4, -6] {
            var a1 = 0, a2 = 0, won = 0, n = 0
            for week in 1...26 {
                let d = DailyRun(weekYear: 2027, week: week)
                for p in 0..<runs {
                    var run = RunState(hero: d.hero, seed: d.seed, omen: max(0, d.omen + off), bonus: d.bonus())
                    var rng = SeededRNG(seed: UInt64(week) &* 40_503 &+ UInt64(p) &* 31 &+ 5)
                    var log = BotRunLog()
                    Bot(tier: tier).playRun(&run, rng: &rng, stopAtAct: 4, log: &log)
                    n += 1
                    let w = run.screen == .victory
                    if w || run.act >= 2 { a1 += 1 }
                    if w || run.act >= 3 { a2 += 1 }
                    if w { won += 1 }
                }
            }
            print([tier.rawValue.padding(8), "week\(off == 0 ? "" : "\(off)")".padding(9), "\(a1 * 100 / n)%".padding(6), "\(a2 * 100 / n)%".padding(6), "\(won * 100 / n)%"].joined(separator: " "))
        }
    }
    exit(0)
}

if CommandLine.arguments.count > 2, CommandLine.arguments[2] == "tiers" {
    let lifeRuns = max(1, CommandLine.arguments.count > 3 ? Int(CommandLine.arguments[3]) ?? 6 : 6)
    func share(_ a: Int, _ b: Int) -> String { b == 0 ? "-" : "\(a * 100 / b)%" }
    func tenth(_ a: Int, _ b: Int) -> String { b == 0 ? "-" : "\(a * 10 / b / 10).\(a * 10 / b % 10)" }
    func top(_ d: [String: Int], _ n: Int) -> String {
        let s = d.sorted { $0.value > $1.value || ($0.value == $1.value && $0.key < $1.key) }.prefix(n)
        return s.isEmpty ? "-" : s.map { "\($0.key) ×\($0.value)" }.joined(separator: ", ")
    }
    print("TRIAL (act 1 only, \(TrialRules.stars) stars per hero): \(runs) players per tier and hero, \(lifeRuns) runs each")
    print("clear = cleared act 1 in this run; byNow = cleared it in this run or an earlier one (reached the paywall)")
    print("tier     hero    run  clear  byNow  stars  turns/fight  enraged  died at node         killed by")
    var goal: [String] = []
    for tier in BotTier.allCases { for hero in TrialRules.heroes {
        var lives: [[BotLifeRun]] = []
        for p in 0..<runs { lives.append(BotLife.play(tier: tier, hero: hero, runs: lifeRuns, seed: UInt64(p + 1), trial: true)) }
        for k in 0..<lifeRuns {
            var clear = 0, byNow = 0, stars = 0, turns = 0, fights = 0, enraged = 0
            var nodes: [String: Int] = [:], killers: [String: Int] = [:]
            for life in lives where life.count > k {
                let r = life[k]
                if r.clearedAct1 { clear += 1 }
                if life.prefix(k + 1).contains(where: { $0.clearedAct1 }) { byNow += 1 }
                stars += r.stars; turns += r.turns; fights += r.fights; enraged += r.enragedFights
                if r.deathAct > 0 {
                    nodes["node \(r.deathNode)", default: 0] += 1
                    killers[r.killer, default: 0] += 1
                }
            }
            let row = [tier.rawValue.padding(8), hero.rawValue.padding(7), "\(k + 1)".padding(4), share(clear, runs).padding(6),
                       share(byNow, runs).padding(6), tenth(stars, runs).padding(6), tenth(turns, fights).padding(12),
                       share(enraged, fights).padding(8), top(nodes, 2).padding(20), top(killers, 3)]
            print(row.joined(separator: " "))
            if k == 2 || (lifeRuns < 3 && k == lifeRuns - 1) { goal.append("\(tier.rawValue) \(hero.rawValue) \(share(byNow, runs))") }
        }
        print("")
    } }
    print("PAYWALL REACHED WITHIN 3 RUNS (target for the regular player: 70% or more): " + goal.joined(separator: " | "))

    // Hero HP sweep for the two trial heroes: how the paywall share moves with the hero's max HP (offset from today's value).
    print("\nTRIAL HP SWEEP: \(runs) players, 3 runs each. clear1 = cleared act 1 in the first run; by3 = within three runs")
    print("tier     hero    hpOffset  clear1  by3")
    for tier in [BotTier.novice, .regular] { for hero in TrialRules.heroes { for off in [-8, -4, 0, 4, 8] {
        Heroes.hpOffset = [hero: off]
        var c1 = 0, b3 = 0
        for p in 0..<runs {
            let life = BotLife.play(tier: tier, hero: hero, runs: 3, seed: UInt64(p + 1), trial: true)
            if life.first?.clearedAct1 == true { c1 += 1 }
            if life.contains(where: { $0.clearedAct1 }) { b3 += 1 }
        }
        print([tier.rawValue.padding(8), hero.rawValue.padding(7), "\(off)".padding(9), share(c1, runs).padding(7), share(b3, runs)].joined(separator: " "))
    } } }
    Heroes.hpOffset = [:]

    let players = max(20, runs / 2), fullRuns = lifeRuns + 4
    print("\nFULL GAME (every star can be bought): \(players) players per tier and hero, \(fullRuns) runs each")
    print("tier     hero         run  win   act1  died1 died2 died3  stars  dust/run  min/run")
    for tier in BotTier.allCases { for hero in HeroID.allCases {
        var lives: [[BotLifeRun]] = []
        for p in 0..<players { lives.append(BotLife.play(tier: tier, hero: hero, runs: fullRuns, seed: UInt64(p + 1), trial: false)) }
        for k in 0..<fullRuns {
            var wins = 0, act1 = 0, died = [0, 0, 0, 0], stars = 0, dust = 0, seconds = 0
            for life in lives where life.count > k {
                let r = life[k]
                if r.won { wins += 1 }
                if r.clearedAct1 { act1 += 1 }
                if r.deathAct > 0 { died[min(3, r.deathAct)] += 1 }
                stars += r.stars; dust += r.stardust
                seconds += r.turns * 10 + r.nodes * 22
            }
            let row = [tier.rawValue.padding(8), hero.rawValue.padding(12), "\(k + 1)".padding(4), share(wins, players).padding(5),
                       share(act1, players).padding(5), share(died[1], players).padding(5), share(died[2], players).padding(5),
                       share(died[3], players).padding(6), tenth(stars, players).padding(6), "\(dust / max(1, players))".padding(9),
                       "\(seconds / 60 / max(1, players))"]
            print(row.joined(separator: " "))
        }
        print("")
    } }

    // The same lives when the player always takes the highest omen open to the hero (R12: at omen 0 a witch with
    // stars wins 9 runs in 10; the omens are the game's answer, but only if players climb them).
    print("\nFULL GAME, CLIMBING OMENS (highest open omen every run): \(players) players per tier and hero, \(fullRuns) runs each")
    print("tier     hero         run  win   act1  omen  stars  dust/run")
    for tier in [BotTier.regular, .strong, .expert] { for hero in HeroID.allCases {
        var lives: [[BotLifeRun]] = []
        for p in 0..<players { lives.append(BotLife.play(tier: tier, hero: hero, runs: fullRuns, seed: UInt64(p + 1), trial: false, climbOmens: true)) }
        for k in 0..<fullRuns {
            var wins = 0, act1 = 0, omen = 0, stars = 0, dust = 0
            for life in lives where life.count > k {
                let r = life[k]
                if r.won { wins += 1 }
                if r.clearedAct1 { act1 += 1 }
                omen += r.omen; stars += r.stars; dust += r.stardust
            }
            let row = [tier.rawValue.padding(8), hero.rawValue.padding(12), "\(k + 1)".padding(4), share(wins, players).padding(5),
                       share(act1, players).padding(5), tenth(omen, players).padding(5), tenth(stars, players).padding(6),
                       "\(dust / max(1, players))"]
            print(row.joined(separator: " "))
        }
        print("")
    } }
    exit(0)
}

// Time model for a human: each turn (spin, hold, nudge, watch the combo) and each non-battle screen.
let secondsPerTurn = 10.0
let secondsPerNode = 22.0

func pct(_ a: Int, _ b: Int) -> String { b == 0 ? "-" : "\(Int((Double(a) * 100 / Double(b)).rounded()))%" }

print("Reelborn balance sim, \(runs) runs per hero and omen\n")
print("hero         omen  win   act1  act2  act3  floors  battles  turns  min/run  min/win  ult/run  evo/run  bestHit")
for omen in [0, 5, 10] {
    for hero in HeroID.allCases {
        var wins = 0, died = [0, 0, 0, 0], floors = 0, battles = 0, turns = 0, ults = 0, evos = 0, best = 0
        var winMinutes = 0.0, allMinutes = 0.0
        for i in 0..<runs {
            var run = RunState(hero: hero, seed: UInt64(i * 7919 + omen * 104_729 + 17), omen: omen)
            var rng = SeededRNG(seed: UInt64(i * 31 + 5))
            Bot(skill: 0.8).playRun(&run, rng: &rng)
            let minutes = (Double(run.stats.turns) * secondsPerTurn + Double(run.stats.nodesVisited) * secondsPerNode) / 60
            allMinutes += minutes
            if run.screen == .victory { wins += 1; winMinutes += minutes } else { died[min(3, run.act)] += 1 }
            floors += run.stats.nodesVisited; battles += run.stats.battlesWon; turns += run.stats.turns
            ults += run.stats.ultimates; evos += run.stats.evolutions; best = max(best, run.stats.biggestHit)
        }
        func f(_ v: Double) -> String { let s = String(Int(v.rounded())); return s }
        let row = [hero.rawValue.padding(12), "\(omen)".padding(5), pct(wins, runs).padding(5),
                   pct(died[1], runs).padding(5), pct(died[2], runs).padding(5), pct(died[3], runs).padding(5),
                   f(Double(floors) / Double(runs)).padding(7), f(Double(battles) / Double(runs)).padding(8),
                   f(Double(turns) / Double(runs)).padding(6), f(allMinutes / Double(runs)).padding(8),
                   (wins == 0 ? "-" : f(winMinutes / Double(wins))).padding(8),
                   f(Double(ults) / Double(runs)).padding(8), f(Double(evos) / Double(runs)).padding(8), "\(best)"]
        print(row.joined(separator: " "))
    }
    print("")
}

// Single battles: how long act bosses take for a fresh-ish deck.
print("Battle length check (fresh knight deck, 5x3):")
for id in ["goblin", "elite_ogre", "boss_bone_oracle", "boss_grave_bellringer"] {
    var turns = 0, won = 0
    for i in 0..<runs {
        let run = RunState(hero: .knight, seed: UInt64(i + 1))
        var b = Battle(hero: .knight, bag: run.bag, encounter: Encounter(enemies: [id], tier: id.hasPrefix("boss") ? .boss : (id.hasPrefix("elite") ? .elite : .normal), act: 1, easy: false),
                       hp: run.hp, maxHP: run.maxHP, fate: 0, cols: 5, rows: 3, arcana: [], allies: [], omen: OmenModifiers(), rng: SeededRNG(seed: UInt64(i + 99)))
        var rng = SeededRNG(seed: UInt64(i))
        Bot().playBattle(&b, rng: &rng)
        turns += b.turn; if b.phase == .won { won += 1 }
    }
    print("  \(id.padding(18)) win \(pct(won, runs))  avg turns \(Double(turns) / Double(runs))")
}
