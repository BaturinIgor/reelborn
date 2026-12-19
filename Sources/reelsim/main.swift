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
for id in ["goblin", "elite_ogre", "boss_bone_oracle"] {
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
