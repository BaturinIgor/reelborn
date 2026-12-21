/// A decent (not perfect) player. Used by `reelsim` to tune balance and run length, and by tests.
public struct Bot {
    public var skill: Double   // 0…1: how often it looks for the better hold/nudge
    /// Which kind of player this is (BotTiers.swift). `.strong` is this file's bot, the one the game was tuned with.
    public var tier: BotTier = .strong
    /// Expert only: an elite or the boss is one or two nodes ahead, so the ultimate waits for it
    /// (set by `playRun` before each fight).
    var bankUltimate = false
    public init(skill: Double = 0.8) { self.skill = skill }
    public init(tier: BotTier) { self.tier = tier; self.skill = tier.skill }

    static func score(_ b: Battle) -> Double {
        let r = b.preview
        var e = r.total
        let targetHP = (b.enemies.first(where: { $0.id == b.target && $0.isAlive })?.hp ?? 0) / max(1, b.numberScale)
        e.damage = min(e.damage, targetHP + 15)
        let danger = b.aliveEnemies.reduce(0) { $0 + ($1.intent.kind == .attack || $1.intent.kind == .attackBlock ? $1.intent.value * $1.intent.times : 0) }
        let blockValue = Double(min(e.block, danger)) * 1.2 + Double(max(0, e.block - danger)) * 0.2
        let lowHP = b.hp * 3 < b.maxHP
        return Double(e.damage) + Double(e.aoe * b.aliveEnemies.count) + blockValue + Double(e.heal) * (lowHP ? 1.5 : 0.6)
            + Double(e.gold) * 0.4 + Double(e.fate) * 0.3 + Double(e.poison) * 1.5 + Double(e.burn) * 1.2 + Double(e.weaken) * 0.8
            - Double(e.selfDamage) * 1.5
    }

    /// Plays one turn: target, ultimate, best nudge, smart hold + respin, then commit.
    public func playTurn(_ b: inout Battle, rng: inout SeededRNG) {
        if tier != .strong { playTierTurn(&b, rng: &rng); return }
        // Target: the enemy we can kill, else the one that hits hardest.
        let alive = b.aliveEnemies
        let dmg = b.preview.total.damage * b.numberScale
        if let kill = alive.filter({ $0.hp + $0.block <= dmg }).max(by: { $0.intent.value < $1.intent.value }) {
            b.setTarget(kill.id)
        } else if let hard = alive.max(by: { $0.intent.value * $0.intent.times < $1.intent.value * $1.intent.times }) {
            b.setTarget(hard.id)
        }
        if b.ultReady { b.armUltimate() }

        // Respin decision: a real player can't peek, so judge only the reel in front of us.
        while b.respinsLeft > 0 {
            let current = Self.score(b)
            if current > Double(b.reel.cols * b.reel.rows) * 1.6 { break }
            let result = b.preview
            var colValue = [Double](repeating: 0, count: b.reel.cols)
            for (c, e) in result.perCell { colValue[c.col] += e.value }
            var comboCols = Set<Int>()
            for combo in result.combos { for c in combo.cells { comboCols.insert(c.col) } }
            let avg = colValue.reduce(0, +) / Double(max(1, b.reel.cols))
            b.held = []
            if rng.chance(skill) {
                for c in 0..<b.reel.cols where comboCols.contains(c) || colValue[c] > avg * 1.25 { b.toggleHold(c) }
            }
            if b.held.count >= b.reel.cols - 1 { break }
            b.respin()
        }

        if rng.chance(skill) {
            var best = Self.score(b)
            var bestMove: (Int, Bool)?
            for c in 0..<b.reel.cols { for up in [true, false] {
                var t = b
                if t.nudge(col: c, up: up) { let s = Self.score(t); if s > best { best = s; bestMove = (c, up) } }
            } }
            if let m = bestMove { b.nudge(col: m.0, up: m.1) }
        }
        b.commit()
    }

    public func playBattle(_ b: inout Battle, rng: inout SeededRNG, maxTurns: Int = 60) {
        while b.phase == .player && b.turn <= maxTurns { playTurn(&b, rng: &rng) }
        if b.phase == .player { b.phase = .lost }
    }

    /// Plays a full run to victory or defeat.
    public func playRun(_ run: inout RunState, rng: inout SeededRNG) {
        var log = BotRunLog()
        playRun(&run, rng: &rng, stopAtAct: 4, log: &log)
    }

    /// Plays until victory, defeat, or the map of act `stopAtAct` opens (2 = the free trial: act 1 only; 4 = never).
    /// Every fight is written to `log`. The strong tier plays exactly as before (same decisions, same random draws).
    public func playRun(_ run: inout RunState, rng: inout SeededRNG, stopAtAct: Int, log: inout BotRunLog) {
        var me = self
        var guardSteps = 0
        while guardSteps < 400 {
            guardSteps += 1
            if run.act >= stopAtAct && run.screen == .map { return }
            switch run.screen {
            case .victory, .defeat: return
            case .map:
                let opts = run.availableNodes
                guard !opts.isEmpty else { return }
                let node = tier == .strong ? chooseNode(opts, run: run) : tierNode(opts, run: run, rng: &rng)
                run.enter(node.id)
            case .battle:
                if var b = run.battle {
                    me.bankUltimate = tier == .expert && Self.eliteOrBossAhead(run)
                    me.playBattle(&b, rng: &rng)
                    log.add(b, run: run)
                    run.battle = b; run.finishBattle()
                    while run.promotion != nil { run.promote(tier == .expert ? Self.betterClass(run) : rng.int(2)) }
                }
            case .reward:
                if tier != .strong { tierReward(&run); continue }
                let pick = run.reward?.symbols.max { Self.symbolValue($0, run) < Self.symbolValue($1, run) }
                let take = pick.map { Self.symbolValue($0, run) > 3.5 || run.bag.count < 12 } ?? false
                run.takeReward(symbol: take ? pick : nil)
            case .shop:
                if tier == .strong { shop(&run) } else { tierShop(&run) }
                run.leaveNode()
            case .rest:
                if tier != .strong { tierRest(&run); continue }
                if run.hp * 100 < run.maxHP * 55 { run.rest(heal: true) }
                else if let w = run.bag.filter({ $0.level < 2 && !Catalog.symbol($0.defID).isCurse }).max(by: { Self.symbolValue($0.defID, run) < Self.symbolValue($1.defID, run) }) {
                    run.rest(heal: false, upgrade: w.id)
                } else { run.rest(heal: true) }
            case .forge:
                if tier == .novice { noviceForge(&run, rng: &rng); continue }
                if run.canExpandRows { run.forge(addRow: true) }
                else if run.canExpandColumns { run.forge(addColumn: true) }
                else if let w = run.bag.first(where: { $0.level < 2 && !Catalog.symbol($0.defID).isCurse }) { run.forge(upgrade: w.id) }
                else { run.leaveNode() }
            case let .event(id):
                if tier == .novice { noviceEvent(&run, id: id, rng: &rng); continue }
                let ev = Events.event(id)
                let choice: Int
                if run.hp * 2 < run.maxHP, let heal = ev.choices.indices.first(where: { i in run.canChoose(event: id, choice: i) && ev.choices[i].outcomes.contains { o in if case .hpPercent = o { return true }; return false } }) {
                    choice = heal
                } else {
                    choice = ev.choices.indices.first { run.canChoose(event: id, choice: $0) && !(ev.choices[$0].outcomes.contains(.addCurse) && rng.chance(0.5)) } ?? ev.choices.count - 1
                }
                run.choose(event: id, choice: choice)
            case .treasure:
                run.leaveNode()
            }
        }
    }

    func chooseNode(_ opts: [MapNode], run: RunState) -> MapNode {
        let hpFrac = Double(run.hp) / Double(run.maxHP)
        func want(_ n: MapNode) -> Double {
            switch n.kind {
            case .rest: return hpFrac < 0.5 ? 10 : 2
            case .elite: return hpFrac > 0.7 ? 6 : 0.5
            case .shop: return run.gold >= 140 ? 7 : 1
            case .forge: return 5
            case .event: return 4
            case .fight: return hpFrac > 0.4 ? 5 : 2
            case .treasure, .boss: return 10
            }
        }
        return opts.max { want($0) < want($1) }!
    }

    func shop(_ run: inout RunState) {
        // Remove a curse or the weakest common first, then arcana, ally, best symbol, heal.
        if let k = run.shop.firstIndex(where: { $0.kind == .remove }), run.bag.count > 9 {
            let target = run.bag.first { Catalog.symbol($0.defID).isCurse }
                ?? run.bag.filter { Catalog.symbol($0.defID).rarity == .common }.min { Self.symbolValue($0.defID, run) < Self.symbolValue($1.defID, run) }
            if let t = target { run.buy(k, removing: t.id) }
        }
        for (k, item) in run.shop.enumerated() where !item.sold {
            switch item.kind {
            case .arcana, .ally: run.buy(k)
            default: break
            }
        }
        let syms = run.shop.indices.filter { if case .symbol = run.shop[$0].kind { return !run.shop[$0].sold }; return false }
        if let best = syms.max(by: { a, b in
            guard case let .symbol(x) = run.shop[a].kind, case let .symbol(y) = run.shop[b].kind else { return false }
            return Self.symbolValue(x, run) < Self.symbolValue(y, run)
        }) { run.buy(best) }
        if run.hp * 2 < run.maxHP, let h = run.shop.firstIndex(where: { if case .heal = $0.kind { return true }; return false }) { run.buy(h) }
    }

    static func symbolValue(_ id: String, _ run: RunState) -> Double {
        let d = Catalog.symbol(id)
        if d.isCurse { return -10 }
        var v = d.base.value + Double(d.rules.count) * 1.5 + Double(d.rarity.rawValue) * 1.5
        let owned = Set(run.bag.map { Catalog.symbol($0.defID).family })
        if owned.contains(d.family) { v += 1.5 }
        if d.hero == run.hero { v += 1 }
        return v
    }
}
