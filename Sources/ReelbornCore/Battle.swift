public struct EnemyState: Codable, Equatable, Identifiable {
    public var id: Int
    public var defID: String
    public var hp: Int
    public var maxHP: Int
    public var block = 0
    public var poison = 0
    public var burn = 0
    public var weaken = 0
    public var strength = 0
    public var step = 0
    public var inPhase2 = false
    public var intent: Intent

    public var isAlive: Bool { hp > 0 }
    public var def: EnemyDef { Bestiary.enemy(defID) }
}

/// Everything the UI needs to animate one commit, in order. This is where the dopamine is timed.
public enum BattleEvent: Codable, Equatable {
    case combo(Combo)
    case setBonus(String)
    case hit(enemy: Int, amount: Int, blocked: Int, aoe: Bool)
    case statusApplied(enemy: Int, poison: Int, burn: Int, weaken: Int)
    case playerGain(block: Int, heal: Int, gold: Int, fate: Int)
    case selfHurt(Int)
    case allyAct(AllyID, twice: Bool)
    /// A line of summon symbols: a new squad member (new) or a merge (level up). rarity 1 golden, 2 starborn.
    case summon(AllyID, level: Int, rarity: Int, new: Bool)
    case evolved(instance: Int, into: String)
    case burnTick(enemy: Int, amount: Int)
    case poisonTick(enemy: Int, amount: Int)
    case enemyDied(Int)
    case enemyAttack(enemy: Int, amount: Int, blocked: Int)
    case enemyBlock(enemy: Int, amount: Int)
    case enemyBuff(enemy: Int, amount: Int)
    case enemyHeal(enemy: Int, amount: Int)
    case cursesAdded(Int)
    case hexed(Int)
    case summoned(Int)
    case fateDrained(Int)
    case phase2(enemy: Int)
    case ultimate(UltimateKind)
    case overkill(Int)
}

/// Global tuning knobs, set from `reelsim` runs (target: normal fights 3–5 turns, bosses 8–12).
public enum Balance {
    /// Index = act - 1. Later acts already have bigger base numbers, so their scale is lower.
    public static var enemyHP = [5.15, 3.86, 4.7]
    /// Bosses use a lower share of the act multiplier so a boss fight lasts ~10–12 turns, not 17.
    /// Index = act - 1. Act 1's boss was only 1.24x an elite (Igor: "too easy"), so it keeps the full share.
    public static var bossShareAct = [1.0, 0.75, 0.75]
    /// Shorter boss fights hit a little harder so the boss still threatens the run.
    public static var bossDamageAct = [1.15, 1.03, 1.03]
    public static func bossShare(_ act: Int) -> Double { bossShareAct[max(0, min(2, act - 1))] }
    public static func bossDamage(_ act: Int) -> Double { bossDamageAct[max(0, min(2, act - 1))] }
    public static var enemyDamage = [1.04, 0.95, 1.12]
    public static func hp(_ act: Int) -> Double { enemyHP[max(0, min(2, act - 1))] }
    /// Fight cap: from this turn enemies enrage (+20% damage a turn), so no fight drags on forever.
    public static var enrageTurn = 12
    /// Boss fight cap per act (index = act - 1). The act-1 boss is the last fight of the free trial (the paywall
    /// gate), so a casual player gets four more turns before it enrages; acts 2–3 keep 18 (R11 balance review).
    public static var bossEnrageTurnAct = [22, 18, 18]
    public static func bossEnrageTurn(_ act: Int) -> Int { bossEnrageTurnAct[max(0, min(2, act - 1))] }
    /// Enemy HP share in the opening fight of a brand-new player's first run (`RunState.firstRun`): about 35%
    /// shorter, because reviewers called that fight "four flat turns against 720 HP" (R11). No other fight changes.
    public static var firstFightHP = 0.65
    public static func damage(_ act: Int) -> Double { enemyDamage[max(0, min(2, act - 1))] }
    /// Big numbers that mean something: from act 2 the enemies' HP and everything the hero deals to them are
    /// multiplied together (×10 in act 2, ×100 in act 3), so a late hit reads in the thousands and tens of
    /// thousands without changing the balance. Damage taken by the hero, gold and prices are not scaled.
    /// Owner's rule: act 1 hundreds, act 2 thousands, act 3 tens of thousands (R8: the free act must show big numbers too).
    public static var numberScale = [10, 100, 1000]
    public static func scale(_ act: Int) -> Int { numberScale[max(0, min(2, act - 1))] }
    public static func block(_ act: Int) -> Double { hp(act) * 0.8 }
    public static func heal(_ act: Int) -> Double { hp(act) }
}

public enum BattlePhase: String, Codable { case player, won, lost }

/// Difficulty modifiers from the chosen omen level (0–20).
public struct OmenModifiers: Codable, Equatable {
    public var enemyHP: Double = 1
    public var enemyDamage: Double = 1
    public var eliteHP: Double = 1
    public var bossHP: Double = 1
    public init() {}
    public init(level: Int) {
        // 3% a level up to 10 (was 1.5%): bots that climb omens still won more with every run, because the first
        // stars outgrew the first omens (R12). The climb past 10 and the wall at 20 are unchanged.
        enemyHP = 1 + 0.03 * Double(min(level, 10))
        enemyDamage = 1 + 0.03 * Double(min(level, 10))
        if level >= 3 { eliteHP = 1.10 }
        if level >= 6 { bossHP = 1.10 }
        if level >= 8 { enemyDamage += 0.10 }
        if level >= 12 { eliteHP += 0.10 }
        if level >= 16 { bossHP += 0.15 }
        // Past 10 the climb steepens, so a full constellation still meets a wall near 20.
        if level > 10 { enemyHP += 0.035 * Double(level - 10); enemyDamage += 0.02 * Double(level - 10) }
    }
}

public struct Battle: Codable, Equatable {
    /// Fate for a Strike that made no line (consolation, so dry turns still move toward the ultimate).
    public static let dryFate = 3
    public var hero: HeroID
    public var reel: Reel
    /// Run bag plus temporary curses for this battle.
    public var bag: [SymbolInstance]
    public var enemies: [EnemyState]
    public var hp: Int
    public var maxHP: Int
    public var block = 0
    public var fate: Int
    public var goldGained = 0
    public var turn = 0
    public var respinsLeft = 0
    public var nudgesLeft = 0
    public var held: Set<Int> = []
    public var phase: BattlePhase = .player
    public var target = 0
    public var arcana: Set<ArcanaID>
    public var allies: [AllyInstance]
    /// Summons since the last golden/starborn one (raises the odds: no endless bad luck).
    public var summonPity: Int?
    public static let maxSquad = 6
    public var omen: OmenModifiers
    public var pendingHex = 0
    public var ultArmed: UltimateKind?
    public var evolvedInto: [Int: String] = [:]
    public var evolveProgress: [Int: Int] = [:]
    public var events: [BattleEvent] = []
    public var damageDealt = 0
    /// The act's number scale (1, 10, 100), from the enemies on the field.
    public var numberScale: Int { Balance.scale(enemies.first?.def.act ?? 1) }
    public var biggestHit = 0
    public var combosMade = 0
    public var ultimatesUsed = 0
    public var rng: SeededRNG
    /// The cell Luck rewrote on the last spin (the UI flashes it). nil when Luck did not fire.
    public var luckyCell: Cell? = nil
    /// The opening fight of a brand-new player's first run (1.0.2). Its second spin is set up so that one nudge
    /// completes a line across the whole reel: the first big number comes from the player's own hand.
    public var opener = false
    /// The column whose nudge («up»: the symbol above comes in) completes the staged line. nil when nothing is staged
    /// or the player has already moved the reel. The app points the nudge lesson at it.
    public var stagedNudge: Int? = nil
    var nextEnemyID = 0
    var nextInstanceID: Int

    public static let fateMax = 100
    /// The Hermit's bonus applies while the permanent bag has at most this many symbols.
    public static let hermitMaxBag = 14

    public init(hero: HeroID, bag: [SymbolInstance], encounter: Encounter, hp: Int, maxHP: Int, fate: Int,
                cols: Int, rows: Int, arcana: Set<ArcanaID>, allies: [AllyInstance], omen: OmenModifiers, rng: SeededRNG) {
        self.hero = hero; self.bag = bag; self.hp = hp; self.maxHP = maxHP; self.fate = fate
        self.reel = Reel(cols: cols, rows: rows); self.arcana = arcana; self.allies = allies; self.omen = omen; self.rng = rng
        self.enemies = []
        nextInstanceID = (bag.map(\.id).max() ?? 0) + 10_000
        for id in encounter.enemies { addEnemy(id) }
        target = enemies.first?.id ?? 0
        for i in bag where Catalog.symbol(i.defID).evolve != nil { evolveProgress[i.id] = i.evolveProgress }
        startTurn()
    }

    // MARK: Queries

    public var ultReady: Bool { fate >= Self.fateMax && ultArmed == nil }
    public var aliveEnemies: [EnemyState] { enemies.filter(\.isAlive) }
    public var heroDef: HeroDef { Heroes.hero(hero) }

    public func modifiers() -> ResolveModifiers {
        var m = ResolveModifiers()
        if arcana.contains(.magician) { m.minLine = 2 }
        if arcana.contains(.empress) { m.tagMultiplier[.nature] = 1.5; m.tagMultiplier[.potion] = 1.5 }
        if arcana.contains(.emperor) { m.tagMultiplier[.shield] = 1.5 }
        if arcana.contains(.chariot) { m.tagMultiplier[.blade] = (m.tagMultiplier[.blade] ?? 1) * 1.3 }
        if arcana.contains(.strength) { m.tagFlat[.blade] = Effect(damage: 1); m.tagFlat[.blunt] = Effect(damage: 1) }
        if arcana.contains(.hermit), bag.filter({ !$0.temporary }).count <= Self.hermitMaxBag { m.globalMultiplier *= 1.25 }
        if arcana.contains(.tower) { m.tagMultiplier[.explosive] = 2 }
        if arcana.contains(.star) { m.fateMultiplier = 1.5 }
        func mul(_ t: Tag, _ k: Double) { m.tagMultiplier[t] = (m.tagMultiplier[t] ?? 1) * k }
        if arcana.contains(.hierophant) { mul(.holy, 1.5); mul(.celestial, 1.5) }
        if arcana.contains(.hangedMan) { mul(.ice, 1.5); mul(.lightning, 1.5) }
        if arcana.contains(.judgement) { mul(.arrow, 1.5); mul(.rune, 1.5) }
        if arcana.contains(.lovers) { mul(.gem, 1.5); mul(.gold, 1.5) }
        if arcana.contains(.death) { mul(.bone, 1.5) }
        if arcana.contains(.sun) { mul(.fire, 1.5); m.fateMultiplier *= 1.25 }
        if arcana.contains(.temperance) { m.tagFlat[.potion] = Effect(heal: 2) }
        if arcana.contains(.devil) { m.globalMultiplier *= 1.4 }
        if arcana.contains(.world) { m.globalMultiplier *= 1.1 }
        switch ultArmed {
        case .coven?: m.tagMultiplier[.fire] = (m.tagMultiplier[.fire] ?? 1) * 3; m.tagMultiplier[.poison] = (m.tagMultiplier[.poison] ?? 1) * 3
        case .harvest?: m.tagMultiplier[.bone] = (m.tagMultiplier[.bone] ?? 1) * 3
        case .magnumOpus?: m.globalMultiplier *= 1.5
        default: break
        }
        return m
    }

    /// What the current reel would do if committed now (the UI shows this live while the player holds/nudges).
    public var preview: SpinResult { Resolver.resolve(reel, mods: modifiers()) }

    // MARK: Player actions

    public mutating func toggleHold(_ col: Int) {
        guard phase == .player, col >= 0, col < reel.cols else { return }
        if held.contains(col) { held.remove(col) } else if held.count < reel.cols - 1 { held.insert(col) }
    }

    /// Luck: lucky symbols in the bag, the rogue's knack and two arcana. Each point is a 6% chance
    /// per spin (max 60%) that a near-line (two of a kind with a gap) is completed.
    public var luck: Int {
        var l = bag.filter { Catalog.symbol($0.defID).tags.contains(.luck) }.count
        if hero == .rogue { l += 2 }
        if arcana.contains(.wheel) { l += 2 }
        if arcana.contains(.star) { l += 1 }
        if arcana.contains(.moon) { l += 3 }
        return min(10, l)
    }
    public static func luckChance(_ luck: Int) -> Double { min(0.6, Double(max(0, luck)) * 0.06) }

    mutating func applyLuck() {
        luckyCell = nil
        guard luck > 0, rng.chance(Self.luckChance(luck)) else { return }
        let base = Resolver.resolve(reel, mods: modifiers()).combos.count
        var options: [(Cell, SymbolInstance)] = []
        for r in 0..<reel.rows {
            for c0 in 0...(max(0, reel.cols - 3)) where reel.cols >= 3 {
                let w = (c0..<c0 + 3).map { Cell($0, r) }
                let defs = w.map { Catalog.symbol(reel.at($0).defID) }
                for gap in 0..<3 {
                    let others = (0..<3).filter { $0 != gap }
                    let a = defs[others[0]], b = defs[others[1]]
                    guard !a.isCurse, a.family == b.family, defs[gap].family != a.family,
                          !held.contains(w[gap].col) else { continue }
                    options.append((w[gap], reel.at(w[others[0]])))
                }
            }
        }
        for (cell, src) in rng.shuffled(options) {
            var trial = reel
            trial.replace(cell, with: SymbolInstance(id: nextInstanceID + 1, defID: src.defID, temporary: true))
            if Resolver.resolve(trial, mods: modifiers()).combos.count > base {
                nextInstanceID += 1
                reel = trial
                luckyCell = cell
                return
            }
        }
    }

    /// Respin every column that is not held.
    @discardableResult
    public mutating func respin() -> Bool {
        guard phase == .player, respinsLeft > 0 else { return false }
        respinsLeft -= 1
        reel.spin(columns: (0..<reel.cols).filter { !held.contains($0) }, bag: bag, rng: &rng)
        stagedNudge = nil
        applyHex()
        applyLuck()
        return true
    }

    @discardableResult
    public mutating func nudge(col: Int, up: Bool) -> Bool {
        guard phase == .player, nudgesLeft > 0, reel.nudge(col: col, up: up) else { return false }
        nudgesLeft -= 1
        stagedNudge = nil
        return true
    }

    public mutating func setTarget(_ enemyID: Int) {
        if enemies.contains(where: { $0.id == enemyID && $0.isAlive }) { target = enemyID }
    }

    /// Spend a full Fate meter. Some ultimates change the reel right away so the player sees it.
    @discardableResult
    public mutating func armUltimate() -> Bool {
        guard phase == .player, ultReady else { return false }
        fate = 0
        ultimatesUsed += 1
        let kind = heroDef.ultimate
        ultArmed = kind
        events = [.ultimate(kind)]
        switch kind {
        case .allIn:
            var tries = 0
            while Resolver.resolve(reel, mods: modifiers()).combos.isEmpty && tries < 5 {
                reel.spin(columns: (0..<reel.cols).filter { !held.contains($0) }, bag: bag.filter { !Catalog.symbol($0.defID).isCurse }, rng: &rng)
                tries += 1
            }
        case .magnumOpus:
            for c in reel.cells where Catalog.symbol(reel.at(c).defID).isCurse {
                nextInstanceID += 1
                reel.replace(c, with: SymbolInstance(id: nextInstanceID, defID: "potion", temporary: true))
            }
        default: break
        }
        return true
    }

    /// Summon or merge: same unit below ★★★ levels up; otherwise a new member joins (rarity roll with pity);
    /// a full squad turns the call into fate.
    mutating func summon(_ id: AllyID) {
        if let k = allies.firstIndex(where: { $0.id == id && $0.level < 3 }) {
            allies[k].level += 1
            events.append(.summon(id, level: allies[k].level, rarity: allies[k].rarity ?? 0, new: false))
            return
        }
        guard allies.count < Self.maxSquad else {
            fate = min(Self.fateMax, fate + 6)
            events.append(.summon(id, level: 0, rarity: 0, new: false))
            return
        }
        let p = summonPity ?? 0
        let roll = Double(rng.int(10_000)) / 10_000
        let rarity = roll < 0.005 + 0.002 * Double(p) ? 2 : (roll < 0.05 + 0.015 * Double(p) ? 1 : 0)
        summonPity = rarity > 0 ? 0 : p + 1
        allies.append(AllyInstance(id: id, level: 1, rarity: rarity == 0 ? nil : rarity))
        events.append(.summon(id, level: 1, rarity: rarity, new: true))
    }

    /// Lock in the reel: the symbols fire, allies act, then enemies act.
    public mutating func commit() {
        guard phase == .player else { return }
        events = []
        let result = preview
        var total = result.total
        switch ultArmed {
        case .oath?: total.damage *= 2; total.aoe *= 2; total.block += 20
        case .allIn?: total.gold *= 3
        default: break
        }
        for combo in result.combos { events.append(.combo(combo)) }
        for s in result.setsFired { events.append(.setBonus(s)) }
        combosMade += result.combos.count

        // Player side.
        // Justice turns the price of power into power: self-damage hits the enemy instead.
        if arcana.contains(.justice) { total.damage += total.selfDamage }
        let selfHurt = arcana.contains(.justice) ? 0 : total.selfDamage
        if selfHurt > 0 { hp -= selfHurt; events.append(.selfHurt(selfHurt)) }
        block += total.block
        let healed = min(maxHP - hp, total.heal)
        hp += max(0, healed)
        goldGained += total.gold
        // A turn with no line still feeds the machine a little: dry spins bring the ultimate closer.
        if result.combos.isEmpty { total.fate += Self.dryFate }
        fate = min(Self.fateMax, fate + total.fate)
        events.append(.playerGain(block: total.block, heal: max(0, healed), gold: total.gold, fate: total.fate))

        // Damage.
        let before = damageDealt
        if total.damage > 0 { hitTarget(total.damage) }
        if total.aoe > 0 { hitAll(total.aoe) }
        applyStatus(poison: total.poison, burn: total.burn, weaken: total.weaken)

        // Summons: a line of a unit's symbol calls it to the field, or merges into the one already there.
        for combo in result.combos { if let a = AllyID.summoned(by: combo.family) { summon(a) } }

        // Squad.
        var comboTags = Set<Tag>()
        for combo in result.combos { for c in combo.cells { comboTags.formUnion(Catalog.symbol(reel.at(c).defID).tags) } }
        for a in allies where !aliveEnemies.isEmpty {
            let e = a.effect(squad: allies.count)
            let twice = comboTags.contains(a.id.comboTag)
            events.append(.allyAct(a.id, twice: twice))
            for _ in 0..<(twice ? 2 : 1) {
                if e.damage > 0 { hitTarget(e.damage) }
                if e.aoe > 0 { hitAll(e.aoe) }
                block += e.block
                let h = min(maxHP - hp, e.heal); hp += max(0, h)
                applyStatus(poison: e.poison, burn: e.burn, weaken: e.weaken)
                if e.fate > 0 { fate = min(Self.fateMax, fate + e.fate) }
                goldGained += e.gold
                if e.selfDamage > 0 { hp = max(1, hp - e.selfDamage) }   // Berserker's price never kills you on its own
            }
        }
        if ultArmed == .harvest { let h = min(maxHP - hp, (damageDealt - before) / 2 / numberScale, maxHP * 3 / 10); hp += max(0, h) }
        biggestHit = max(biggestHit, damageDealt - before)
        if arcana.contains(.priestess) { hp = min(maxHP, hp + 2) }

        // Evolution.
        for id in result.evolveTicks {
            guard let inst = bag.first(where: { $0.id == id }), let ev = Catalog.symbol(inst.defID).evolve else { continue }
            let p = (evolveProgress[id] ?? 0) + 1
            if p >= ev.times {
                evolveProgress[id] = 0
                evolvedInto[id] = ev.into
                if let k = bag.firstIndex(where: { $0.id == id }) { bag[k].defID = ev.into; bag[k].evolveProgress = 0 }
                events.append(.evolved(instance: id, into: ev.into))
            } else { evolveProgress[id] = p }
        }

        // Burn ticks at the end of the player's turn.
        for k in enemies.indices where enemies[k].isAlive && enemies[k].burn > 0 {
            let b = enemies[k].burn, dealt = b * Balance.scale(enemies[k].def.act)
            enemies[k].hp -= dealt; damageDealt += dealt
            enemies[k].burn = b / 2
            events.append(.burnTick(enemy: enemies[k].id, amount: dealt))
            if !enemies[k].isAlive { events.append(.enemyDied(enemies[k].id)); deathHeal() }
        }
        ultArmed = nil
        pendingHex = 0
        // A strike that kills the last enemy wins, even if self damage took the hero to 0 on the same spin.
        if aliveEnemies.isEmpty { hp = max(1, hp); phase = .won; return }
        if hp <= 0 { hp = 0; phase = .lost; return }
        enemyTurn()
        if hp <= 0 { hp = 0; phase = .lost; return }
        if aliveEnemies.isEmpty { phase = .won; return }
        startTurn()
    }

    // MARK: Internals

    /// Death arcana: every kill heals 4.
    mutating func deathHeal() { if arcana.contains(.death) { hp = min(maxHP, hp + 4) } }

    mutating func startTurn() {
        turn += 1
        block = (turn == 1 && arcana.contains(.emperor)) ? 10 : 0
        held = []
        respinsLeft = 1 + (arcana.contains(.fool) ? 1 : 0) + (arcana.contains(.world) ? 1 : 0)
        nudgesLeft = 1 + (arcana.contains(.wheel) ? 1 : 0) + (arcana.contains(.world) ? 1 : 0)
        if arcana.contains(.devil), turn > 1 { hp = max(1, hp - 2) }
        reel.spinAll(bag: bag, rng: &rng)
        applyHex()
        applyLuck()
        stagedNudge = nil
        if opener, turn == 2 { stageOpener() }
        let p = preview
        respinsLeft += p.extraHolds
        nudgesLeft += p.extraNudges
        if !enemies.contains(where: { $0.id == target && $0.isAlive }) { target = aliveEnemies.first?.id ?? 0 }
    }

    /// Sets the middle row to the bag's most common family with a hole in the middle column, and puts the missing
    /// symbol right above the hole. Only symbols from the player's own bag are used, as in any spin.
    mutating func stageOpener() {
        guard reel.cols >= 3, reel.rows >= 2, nudgesLeft > 0 else { return }
        var byFamily: [String: [SymbolInstance]] = [:]
        for s in bag {
            let d = Catalog.symbol(s.defID)
            if !d.isCurse { byFamily[d.family, default: []].append(s) }
        }
        guard let best = byFamily.max(by: { ($0.value.count, $1.key) < ($1.value.count, $0.key) }) else { return }
        let line = best.value
        let row = reel.rows / 2, gap = reel.cols / 2
        guard row >= 1 else { return }
        func fullRow(_ r: Reel) -> Bool {
            Resolver.resolve(r, mods: modifiers()).combos.contains { !$0.isColumn && $0.cells.count >= r.cols }
        }
        // The hole takes a symbol of another family. Some symbols join any line, so each candidate is checked:
        // no full row before the nudge, a full row after it. If none fits, the spin stays as it fell.
        var tried: Set<String> = []
        for other in bag where !Catalog.symbol(other.defID).isCurse && Catalog.symbol(other.defID).family != best.key {
            guard tried.insert(other.defID).inserted else { continue }
            var staged = reel
            for c in 0..<staged.cols {
                if c == gap {
                    staged.replace(Cell(c, row), with: other)
                    staged.replace(Cell(c, row - 1), with: line[c % line.count])
                } else {
                    staged.replace(Cell(c, row), with: line[c % line.count])
                }
            }
            var after = staged
            guard !fullRow(staged), after.nudge(col: gap, up: true), fullRow(after) else { continue }
            reel = staged
            luckyCell = nil
            stagedNudge = gap
            return
        }
    }

    mutating func applyHex() {
        guard pendingHex > 0 else { return }
        let free = reel.cells.filter { !held.contains($0.col) && !Catalog.symbol(reel.at($0).defID).isCurse }
        for c in rng.shuffled(free).prefix(pendingHex) {
            nextInstanceID += 1
            reel.replace(c, with: SymbolInstance(id: nextInstanceID, defID: rng.chance(0.5) ? "curse_chain" : "curse_eye", temporary: true))
        }
    }

    mutating func addEnemy(_ id: String) {
        let d = Bestiary.enemy(id)
        let tierMult: Double = d.tier == .boss ? omen.bossHP * Balance.bossShare(d.act) : d.tier == .elite ? omen.eliteHP : 1
        let hp = Int((Double(rng.int(in: d.hp)) * Balance.hp(d.act) * omen.enemyHP * tierMult).rounded()) * Balance.scale(d.act)
        nextEnemyID += 1
        let intent = Self.intent(d, step: 0, phase2: false)
        enemies.append(EnemyState(id: nextEnemyID, defID: id, hp: hp, maxHP: hp, intent: intent))
    }

    static func scaled(_ v: Int, _ k: Double) -> Int { Int((Double(v) * k).rounded()) }

    static func intent(_ d: EnemyDef, step: Int, phase2: Bool) -> Intent {
        if phase2, !d.phase2.isEmpty { return d.phase2[step % d.phase2.count] }
        if step < d.opening.count { return d.opening[step] }
        return d.pattern[(step - d.opening.count) % d.pattern.count]
    }

    mutating func hitTarget(_ amount: Int) {
        if !enemies.contains(where: { $0.id == target && $0.isAlive }) { target = aliveEnemies.first?.id ?? 0 }
        guard let k = enemies.firstIndex(where: { $0.id == target && $0.isAlive }) else { return }
        hit(k, amount, aoe: false)
    }

    mutating func hitAll(_ amount: Int) {
        for k in enemies.indices where enemies[k].isAlive { hit(k, amount, aoe: true) }
    }

    mutating func hit(_ k: Int, _ raw: Int, aoe: Bool) {
        let amount = raw * Balance.scale(enemies[k].def.act)
        let blocked = min(enemies[k].block, amount)
        enemies[k].block -= blocked
        let dealt = amount - blocked
        let overkill = max(0, dealt - enemies[k].hp)
        enemies[k].hp -= dealt
        damageDealt += dealt - overkill
        events.append(.hit(enemy: enemies[k].id, amount: dealt, blocked: blocked, aoe: aoe))
        if !enemies[k].isAlive {
            events.append(.enemyDied(enemies[k].id))
            deathHeal()
            if overkill >= 10 * Balance.scale(enemies[k].def.act) { events.append(.overkill(overkill)) }
        }
    }

    mutating func applyStatus(poison: Int, burn: Int, weaken: Int) {
        guard poison + burn + weaken > 0 else { return }
        if !enemies.contains(where: { $0.id == target && $0.isAlive }) { target = aliveEnemies.first?.id ?? 0 }
        guard let k = enemies.firstIndex(where: { $0.id == target && $0.isAlive }) else { return }
        enemies[k].poison += poison; enemies[k].burn += burn; enemies[k].weaken += weaken
        events.append(.statusApplied(enemy: enemies[k].id, poison: poison, burn: burn, weaken: weaken))
    }

    /// The turn enemies start to enrage in this fight (bosses later).
    public var enrageTurn: Int {
        if let boss = enemies.first(where: { $0.def.tier == .boss }) { return Balance.bossEnrageTurn(boss.def.act) }
        return Balance.enrageTurn
    }
    /// Enemy damage multiplier from the fight cap: 1 before `enrageTurn`, then +0.2 every turn.
    public var enrage: Double { turn < enrageTurn ? 1 : 1 + 0.2 * Double(turn - enrageTurn + 1) }

    mutating func damagePlayer(_ raw: Int, from enemy: Int) {
        let src = enemies.first { $0.id == enemy }?.def
        let act = src?.act ?? 1
        let bossK = src?.tier == .boss ? Balance.bossDamage(act) : 1
        let amount = max(0, Int((Double(raw) * Balance.damage(act) * omen.enemyDamage * bossK * enrage).rounded()))
        let blocked = min(block, amount)
        block -= blocked
        hp -= amount - blocked
        events.append(.enemyAttack(enemy: enemy, amount: amount - blocked, blocked: blocked))
    }

    mutating func enemyTurn() {
        var k = 0
        while k < enemies.count {
            defer { k += 1 }
            guard enemies[k].isAlive else { continue }
            enemies[k].block = 0
            if enemies[k].poison > 0 {
                let p = enemies[k].poison * Balance.scale(enemies[k].def.act)
                enemies[k].hp -= p; damageDealt += p; enemies[k].poison -= 1
                events.append(.poisonTick(enemy: enemies[k].id, amount: p))
                if !enemies[k].isAlive { events.append(.enemyDied(enemies[k].id)); continue }
            }
            let e = enemies[k]
            let it = e.intent
            switch it.kind {
            case .attack, .attackBlock:
                var weak = e.weaken
                for _ in 0..<max(1, it.times) {
                    let dmg = max(0, it.value + e.strength - weak); weak = 0
                    damagePlayer(dmg, from: e.id)
                    if hp <= 0 { break }
                }
                enemies[k].weaken = 0
                if it.kind == .attackBlock { let v = Self.scaled(it.value, Balance.block(e.def.act)) * Balance.scale(e.def.act); enemies[k].block += v; events.append(.enemyBlock(enemy: e.id, amount: v)) }
            case .block: let v = Self.scaled(it.value, Balance.block(e.def.act)) * Balance.scale(e.def.act); enemies[k].block += v; events.append(.enemyBlock(enemy: e.id, amount: v))
            case .buff: enemies[k].strength += it.value; events.append(.enemyBuff(enemy: e.id, amount: it.value))
            case .heal:
                let h = min(e.maxHP - e.hp, Self.scaled(it.value, Balance.heal(e.def.act)) * Balance.scale(e.def.act)); enemies[k].hp += h; events.append(.enemyHeal(enemy: e.id, amount: h))
            case .curse:
                for i in 0..<it.value {
                    nextInstanceID += 1
                    bag.append(SymbolInstance(id: nextInstanceID, defID: i % 2 == 0 ? "curse_chain" : "curse_eye", temporary: true))
                }
                events.append(.cursesAdded(it.value))
            case .hex: pendingHex += it.value; events.append(.hexed(it.value))
            case .drain: let d = min(fate, it.value); fate -= d; events.append(.fateDrained(d))
            case .summon:
                if aliveEnemies.count < 4, let s = it.summon { addEnemy(s); events.append(.summoned(nextEnemyID)) }
            }
            if hp <= 0 { return }
            // Next intent (bosses enter phase 2 below half HP).
            let d = enemies[k].def
            if !enemies[k].inPhase2, !d.phase2.isEmpty, enemies[k].hp * 2 < enemies[k].maxHP {
                enemies[k].inPhase2 = true; enemies[k].step = 0
                events.append(.phase2(enemy: enemies[k].id))
            } else { enemies[k].step += 1 }
            enemies[k].intent = Self.intent(d, step: enemies[k].step, phase2: enemies[k].inPhase2)
        }
        // A hex lands on every spin of the next turn (respins too), then wears off at commit.
    }
}
