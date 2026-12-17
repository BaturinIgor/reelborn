import XCTest
@testable import ReelbornCore

final class CoreTests: XCTestCase {
    func reel(_ grid: [[String]]) -> Reel {
        // grid[row][col]
        let rows = grid.count, cols = grid[0].count
        var r = Reel(cols: cols, rows: rows)
        var id = 0
        for c in 0..<cols {
            var strip: [SymbolInstance] = []
            id += 1; strip.append(SymbolInstance(id: id, defID: "potion"))
            for row in 0..<rows { id += 1; strip.append(SymbolInstance(id: id, defID: grid[row][c])) }
            id += 1; strip.append(SymbolInstance(id: id, defID: "potion"))
            r.strips[c] = strip
            r.offsets[c] = 1
        }
        return r
    }

    func testCatalogIsConsistent() {
        XCTAssertEqual(Set(Catalog.symbols.map(\.id)).count, Catalog.symbols.count, "duplicate symbol ids")
        for d in Catalog.symbols {
            if let ev = d.evolve { XCTAssertNotNil(Catalog.byID[ev.into], "\(d.id) evolves into unknown \(ev.into)") }
            for r in d.rules { if case let .setOnReel(ids, _) = r { for i in ids { XCTAssertNotNil(Catalog.byID[i]) } } }
        }
        for h in Heroes.all { for s in h.startingBag { XCTAssertNotNil(Catalog.byID[s], "\(h.id) starts with unknown \(s)") } }
        for e in Bestiary.encounters { for id in e.enemies { XCTAssertNotNil(Bestiary.byID[id]) } }
        for e in Bestiary.enemies { for i in e.opening + e.pattern + e.phase2 where i.kind == .summon { XCTAssertNotNil(Bestiary.byID[i.summon ?? ""]) } }
        for act in 1...3 {
            XCTAssertFalse(Bestiary.encounters(act: act, tier: .normal, easy: true).isEmpty)
            XCTAssertFalse(Bestiary.encounters(act: act, tier: .elite, easy: false).isEmpty)
            XCTAssertEqual(Bestiary.encounters(act: act, tier: .boss, easy: false).count, 1)
        }
    }

    func testThreeSwordsMakeALine() {
        let r = reel([["sword", "sword", "sword", "potion", "shield"],
                      ["potion", "shield", "potion", "shield", "potion"],
                      ["shield", "potion", "shield", "potion", "shield"]])
        let res = Resolver.resolve(r)
        XCTAssertEqual(res.combos.count, 1)
        XCTAssertEqual(res.combos[0].family, "sword")
        XCTAssertEqual(res.combos[0].cells.count, 3)
        XCTAssertEqual(res.total.damage, 3 * 3 * 2, "three swords ×2")
        XCTAssertEqual(res.total.fate, 10, "a line charges fate")
    }

    func testWildExtendsLineAndFiveIsBig() {
        let r = reel([["dagger", "wild", "dagger", "dagger", "dagger"],
                      ["potion", "shield", "potion", "shield", "potion"],
                      ["shield", "potion", "shield", "potion", "shield"]])
        let res = Resolver.resolve(r)
        XCTAssertEqual(res.combos.first?.cells.count, 5)
        XCTAssertEqual(res.combos.first?.multiplier, 5)
    }

    func testCurseChainSilencesNeighboursAndKeyCleanses() {
        let silenced = reel([["sword", "sword", "potion"], ["sword", "curse_chain", "potion"], ["potion", "potion", "potion"]])
        let a = Resolver.resolve(silenced)
        XCTAssertEqual(a.silenced.count, 8)
        XCTAssertEqual(a.total.damage, 0)
        let cleansed = reel([["sword", "key", "potion"], ["sword", "curse_chain", "potion"], ["potion", "potion", "potion"]])
        let b = Resolver.resolve(cleansed)
        XCTAssertTrue(b.silenced.isEmpty)
        XCTAssertGreaterThan(b.total.damage, 0)
    }

    func testCelestialSetFires() {
        let r = reel([["moon", "potion", "sun"], ["potion", "star", "potion"], ["potion", "potion", "potion"]])
        XCTAssertTrue(Resolver.resolve(r).setsFired.contains("moon"))
    }

    func testNudgeStaysInsideStrip() {
        var r = reel([["sword", "sword", "sword"], ["shield", "shield", "shield"], ["potion", "potion", "potion"]])
        XCTAssertTrue(r.nudge(col: 0, up: true))
        XCTAssertFalse(r.nudge(col: 0, up: true))
        XCTAssertTrue(r.nudge(col: 0, up: false))
        XCTAssertTrue(r.nudge(col: 0, up: false))
        XCTAssertFalse(r.nudge(col: 0, up: false))
    }

    func testSameSeedSameRun() {
        var a = RunState(hero: .knight, seed: 42), b = RunState(hero: .knight, seed: 42)
        var ra = SeededRNG(seed: 1), rb = SeededRNG(seed: 1)
        Bot().playRun(&a, rng: &ra); Bot().playRun(&b, rng: &rb)
        XCTAssertEqual(a.stats, b.stats)
        XCTAssertEqual(a.screen, b.screen)
    }

    func testMapIsConnected() {
        var rng = SeededRNG(seed: 7)
        for act in 1...3 {
            let m = ActMap.generate(act: act, rng: &rng)
            XCTAssertEqual(m.floor(ActMap.floors).count, 1)
            XCTAssertEqual(m.floor(ActMap.floors).first?.kind, .boss)
            for n in m.nodes where n.floor < ActMap.floors { XCTAssertFalse(n.next.isEmpty, "dead end at floor \(n.floor)") }
            for n in m.nodes where n.floor > 0 { XCTAssertTrue(m.nodes.contains { $0.next.contains(n.id) }, "unreachable node") }
            XCTAssertTrue(m.floor(6).allSatisfy { $0.kind == .treasure })
            XCTAssertTrue(m.floor(ActMap.floors - 1).allSatisfy { $0.kind == .rest })
        }
    }

    func testBattleEndsAndBagLosesTemporaryCurses() {
        var run = RunState(hero: .knight, seed: 3)
        run.enter(run.availableNodes[0].id)
        XCTAssertEqual(run.screen, .battle)
        var b = run.battle!
        var rng = SeededRNG(seed: 9)
        Bot().playBattle(&b, rng: &rng)
        XCTAssertNotEqual(b.phase, .player)
        run.battle = b
        run.finishBattle()
        XCTAssertFalse(run.bag.contains { $0.temporary })
    }

    func testRunsFinishAndAreNotTrivial() {
        var wins = 0, totalTurns = 0
        for i in 0..<30 {
            var run = RunState(hero: .knight, seed: UInt64(i + 100))
            var rng = SeededRNG(seed: UInt64(i))
            Bot().playRun(&run, rng: &rng)
            XCTAssertTrue(run.screen == .victory || run.screen == .defeat, "run \(i) stuck on \(run.screen)")
            if run.screen == .victory { wins += 1 }
            totalTurns += run.stats.turns
        }
        XCTAssertLessThan(wins, 30, "a decent bot should not win every run at omen 0")
        XCTAssertGreaterThan(totalTurns / 30, 15)
    }

    func testProfileUnlocksAndTalents() {
        var p = Profile()
        var run = RunState(hero: .knight, seed: 5)
        run.stats.bossesWon = 1
        let r = p.record(RunSummary(run: run))
        XCTAssertTrue(r.heroes.contains(.witch))
        XCTAssertTrue(p.milestones.contains(.fool))
        p.stardust = 1000
        XCTAssertFalse(p.buy(talent: "knight_2", hero: .knight), "needs the first star")
        XCTAssertTrue(p.buy(talent: "knight_1", hero: .knight))
        XCTAssertEqual(p.runBonus(for: .knight).maxHP, 5)
    }

    func testDailyIsStable() {
        XCTAssertEqual(DailyRun(year: 2027, month: 1, day: 5), DailyRun(year: 2027, month: 1, day: 5))
        XCTAssertEqual(DailyRun(year: 2027, month: 1, day: 5).key, "2027-01-05")
    }
}
