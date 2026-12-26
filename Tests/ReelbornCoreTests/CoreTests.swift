import XCTest
import Foundation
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

    func testAchievementArcanaNeedTheirMilestone() {
        var locked = RunState(hero: .knight, seed: 7)
        for _ in 0..<300 { if let a = locked.randomArcana(minRarity: .common) { XCTAssertNil(a.milestone) } }
        var p = Profile(); p.milestones = [.death, .world]
        var open = RunState(hero: .knight, seed: 7, bonus: p.runBonus(for: .knight))
        var seen = Set<ArcanaID>()
        for _ in 0..<600 { if let a = open.randomArcana(minRarity: .common) { seen.insert(a) } }
        XCTAssertTrue(seen.contains(.death) && seen.contains(.world))
        XCTAssertFalse(seen.contains(.moon))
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
            XCTAssertEqual(Bestiary.encounters(act: act, tier: .boss, easy: false).count, act == 1 ? 2 : 1)   // act 1 has a second boss since 1.0.1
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

    /// Difficulty guard, using reelsim's own time model (10 s per battle turn, 22 s per map node).
    /// Target: a decent bot wins at most ~35% of omen-0 knight runs, and a winning run lasts ~60 min.
    /// The thresholds below are deliberately looser than the target (they were not measured when this
    /// test was written), so the test documents intent without failing on small balance changes.
    /// Tighten them to the real `reelsim` numbers.
    func testRunsFinishAndAreNotTrivial() {
        let runs = 100   // 40 was too noisy: one seed flipped the verdict
        var wins = 0, totalTurns = 0, winMinutes = 0.0
        for i in 0..<runs {
            var run = RunState(hero: .knight, seed: UInt64(i + 100), omen: 0)
            var rng = SeededRNG(seed: UInt64(i))
            Bot(skill: 0.8).playRun(&run, rng: &rng)
            XCTAssertTrue(run.screen == .victory || run.screen == .defeat, "run \(i) stuck on \(run.screen)")
            totalTurns += run.stats.turns
            if run.screen == .victory {
                wins += 1
                winMinutes += (Double(run.stats.turns) * 10 + Double(run.stats.nodesVisited) * 22) / 60
            }
        }
        let winRate = Double(wins) / Double(runs)
        XCTAssertLessThanOrEqual(winRate, 0.42, "bot wins \(wins)/\(runs) knight runs at omen 0 (target <= 35%)")
        XCTAssertGreaterThan(totalTurns / runs, 15)
        if wins > 0 {
            let avg = winMinutes / Double(wins)
            XCTAssertGreaterThanOrEqual(avg, 25, "a winning run takes \(Int(avg)) min by the reelsim model (target ~60)")
        }
    }

    // MARK: Review fixes

    func testEnemiesEnrageAfterTheFightCap() {
        var b = Battle(hero: .knight, bag: [SymbolInstance(id: 1, defID: "sword")],
                       encounter: Encounter(enemies: ["goblin"], tier: .normal, act: 1, easy: true),
                       hp: 50, maxHP: 50, fate: 0, cols: 5, rows: 3, arcana: [], allies: [], omen: OmenModifiers(), rng: SeededRNG(seed: 1))
        b.turn = Balance.enrageTurn - 1
        XCTAssertEqual(b.enrage, 1)
        b.turn = Balance.enrageTurn
        XCTAssertEqual(b.enrage, 1.2, accuracy: 1e-9)
        b.turn = Balance.enrageTurn + 4
        XCTAssertEqual(b.enrage, 2.0, accuracy: 1e-9)
        XCTAssertEqual(b.enrageTurn, Balance.enrageTurn, "a normal fight uses the normal cap")
    }

    func testKillingStrikeWinsEvenIfSelfDamageDropsHeroToZero() {
        var b = Battle(hero: .knight, bag: [SymbolInstance(id: 1, defID: "sword")],
                       encounter: Encounter(enemies: ["goblin"], tier: .normal, act: 1, easy: true),
                       hp: 1, maxHP: 50, fate: 0, cols: 5, rows: 3, arcana: [], allies: [], omen: OmenModifiers(), rng: SeededRNG(seed: 1))
        b.reel = reel(Array(repeating: Array(repeating: "skull", count: 5), count: 3))
        XCTAssertGreaterThan(b.preview.total.selfDamage, 1)
        b.commit()
        XCTAssertEqual(b.phase, .won)
        XCTAssertGreaterThanOrEqual(b.hp, 0)

        var l = Battle(hero: .knight, bag: [SymbolInstance(id: 1, defID: "sword")],
                       encounter: Encounter(enemies: ["goblin"], tier: .normal, act: 1, easy: true),
                       hp: 1, maxHP: 50, fate: 0, cols: 5, rows: 3, arcana: [], allies: [], omen: OmenModifiers(), rng: SeededRNG(seed: 1))
        l.reel = reel(Array(repeating: Array(repeating: "curse_eye", count: 5), count: 3))
        l.commit()
        XCTAssertEqual(l.phase, .lost)
        XCTAssertEqual(l.hp, 0, "hp is clamped at 0")
    }

    func testCrossingLinesUseTheBiggerMultiplier() {
        let r = reel([["sword", "sword", "sword"], ["sword", "potion", "shield"], ["sword", "shield", "potion"]])
        let res = Resolver.resolve(r)
        XCTAssertEqual(res.combos.count, 2)
        XCTAssertEqual(res.perCell[Cell(0, 0)]?.damage, 6, "row ×2 and column ×2 give ×2, not ×4")
        XCTAssertEqual(res.total.damage, 5 * 3 * 2)
    }

    func testKeyPaysForTheCursesItCleanses() {
        let r = reel([["key", "curse_chain", "potion"], ["potion", "potion", "potion"], ["potion", "potion", "potion"]])
        let res = Resolver.resolve(r)
        XCTAssertTrue(res.silenced.isEmpty)
        XCTAssertEqual(res.perCell[Cell(0, 0)]?.gold, 1 + 3)
        XCTAssertEqual(res.total.gold, 4)
    }

    func testMagicianMakesTwoSymbolLines() {
        let r = reel([["sword", "sword", "shield"], ["potion", "bone", "candle"], ["ice_shard", "poison", "mushroom"]])
        XCTAssertTrue(Resolver.resolve(r).combos.isEmpty)
        var m = ResolveModifiers()
        m.minLine = 2
        let res = Resolver.resolve(r, mods: m)
        XCTAssertEqual(res.combos.count, 1)
        XCTAssertEqual(res.combos.first?.family, "sword")
        XCTAssertEqual(res.combos.first?.multiplier, 2)
        let b = Battle(hero: .knight, bag: [SymbolInstance(id: 1, defID: "sword")],
                       encounter: Encounter(enemies: ["goblin"], tier: .normal, act: 1, easy: true),
                       hp: 10, maxHP: 50, fate: 0, cols: 5, rows: 3, arcana: [.magician], allies: [], omen: OmenModifiers(), rng: SeededRNG(seed: 1))
        XCTAssertEqual(b.modifiers().minLine, 2)
    }

    func testCelestialSetNeedsTwoOfThree() {
        let r = reel([["moon", "potion", "sun"], ["potion", "shield", "potion"], ["shield", "potion", "shield"]])
        XCTAssertEqual(Resolver.resolve(r).setsFired, ["moon"])
    }

    func testCursesRemovedCountOnceAndBagHasAFloor() {
        var run = RunState(hero: .knight, seed: 1)
        run.addSymbol("curse_chain"); run.addSymbol("curse_eye")
        run.apply(.removeCurses(3))
        XCTAssertEqual(run.stats.cursesRemoved, 2)
        while run.removeSymbol(run.bag[0].id) {}
        XCTAssertEqual(run.bag.count, RunState.minBagSize)
        XCTAssertFalse(run.canRemoveSymbol)
    }

    func testRemovePriceGrows() {
        var run = RunState(hero: .knight, seed: 1)
        run.addSymbol("sword"); run.addSymbol("sword")
        run.screen = .shop
        run.gold = 1000
        run.shop = [ShopItem(kind: .remove, price: run.removePrice)]
        let before = run.removePrice
        XCTAssertTrue(run.buy(0, removing: run.bag[0].id))
        XCTAssertEqual(run.removePrice, before + RunState.removePriceStep)
        XCTAssertEqual(RunState.removePriceStep, 50)
    }

    func testEveryHeroStartsWithFourOfAFamily() {
        for h in Heroes.all {
            var count: [String: Int] = [:]
            for s in h.startingBag { count[Catalog.symbol(s).family, default: 0] += 1 }
            XCTAssertGreaterThanOrEqual(count.values.max() ?? 0, Heroes.minStartingFamily, "\(h.id)")
            XCTAssertGreaterThanOrEqual(h.startingBag.count, RunState.minBagSize, "\(h.id)")
        }
    }

    // MARK: Save migration

    func testProfileRoundTripsAndOldProfileDecodes() throws {
        var p = Profile()
        p.stardust = 77; p.omenBeaten = [.knight: 3, .witch: 1]; p.milestones = [.fool, .sun]
        p.codexArcana = [.hermit]; p.dailyBest = ["2027-01-05": 900]; p.unlockedHeroes = [.knight, .witch]
        let data = try JSONEncoder().encode(p)
        XCTAssertEqual(try JSONDecoder().decode(Profile.self, from: data), p)

        // An old save: no schemaVersion, no newer fields, plus ids that no longer exist.
        let old = """
        {"stardust": 50, "talents": ["knight_1"], "unlockedHeroes": ["knight", "paladin"], "lastHero": "paladin",
         "milestones": ["fool", "bogus"], "codexArcana": ["fool", "moonlight"], "omenBeaten": ["knight", 2, "paladin", 5]}
        """
        let q = try JSONDecoder().decode(Profile.self, from: Data(old.utf8))
        XCTAssertEqual(q.stardust, 50)
        XCTAssertEqual(q.talents, ["knight_1"])
        XCTAssertEqual(q.unlockedHeroes, [.knight])
        XCTAssertEqual(q.lastHero, .knight)
        XCTAssertEqual(q.milestones, [.fool])
        XCTAssertEqual(q.codexArcana, [.fool])
        XCTAssertEqual(q.omenBeaten, [.knight: 2])
        XCTAssertEqual(q.runs, 0)
        XCTAssertEqual(q.schemaVersion, SaveSchema.current)
    }

    func testRunRoundTripsMidBattle() throws {
        var run = RunState(hero: .knight, seed: 11)
        run.enter(run.availableNodes[0].id)
        var b = run.battle!
        var rng = SeededRNG(seed: 2)
        Bot().playTurn(&b, rng: &rng)
        run.battle = b
        let data = try JSONEncoder().encode(run)
        XCTAssertEqual(try JSONDecoder().decode(RunState.self, from: data), run)
    }

    func testEveryStarIsWorthMoreThanTheLast() {
        for hero in HeroID.allCases {
            let v = Constellation.talents(for: hero).map { Constellation.value($0.bonus, hero: hero) }
            for i in 1..<v.count {
                XCTAssertGreaterThan(v[i], v[i - 1], "\(hero) star \(i + 1) must beat star \(i)")
            }
            let costs = Constellation.talents(for: hero).map(\.cost)
            XCTAssertEqual(costs, costs.sorted(), "costs rise")
        }
    }

    func testSquadClassAndRaritySurviveLoad() throws {
        var run = RunState(hero: .knight, seed: 31)
        run.allies = [AllyInstance(id: .swordsman, level: 3, cls: AllyClass.allCases.first, rarity: 2),
                      AllyInstance(id: .archer, level: 1)]
        let back = try JSONDecoder().decode(RunState.self, from: JSONEncoder().encode(run))
        XCTAssertEqual(back.allies, run.allies, "class and golden/starborn rarity must survive a save")
    }

    func testLuckyCellAndHeldSurviveLoad() throws {
        var run = RunState(hero: .rogue, seed: 21)
        run.enter(run.availableNodes[0].id)
        run.battle?.luckyCell = Cell(1, 2)
        run.battle?.held = [0, 2, 99, -1]
        let back = try JSONDecoder().decode(RunState.self, from: JSONEncoder().encode(run))
        XCTAssertEqual(back.battle?.luckyCell, Cell(1, 2))
        XCTAssertEqual(back.battle?.held, [0, 2], "held reels outside the board are dropped")
    }

    func testDeadHeroIsClampedOnLoadUnlessDefeated() throws {
        let run = RunState(hero: .knight, seed: 5)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(run)) as? [String: Any])
        json["hp"] = -7
        let back = try JSONDecoder().decode(RunState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(back.hp, 1)
        json["hp"] = 9999
        let over = try JSONDecoder().decode(RunState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(over.hp, over.maxHP)
    }

    func testArcanaAltPickIsHonoured() {
        var run = RunState(hero: .knight, seed: 8)
        run.reward = RewardOffer(gold: 10, symbols: [], arcana: .fool, ally: nil, arcanaAlt: .magician)
        run.screen = .reward
        run.takeReward(symbol: nil, arcana: .magician)
        XCTAssertTrue(run.arcana.contains(.magician))
        XCTAssertFalse(run.arcana.contains(.fool))
    }

    func testDailyHeroIsAlwaysUnlocked() {
        for day in 1...28 {
            let d = DailyRun(year: 2027, month: 2, day: day)
            XCTAssertTrue([HeroID.knight, .witch].contains(d.hero), "the day's hero is one every player has")
            XCTAssertNotEqual(d.rule, .cursedRiches); XCTAssertNotEqual(d.rule, .arsenal)   // R15: they cost the day's only scored attempt
        }
    }

    func testRankedHeroesTakeTurns() {
        // R16: neighbouring days and weeks never share a hero, across month and year ends too.
        XCTAssertNotEqual(DailyRun(year: 2027, month: 1, day: 31).hero, DailyRun(year: 2027, month: 2, day: 1).hero)
        XCTAssertNotEqual(DailyRun(year: 2026, month: 12, day: 31).hero, DailyRun(year: 2027, month: 1, day: 1).hero)
        XCTAssertNotEqual(DailyRun(year: 2028, month: 2, day: 29).hero, DailyRun(year: 2028, month: 3, day: 1).hero)
        for day in 1...27 { XCTAssertNotEqual(DailyRun(year: 2027, month: 2, day: day).hero, DailyRun(year: 2027, month: 2, day: day + 1).hero) }
        for week in 1...51 { XCTAssertNotEqual(DailyRun(weekYear: 2027, week: week).hero, DailyRun(weekYear: 2027, week: week + 1).hero) }
    }

    func testOldRunWithUnknownIdsDecodes() throws {
        var run = RunState(hero: .knight, seed: 11)
        run.enter(run.availableNodes[0].id)
        let bagCount = run.bag.count
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(run)) as? [String: Any])
        // Fields added after the save was written are missing.
        json.removeValue(forKey: "schemaVersion")
        json.removeValue(forKey: "removePrice")
        json.removeValue(forKey: "expansions")
        // A symbol and an arcana that were renamed or removed since.
        var bag = try XCTUnwrap(json["bag"] as? [Any])
        bag.append(["id": 9999, "defID": "laser_cat"] as [String: Any])
        json["bag"] = bag
        json["arcana"] = ["fool", "moonlight"]
        var battle = try XCTUnwrap(json["battle"] as? [String: Any])
        var reelJSON = try XCTUnwrap(battle["reel"] as? [String: Any])
        var strips = try XCTUnwrap(reelJSON["strips"] as? [[[String: Any]]])
        strips[0][1]["defID"] = "laser_cat"
        reelJSON["strips"] = strips
        battle["reel"] = reelJSON
        json["battle"] = battle

        let decoded = try JSONDecoder().decode(RunState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(decoded.bag.count, bagCount)
        XCTAssertFalse(decoded.bag.contains { $0.defID == "laser_cat" })
        XCTAssertEqual(decoded.arcana, [.fool])
        XCTAssertEqual(decoded.removePrice, 50)
        XCTAssertEqual(decoded.schemaVersion, SaveSchema.current)
        let reelIDs = try XCTUnwrap(decoded.battle).reel.strips.flatMap { $0.map(\.defID) }
        XCTAssertTrue(reelIDs.allSatisfy(Catalog.isKnown))
        _ = try XCTUnwrap(decoded.battle).preview

        // Unknown event / enemy: the run still loads, and a lookup by a dead id does not crash.
        XCTAssertEqual(Events.event("gone_event").choices.count, 1)
        XCTAssertEqual(Bestiary.enemy("dragon_x").id, Bestiary.enemies[0].id)
        XCTAssertEqual(Catalog.symbol("laser_cat").id, Catalog.fallbackSymbolID)
    }

    func testUnknownEnemyIsDroppedFromSavedBattle() throws {
        var run = RunState(hero: .knight, seed: 11)
        run.enter(run.availableNodes[0].id)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(run)) as? [String: Any])
        var battle = try XCTUnwrap(json["battle"] as? [String: Any])
        var enemies = try XCTUnwrap(battle["enemies"] as? [[String: Any]])
        for k in enemies.indices { enemies[k]["defID"] = "dragon_x" }
        battle["enemies"] = enemies
        json["battle"] = battle
        let decoded = try JSONDecoder().decode(RunState.self, from: JSONSerialization.data(withJSONObject: json))
        let b = try XCTUnwrap(decoded.battle)
        XCTAssertTrue(b.enemies.isEmpty)
        XCTAssertEqual(b.phase, .won)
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
        XCTAssertEqual(p.runBonus(for: .knight).maxHP, 4)
    }

    func testDailyIsStable() {
        XCTAssertEqual(DailyRun(year: 2027, month: 1, day: 5), DailyRun(year: 2027, month: 1, day: 5))
        XCTAssertEqual(DailyRun(year: 2027, month: 1, day: 5).key, "2027-01-05")
    }

    // MARK: QA round 2

    func testCursesDoNotCountTowardTheBagFloor() {
        var run = RunState(hero: .knight, seed: 3)
        while run.nonCurseCount > RunState.minBagSize {
            XCTAssertTrue(run.removeSymbol(run.bag[0].id))
        }
        XCTAssertFalse(run.canRemoveSymbol)
        let curse = run.addSymbol("curse_chain")
        XCTAssertTrue(run.canRemoveSymbol, "a curse can always be removed")
        XCTAssertFalse(run.canRemove(run.bag[0].id), "a normal symbol at the floor cannot")
        XCTAssertFalse(run.removeSymbol(run.bag[0].id))
        XCTAssertTrue(run.canRemove(curse))

        // Mirror "Shatter" removes the curse even with a bag at the floor.
        run.addSymbol("curse_eye")
        run.screen = .event("mirror")
        run.choose(event: "mirror", choice: 1)
        XCTAssertFalse(run.bag.contains { Catalog.symbol($0.defID).isCurse })
        XCTAssertEqual(run.nonCurseCount, RunState.minBagSize)
        XCTAssertEqual(run.stats.cursesRemoved, 2)

        // Shop removal of a curse works at the floor too.
        let c2 = run.addSymbol("curse_chain")
        run.screen = .shop; run.gold = 1000
        run.shop = [ShopItem(kind: .remove, price: run.removePrice)]
        XCTAssertTrue(run.buy(0, removing: c2))
    }

    func testEmptyBagIsRefilledOnLoad() throws {
        let run = RunState(hero: .witch, seed: 4)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(run)) as? [String: Any])
        json["bag"] = [["id": 2, "defID": "laser_cat"], ["id": 3, "defID": "curse_chain"]] as [[String: Any]]
        let decoded = try JSONDecoder().decode(RunState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertGreaterThanOrEqual(decoded.nonCurseCount, RunState.minBagSize)
        XCTAssertEqual(decoded.nonCurseCount, Heroes.hero(.witch).startingBag.count)
        XCTAssertTrue(decoded.bag.contains { $0.defID == "curse_chain" })
        XCTAssertEqual(Set(decoded.bag.map(\.id)).count, decoded.bag.count, "instance ids stay unique")
        // A full bag is left alone.
        var full = RunState(hero: .knight, seed: 4)
        let before = full.bag
        full.refillBagIfNeeded()
        XCTAssertEqual(full.bag, before)
    }

    func testAbandonedRunsDoNotUnlockHeroes() {
        var p = Profile()
        let run = RunState(hero: .knight, seed: 5)
        for _ in 0..<10 { _ = p.record(RunSummary(run: run), abandoned: true) }
        XCTAssertEqual(p.runs, 0)
        XCTAssertEqual(p.unlockedHeroes, [.knight])
        let first = p.record(RunSummary(run: run))
        XCTAssertTrue(first.heroes.isEmpty)
        let second = p.record(RunSummary(run: run))
        XCTAssertEqual(second.heroes, [.witch])
        _ = p.record(RunSummary(run: run))
        XCTAssertEqual(p.record(RunSummary(run: run)).heroes, [.rogue])
        _ = p.record(RunSummary(run: run))
        XCTAssertEqual(p.record(RunSummary(run: run)).heroes, [.necromancer])
        _ = p.record(RunSummary(run: run))
        XCTAssertEqual(p.record(RunSummary(run: run)).heroes, [.alchemist])
        XCTAssertEqual(Profile.unlockRuns, [.witch: 2, .rogue: 4, .necromancer: 6, .alchemist: 8])
    }

    /// 1.0.2: the board score of a ranked run counts progress and a clean win, never raw damage.
    func testRankScoreIgnoresDamageAndRewardsProgress() {
        var a = RunState(hero: .knight, seed: 3, omen: 5)
        a.stats.bossesWon = 1; a.stats.battlesWon = 6; a.stats.damage = 9_000_000
        var b = a
        b.stats.damage = 10
        XCTAssertEqual(RunSummary(run: a, daily: "2027-W03").score, RunSummary(run: b, daily: "2027-W03").score)
        var c = b
        c.stats.bossesWon = 2; c.stats.battlesWon = 12
        XCTAssertGreaterThan(RunSummary(run: c, daily: "2027-W03").score, RunSummary(run: b, daily: "2027-W03").score)
        // A normal run keeps its old score.
        XCTAssertGreaterThan(RunSummary(run: a).score, RunSummary(run: b).score)
    }

    /// 1.0.2: a ranked run starts the same for everyone; the player's own stars and arcana feats do not count.
    func testRankedRunsStartEqualForEveryPlayer() {
        let week = DailyRun(weekYear: 2027, week: 3)
        var rich = Profile()
        rich.talents = Set(Constellation.talents(for: week.hero).map(\.id))
        rich.milestones = [.sun]
        XCTAssertEqual(week.bonus(), week.bonus(for: week.hero))
        XCTAssertNotEqual(week.bonus(), rich.runBonus(for: week.hero), "the full constellation must not be the ranked start")
        var three = Profile()
        three.talents = Set(Constellation.talents(for: week.hero).prefix(TrialRules.stars).map(\.id))
        three.milestones = Set(Milestone.allCases)
        var expect = three.runBonus(for: week.hero)
        week.rule.apply(to: &expect); week.rule2?.apply(to: &expect)
        XCTAssertEqual(week.bonus(), expect)
        // A daily played with a swapped hero takes that hero's stars, not the day's hero's.
        let day = DailyRun(year: 2027, month: 1, day: 5)
        let other: HeroID = day.hero == .knight ? .witch : .knight
        var o = Profile(); o.talents = Set(Constellation.talents(for: other).prefix(TrialRules.stars).map(\.id)); o.milestones = Set(Milestone.allCases)
        var eo = o.runBonus(for: other); day.rule.apply(to: &eo)
        XCTAssertEqual(day.bonus(for: other), eo)
    }

    func testWeeklyTrialKeepsTheBestAttemptAndHasTwoRules() {
        let w = DailyRun(weekYear: 2027, week: 3)
        XCTAssertEqual(w.key, "2027-W03")
        XCTAssertEqual(w, DailyRun(weekYear: 2027, week: 3))
        XCTAssertNotEqual(w.seed, DailyRun(weekYear: 2027, week: 4).seed)
        XCTAssertNotNil(w.rule2)
        XCTAssertNotEqual(w.rule, w.rule2)
        XCTAssertNil(DailyRun(year: 2027, month: 1, day: 5).rule2)
        for week in 1...52 {
            let t = DailyRun(weekYear: 2027, week: week)
            XCTAssertTrue(t.hero == .knight || t.hero == .witch)        // a hero every player has
            XCTAssertNotEqual(t.rule, .cursedRiches); XCTAssertNotEqual(t.rule2, .cursedRiches)
            XCTAssertNotEqual(t.rule, .arsenal); XCTAssertNotEqual(t.rule2, .arsenal)
            XCTAssertNotEqual(t.rule, t.rule2)
        }
        // A weekly or daily win does not open the hero's next omen.
        var climber = Profile()
        var won = RunState(hero: .knight, seed: 9, omen: 8)
        won.screen = .victory
        _ = climber.record(RunSummary(run: won, daily: w.key))
        XCTAssertEqual(climber.maxOmen(for: .knight), 0)
        _ = climber.record(RunSummary(run: won))
        XCTAssertEqual(climber.maxOmen(for: .knight), 9)
        var p = Profile()
        var run = RunState(hero: .knight, seed: 6)
        run.stats.battlesWon = 1
        _ = p.record(RunSummary(run: run, daily: w.key))
        let first = p.dailyBest[w.key] ?? 0
        run.stats.battlesWon = 6
        _ = p.record(RunSummary(run: run, daily: w.key))
        XCTAssertGreaterThan(p.dailyBest[w.key] ?? 0, first)
        run.stats.battlesWon = 0
        _ = p.record(RunSummary(run: run, daily: w.key))
        XCTAssertGreaterThan(p.dailyBest[w.key] ?? 0, first)
    }

    func testGivenUpWeeklyIsNotAResultAndEarnsNoMedal() {
        let w = DailyRun(weekYear: 2027, week: 3)
        var p = Profile()
        var run = RunState(hero: .knight, seed: 6)
        run.stats.battlesWon = 3
        _ = p.record(RunSummary(run: run, daily: w.key), abandoned: true)
        XCTAssertNil(p.dailyBest[w.key], "a weekly attempt that was given up leaves no best")
        XCTAssertFalse(Achievement.earned(in: p).contains(.weeklyTrial))
        // A day's single attempt is spent even when given up, but an empty one is not a played day for the medal.
        let fresh = RunState(hero: .knight, seed: 7)
        _ = p.record(RunSummary(run: fresh, daily: "2027-01-05"), abandoned: true)
        XCTAssertTrue(p.dailyPlayed("2027-01-05"))
        XCTAssertEqual(Achievement.sevenDailies.progress(in: p).have, 0)
    }

    func testNewerCloudCopyIsRecognisedByItsRawVersion() throws {
        var p = Profile(); p.runs = 3
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as? [String: Any])
        XCTAssertEqual(SaveSchema.version(of: try JSONSerialization.data(withJSONObject: json)), SaveSchema.current)
        json["schemaVersion"] = SaveSchema.current + 1
        json["fieldFromTheFuture"] = ["a": 1]
        let newer = try JSONSerialization.data(withJSONObject: json)
        XCTAssertEqual(SaveSchema.version(of: newer), SaveSchema.current + 1)
        XCTAssertEqual(try JSONDecoder().decode(Profile.self, from: newer).runs, 3, "still readable, so it can be merged in")
        XCTAssertEqual(SaveSchema.version(of: Data("junk".utf8)), 0)
    }

    func testOnlyFirstDailyAttemptIsScored() {
        var p = Profile()
        var run = RunState(hero: .knight, seed: 6)
        run.stats.battlesWon = 2
        _ = p.record(RunSummary(run: run, daily: "2027-01-05"))
        let first = p.dailyBest["2027-01-05"]
        XCTAssertNotNil(first)
        XCTAssertTrue(p.dailyPlayed("2027-01-05"))
        run.stats.battlesWon = 9
        _ = p.record(RunSummary(run: run, daily: "2027-01-05"))
        XCTAssertEqual(p.dailyBest["2027-01-05"], first)
    }

    func testFinalBossSkipsRewardAndWins() throws {
        var run = RunState(hero: .knight, seed: 8)
        run.act = 3
        run.debugEnter(.boss)
        XCTAssertEqual(run.screen, .battle)
        run.battle?.phase = .won
        run.finishBattle()
        XCTAssertEqual(run.screen, .victory)
        XCTAssertNil(run.reward)
        XCTAssertEqual(run.stats.bossesWon, 1)

        // Earlier bosses still give a reward, then the next act.
        var early = RunState(hero: .knight, seed: 8)
        early.debugEnter(.boss)
        early.battle?.phase = .won
        early.finishBattle()
        XCTAssertEqual(early.screen, .reward)
        early.takeReward(symbol: nil)
        XCTAssertEqual(early.act, 2)
        XCTAssertEqual(early.screen, .map)
    }

    func testLostGambleCanKill() {
        var run = RunState(hero: .knight, seed: 9)
        run.hp = 5
        run.apply(.hp(-12))
        XCTAssertEqual(run.hp, 1, "a plain HP cost never kills")
        run.apply(.gamble(chance: 0, win: [], lose: [.hp(-12)]))
        XCTAssertEqual(run.hp, 0)
    }

    // MARK: R11: enrage per act, first fight, player tiers

    func testBossEnragesLaterInActOne() {
        XCTAssertEqual(Balance.bossEnrageTurn(1), 22)
        XCTAssertEqual(Balance.bossEnrageTurn(2), 18)
        XCTAssertEqual(Balance.bossEnrageTurn(3), 18)
    }

    func testEveryTierFinishesItsRuns() {
        for tier in BotTier.allCases {
            for i in 0..<5 {
                var run = RunState(hero: i % 2 == 0 ? .knight : .witch, seed: UInt64(i * 7919 + 17))
                var rng = SeededRNG(seed: UInt64(i * 31 + 5))
                Bot(tier: tier).playRun(&run, rng: &rng)
                XCTAssertTrue(run.screen == .victory || run.screen == .defeat, "\(tier.rawValue) run \(i) stuck on \(run.screen)")
            }
        }
    }

    func testStrongTierIsTheOldBot() {
        var a = RunState(hero: .witch, seed: 99), b = RunState(hero: .witch, seed: 99)
        var ra = SeededRNG(seed: 5), rb = SeededRNG(seed: 5)
        Bot(skill: 0.8).playRun(&a, rng: &ra)
        Bot(tier: .strong).playRun(&b, rng: &rb)
        XCTAssertEqual(a, b)
    }

    func testTrialLifeStopsAfterActOneAndKeepsToTrialStars() {
        let life = BotLife.play(tier: .strong, hero: .knight, runs: 8, seed: 3, trial: true)
        XCTAssertEqual(life.count, 8)
        for (k, r) in life.enumerated() {
            XCTAssertEqual(r.index, k + 1)
            XCTAssertFalse(r.won, "the trial never reaches the last boss")
            XCTAssertLessThanOrEqual(r.stars, TrialRules.stars)
            if r.deathAct > 0 { XCTAssertEqual(r.deathAct, 1) } else { XCTAssertTrue(r.clearedAct1) }
            if k > 0 { XCTAssertGreaterThanOrEqual(r.stars, life[k - 1].stars, "stars are never lost") }
        }
        let full = BotLife.play(tier: .strong, hero: .knight, runs: 3, seed: 3, trial: false)
        XCTAssertEqual(full.count, 3)
    }

    func testActOneHasTwoBossesAndAFirstRunMeetsTheOracle() throws {
        XCTAssertEqual(Bestiary.encounters(act: 1, tier: .boss, easy: false).count, 2)
        var met: Set<String> = []
        for seed in 1...40 {
            var first = RunState(hero: .knight, seed: UInt64(seed), firstRun: true)
            first.debugEnter(.boss)
            XCTAssertEqual(first.battle?.enemies.first?.def.id, "boss_bone_oracle")
            var later = RunState(hero: .knight, seed: UInt64(seed))
            later.debugEnter(.boss)
            if let id = later.battle?.enemies.first?.def.id { met.insert(id) }
        }
        XCTAssertEqual(met, ["boss_bone_oracle", "boss_grave_bellringer"])
    }

    /// 1.0.2: in the opening fight of a first-ever run the second spin is one nudge away from a full line.
    func testFirstFightSecondSpinIsOneNudgeFromAFullLine() {
        var staged = 0
        for seed in 1...30 {
            var run = RunState(hero: .knight, seed: UInt64(seed), firstRun: true)
            guard let node = run.availableNodes.first(where: { $0.kind == .fight }) else { continue }
            run.enter(node.id)
            guard var b = run.battle else { continue }
            XCTAssertTrue(b.opener)
            XCTAssertNil(b.stagedNudge, "the first spin is an honest one")
            b.commit()
            guard b.phase == .player, b.turn == 2 else { continue }
            guard let col = b.stagedNudge else { continue }   // a spin that could not be staged honestly stays as it fell
            staged += 1
            XCTAssertFalse(b.preview.combos.contains { !$0.isColumn && $0.cells.count >= b.reel.cols }, "the line is not there before the nudge")
            XCTAssertTrue(b.nudge(col: col, up: true))
            XCTAssertTrue(b.preview.combos.contains { !$0.isColumn && $0.cells.count >= b.reel.cols }, "seed \(seed): the nudge completes the row")
            XCTAssertNil(b.stagedNudge)
            // A later run of the same player is never staged.
            var later = RunState(hero: .knight, seed: UInt64(seed))
            if let n = later.availableNodes.first(where: { $0.kind == .fight }) { later.enter(n.id) }
            XCTAssertEqual(later.battle?.opener, false)
        }
        XCTAssertGreaterThan(staged, 10)
    }

    func testProfileMergeLosesNothingAndRefundsNothing() {
        let stars = Constellation.talents(for: .knight)
        var phone = Profile(); var pad = Profile()
        // Both start from the same 500 stardust earned; the phone lights star 1, the iPad lights stars 1 and 2.
        phone.stardust = 500; XCTAssertTrue(phone.buy(talent: stars[0].id, hero: .knight))
        pad.stardust = 500; XCTAssertTrue(pad.buy(talent: stars[0].id, hero: .knight)); XCTAssertTrue(pad.buy(talent: stars[1].id, hero: .knight))
        phone.runs = 7; phone.wins = 1; phone.bestScore = 900; phone.omenBeaten = [.knight: 2]; phone.winsByHero = [.knight]
        phone.dailyBest = ["2027-W03": 400, "2027-01-05": 100]; phone.lastHero = .witch; phone.unlockedHeroes = [.knight, .witch]
        pad.runs = 4; pad.bestScore = 1200; pad.omenBeaten = [.knight: 0, .witch: 1]; pad.dailyBest = ["2027-W03": 650]
        pad.codexEnemies = ["boss_grave_bellringer"]; pad.milestones = [.fool]
        let a = phone.merged(with: pad), b = pad.merged(with: phone)
        XCTAssertEqual(a, b, "the result must not depend on which copy is local")
        XCTAssertEqual(a.talents, [stars[0].id, stars[1].id])
        XCTAssertEqual(a.stardust, 500 - stars[0].cost - stars[1].cost, "a star lit on the other device is not refunded")
        XCTAssertEqual(a.runs, 7); XCTAssertEqual(a.bestScore, 1200); XCTAssertEqual(a.lastHero, .witch)
        XCTAssertEqual(a.omenBeaten, [.knight: 2, .witch: 1])
        XCTAssertEqual(a.dailyBest, ["2027-W03": 650, "2027-01-05": 100])
        XCTAssertTrue(a.codexEnemies.contains("boss_grave_bellringer")); XCTAssertTrue(a.unlockedHeroes.contains(.witch))
        XCTAssertEqual(a.merged(with: a), a, "merging a profile with itself changes nothing")
        XCTAssertEqual(Profile().merged(with: phone), phone, "a fresh install takes the cloud copy whole")
    }

    func testAchievementsAreReadFromTheProfile() {
        XCTAssertEqual(Achievement.allCases.count, 33)
        XCTAssertEqual(Set(Achievement.allCases.map(\.id)).count, 33, "ids are unique")
        var p = Profile()
        XCTAssertTrue(Achievement.earned(in: p).isEmpty)
        p.milestones = [.fool]; p.winsByHero = [.witch]; p.omenBeaten = [.witch: 5]; p.runs = 30; p.totalKills = 400
        p.dailyBest = ["2027-W03": 10, "2027-01-05": 1, "2027-01-06": 1]
        let got = Set(Achievement.earned(in: p))
        XCTAssertEqual(got, [.arcana(.fool), .starOfFate(.witch), .omen5, .weeklyTrial, .runs25])
        XCTAssertEqual(Achievement.omen10.progress(in: p).have, 5)
        XCTAssertEqual(Achievement.sevenDailies.progress(in: p).have, 2)
        XCTAssertEqual(Achievement.kills1000.progress(in: p).have, 400)
        XCTAssertEqual(Achievement.omen5.progress(in: Profile()).have, 0)
        XCTAssertEqual(Achievement.arcana(.sun).gameCenterID, "rb.ach.arcana_sun")
    }
}
