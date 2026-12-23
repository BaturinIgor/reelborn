public struct RewardOffer: Codable, Equatable {
    public var gold: Int
    public var symbols: [String]
    public var arcana: ArcanaID?
    public var ally: AllyID?
    /// Elites and bosses offer two arcana: the player keeps one (`arcana` is the first choice).
    public var arcanaAlt: ArcanaID? = nil
    public var taken = false
}

public enum ShopKind: Codable, Equatable {
    case symbol(String)
    case arcana(ArcanaID)
    case ally(AllyID)
    case heal(Int)
    case remove
}

public struct ShopItem: Codable, Equatable {
    public var kind: ShopKind
    public var price: Int
    public var sold = false
}

public enum Screen: Codable, Equatable {
    case map
    case battle
    case reward
    case shop
    case rest
    case forge
    case event(String)
    case treasure(ArcanaID?, gold: Int)
    case victory
    case defeat
}

/// Totals that feed the run summary, milestones and the codex.
public struct RunStats: Codable, Equatable {
    public var battlesWon = 0
    public var elitesWon = 0
    public var bossesWon = 0
    public var turns = 0
    public var nodesVisited = 0
    public var damage = 0
    public var biggestHit = 0
    public var combos = 0
    public var goldEarned = 0
    public var evolutions = 0
    public var ultimates = 0
    public var cursesRemoved = 0
    public var kills = 0
    public var oneTurnWins = 0
    public var enemiesMet: Set<String> = []
    public var symbolsOwned: Set<String> = []
    public init() {}
}

/// Bonuses from the meta constellation, applied when a run starts.
public struct RunStartBonus: Codable, Equatable {
    public var maxHP = 0
    public var gold = 0
    public var fate = 0
    public var extraSymbols: [String] = []
    public var arcana: [ArcanaID] = []
    public var ally: AllyID?
    public var shopDiscount = 0.0
    public var restHealBonus = 0
    public var removeStarting = 0
    /// Extra starting level for the constellation ally (star 14).
    public var allyLevel = 0
    /// Achievement arcana the player has earned; they join the run's arcana pool.
    public var unlockedArcana: [ArcanaID] = []
    public init() {}
}

public struct RunState: Codable, Equatable {
    /// Save format version (see `SaveSchema`). Decoding fills missing fields with defaults (SaveCompat.swift).
    public var schemaVersion = SaveSchema.current
    public var hero: HeroID
    public var seed: UInt64
    public var omenLevel: Int
    public var hp: Int
    public var maxHP: Int
    public var gold: Int
    public var fate: Int
    public var bag: [SymbolInstance]
    public var arcana: [ArcanaID]
    public var allies: [AllyInstance]
    public var cols = 5
    public var rows = 3
    public var act = 1
    public var map: ActMap
    public var position: Int?
    /// Nodes entered this act, in order (the lit path on the map).
    public var trail: [Int] = []
    /// Index of a ★★★ ally waiting for its class choice (shown on the reward screen).
    public var promotion: Int?
    public var summonPity: Int?
    public var screen: Screen = .map
    public var battle: Battle?
    public var reward: RewardOffer?
    public var shop: [ShopItem] = []
    public var removePrice = 50
    public var forgeUsed = false
    public var expansions = 0
    public var bonus: RunStartBonus
    /// True for a brand-new player's first run (the app passes `Profile.isFirstRun`): its opening fight is shorter
    /// (`Balance.firstFightHP`). Old saves load as false.
    public var firstRun = false
    public var stats = RunStats()
    public var rng: SeededRNG
    var nextID = 1
    var seenEvents: [String] = []

    public static let maxCols = 6
    public static let maxRows = 4
    /// The bag never shrinks below this many non-curse symbols (shop removal, events, starting-symbol talents).
    /// Curses do not count toward it, so a curse can always be removed.
    public static let minBagSize = 8
    /// Each shop removal makes the next one this much more expensive.
    public static let removePriceStep = 50

    /// Symbols in the bag that are not curses (these count toward `minBagSize`).
    public var nonCurseCount: Int { bag.filter { !Catalog.symbol($0.defID).isCurse }.count }

    /// True when at least one symbol in the bag can be removed (any curse, or a symbol above the floor).
    public var canRemoveSymbol: Bool {
        nonCurseCount > Self.minBagSize || bag.contains { Catalog.symbol($0.defID).isCurse }
    }

    /// True when this symbol instance can be removed: curses always, other symbols only above the floor.
    public func canRemove(_ id: Int) -> Bool {
        guard let s = bag.first(where: { $0.id == id }) else { return false }
        return Catalog.symbol(s.defID).isCurse || nonCurseCount > Self.minBagSize
    }

    /// Old saves can lose symbols that no longer exist. A bag under the floor is topped up
    /// from the hero's starting bag so a fight can always spin.
    public mutating func refillBagIfNeeded() {
        let start = Heroes.hero(hero).startingBag
        guard nonCurseCount < Self.minBagSize, !start.isEmpty else { return }
        let target = max(Self.minBagSize, start.count)
        var k = 0
        while nonCurseCount < target && k < target * 2 {
            addSymbol(start[k % start.count])
            k += 1
        }
    }

    public init(hero: HeroID, seed: UInt64, omen: Int = 0, bonus: RunStartBonus = RunStartBonus(), firstRun: Bool = false) {
        let h = Heroes.hero(hero)
        self.hero = hero; self.seed = seed; self.omenLevel = omen; self.bonus = bonus; self.firstRun = firstRun
        var r = SeededRNG(seed: seed)
        var mapRNG = r.fork()
        self.map = ActMap.generate(act: 1, rng: &mapRNG)
        self.rng = r
        maxHP = h.maxHP + (Heroes.hpOffset[hero] ?? 0) + bonus.maxHP - (omen >= 9 ? 5 : 0)
        hp = maxHP
        gold = h.startingGold + bonus.gold
        fate = bonus.fate
        bag = []; arcana = bonus.arcana; allies = bonus.ally.map { [AllyInstance(id: $0, level: min(3, 1 + bonus.allyLevel))] } ?? []
        var start = h.startingBag
        for _ in 0..<max(0, min(bonus.removeStarting, 2)) where start.count > Self.minBagSize {
            // Drop a copy of the most common starter, never the hero's one-of-a-kind signature symbol.
            let counts = Dictionary(start.map { ($0, 1) }, uniquingKeysWith: +)
            if let common = counts.max(by: { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) })?.key,
               let i = start.lastIndex(of: common) { start.remove(at: i) }
        }
        for s in start + bonus.extraSymbols { addSymbol(s) }
        if omen >= 12 { addSymbol("curse_chain") }
        for s in bag { stats.symbolsOwned.insert(s.defID) }
    }

    // MARK: Map

    public var availableNodes: [MapNode] {
        guard screen == .map else { return [] }
        if let p = position { return map.node(p).next.map { map.node($0) } }
        return map.floor(0)
    }

    public var currentFloor: Int { position.map { map.node($0).floor } ?? -1 }

    public mutating func enter(_ nodeID: Int) {
        guard availableNodes.contains(where: { $0.id == nodeID }) else { return }
        position = nodeID
        trail.append(nodeID)
        stats.nodesVisited += 1
        let node = map.node(nodeID)
        switch node.kind {
        case .fight:
            // The opening fight of a first-ever run is shorter; the encounter roll itself does not change.
            let opener = firstRun && act == 1 && node.floor == 0
            startBattle(Self.pickEncounter(act: act, tier: .normal, easy: node.floor < 3, rng: &rng), enemyHP: opener ? Balance.firstFightHP : 1)
            battle?.opener = opener
        case .elite: startBattle(Self.pickEncounter(act: act, tier: .elite, easy: false, rng: &rng))
        case .boss:
            // A first-ever run always ends on the Bone Oracle: the prologue and his last words set up the Weaver.
            if firstRun && act == 1, let e = Bestiary.encounters.first(where: { $0.enemies == ["boss_bone_oracle"] }) { startBattle(e) }
            else { startBattle(Self.pickEncounter(act: act, tier: .boss, easy: false, rng: &rng)) }
        case .event:
            let pool = Events.all.map(\.id).filter { !seenEvents.contains($0) }
            guard let e = rng.pick(pool.isEmpty ? Events.all.map(\.id) : pool) else { screen = .map; return }
            seenEvents.append(e)
            screen = .event(e)
        case .shop: makeShop(); screen = .shop
        case .rest: screen = .rest
        case .forge: forgeUsed = false; screen = .forge
        case .treasure:
            let a = randomArcana(minRarity: .common)
            if let a { arcana.append(a) }
            let g = 25 + 10 * act
            gold += g; stats.goldEarned += g
            screen = .treasure(a, gold: g)
        }
    }

    static func pickEncounter(act: Int, tier: EnemyTier, easy: Bool, rng: inout SeededRNG) -> Encounter {
        if let e = rng.pick(Bestiary.encounters(act: act, tier: tier, easy: easy)) { return e }
        // No encounter for this act/tier (data error): fall back to any normal fight rather than crash.
        if let e = rng.pick(Bestiary.encounters(act: act, tier: .normal, easy: easy)) { return e }
        return rng.pick(Bestiary.encounters) ?? Bestiary.encounters[0]
    }

    // MARK: Battle

    /// `enemyHP` scales every enemy of this one fight (1 = normal), on top of the omen.
    mutating func startBattle(_ e: Encounter, enemyHP: Double = 1) {
        for id in e.enemies { stats.enemiesMet.insert(id) }
        var omen = OmenModifiers(level: omenLevel)
        omen.enemyHP *= enemyHP
        battle = Battle(hero: hero, bag: bag, encounter: e, hp: hp, maxHP: maxHP, fate: fate, cols: cols, rows: rows,
                        arcana: Set(arcana), allies: allies, omen: omen, rng: rng.fork())
        battle?.summonPity = summonPity
        screen = .battle
    }

    /// Call when `battle.phase` is won or lost.
    public mutating func finishBattle() {
        guard let b = battle, b.phase != .player else { return }
        stats.turns += b.turn
        stats.damage += b.damageDealt
        stats.biggestHit = max(stats.biggestHit, b.biggestHit)
        stats.combos += b.combosMade
        stats.kills += b.enemies.filter { !$0.isAlive }.count
        stats.evolutions += b.evolvedInto.count
        stats.ultimates += b.ultimatesUsed
        battle = nil
        if b.phase == .lost { hp = 0; screen = .defeat; return }
        if b.turn == 1 { stats.oneTurnWins += 1 }
        hp = max(1, b.hp)
        fate = b.fate
        allies = b.allies
        summonPity = b.summonPity
        promotion = allies.firstIndex { $0.level >= 3 && $0.cls == nil }
        gold += b.goldGained; stats.goldEarned += b.goldGained
        // Keep permanent symbols (with evolution progress), drop battle curses.
        bag = b.bag.filter { !$0.temporary }.map { s in
            var s = s
            if let p = b.evolveProgress[s.id] { s.evolveProgress = p }
            return s
        }
        for s in bag { stats.symbolsOwned.insert(s.defID) }
        let kind = position.map { map.node($0).kind } ?? .fight
        stats.battlesWon += 1
        if kind == .elite { stats.elitesWon += 1 }
        if kind == .boss { stats.bossesWon += 1 }
        // The last boss ends the run: no reward to pick, straight to the victory.
        if kind == .boss && act >= 3 { reward = nil; screen = .victory; return }
        reward = makeReward(kind)
        screen = .reward
    }

    // MARK: Screenshot / QA helpers

    /// Jumps straight into the first node of `kind` (CI screenshots and QA only).
    public mutating func debugEnter(_ kind: NodeKind) {
        guard let target = map.nodes.first(where: { $0.kind == kind && $0.floor > 0 }) ?? map.nodes.first(where: { $0.kind == kind }) else { return }
        battle = nil
        screen = .map
        position = map.nodes.first { $0.next.contains(target.id) }?.id
        enter(target.id)
    }

    /// Starts the boss fight against one named boss (CI screenshots and QA only).
    public mutating func debugBoss(_ id: String) {
        guard let e = Bestiary.encounters.first(where: { $0.enemies == [id] }) else { return }
        battle = nil
        screen = .map
        startBattle(e)
    }

    /// Shows the reward screen of a won fight of `kind` (CI screenshots and QA only).
    public mutating func debugReward(_ kind: NodeKind) {
        battle = nil
        reward = makeReward(kind)
        screen = .reward
    }

    mutating func makeReward(_ kind: NodeKind) -> RewardOffer {
        let actMult = 1 + 0.5 * Double(act - 1)
        let base: Int = kind == .boss ? 90 : kind == .elite ? 35 : rng.int(in: 12...20)
        let g = Int(Double(base) * actMult * (omenLevel >= 14 ? 0.9 : 1))
        let minRarity: Rarity = kind == .boss ? .rare : kind == .elite ? .uncommon : .common
        var symbols: [String] = []
        for _ in 0..<3 {
            if let s = randomSymbol(minRarity: minRarity, excluding: symbols) { symbols.append(s) }
        }
        let a: ArcanaID? = (kind == .elite || kind == .boss) ? randomArcana(minRarity: .common) : nil
        let alt: ArcanaID? = a.flatMap { randomArcana(minRarity: .common, excluding: [$0]) }
        let ally: AllyID? = (kind == .elite && allies.count < Battle.maxSquad && rng.chance(0.25)) ? randomAlly() : nil
        return RewardOffer(gold: g, symbols: symbols, arcana: a, ally: ally, arcanaAlt: alt)
    }

    /// Take the gold, arcana and ally, plus at most one symbol (nil = skip the symbol).
    public mutating func takeReward(symbol: String?, arcana pick: ArcanaID? = nil) {
        guard screen == .reward, var r = reward, !r.taken else { return }
        gold += r.gold; stats.goldEarned += r.gold
        let chosen = (pick != nil && (pick == r.arcana || pick == r.arcanaAlt)) ? pick : r.arcana
        if let a = chosen, !arcana.contains(a) { arcana.append(a) }
        if let al = r.ally {
            // A full party turns the ally into gold instead of losing it.
            if allies.count < Battle.maxSquad { allies.append(AllyInstance(id: al)) } else { gold += 40; stats.goldEarned += 40 }
        }
        if let s = symbol, r.symbols.contains(s) { addSymbol(s) }
        r.taken = true
        reward = r
        leaveNode()
    }

    // MARK: Shop / rest / forge / events

    mutating func makeShop() {
        var items: [ShopItem] = []
        let mult = (1 - bonus.shopDiscount) * (omenLevel >= 6 ? 1.1 : 1)
        func price(_ p: Int) -> Int { Int((Double(p) * mult * (0.9 + Double(rng.int(21)) / 100)).rounded()) }
        var picked: [String] = []
        for k in 0..<5 {
            if let s = randomSymbol(minRarity: k == 4 ? .uncommon : .common, excluding: picked) {
                picked.append(s); items.append(ShopItem(kind: .symbol(s), price: price(Catalog.symbol(s).rarity.shopPrice)))
            }
        }
        if let a = randomArcana(minRarity: .common) {
            items.append(ShopItem(kind: .arcana(a), price: price(a.shopPrice)))
        }
        if allies.count < Battle.maxSquad, let al = randomAlly() { items.append(ShopItem(kind: .ally(al), price: price(al.price))) }
        items.append(ShopItem(kind: .heal(20), price: price(30)))
        items.append(ShopItem(kind: .remove, price: removePrice))
        shop = items
    }

    /// Buy item `index`. For `.remove`, pass the symbol instance to remove.
    @discardableResult
    public mutating func buy(_ index: Int, removing instance: Int? = nil) -> Bool {
        guard screen == .shop, shop.indices.contains(index), !shop[index].sold, gold >= shop[index].price else { return false }
        let item = shop[index]
        switch item.kind {
        case let .symbol(s): addSymbol(s)
        case let .arcana(a): arcana.append(a)
        case let .ally(a): guard allies.count < Battle.maxSquad else { return false }; allies.append(AllyInstance(id: a))
        case let .heal(h): hp = min(maxHP, hp + h)
        case .remove:
            guard let id = instance, removeSymbol(id) else { return false }
            removePrice += Self.removePriceStep
        }
        gold -= item.price
        shop[index].sold = true
        return true
    }

    public mutating func rest(heal: Bool, upgrade instance: Int? = nil, trainAlly: Int? = nil) {
        guard screen == .rest else { return }
        if heal {
            hp = min(maxHP, hp + restHealAmount)
        } else if let id = instance, let k = bag.firstIndex(where: { $0.id == id }) {
            bag[k].level = 2
        } else if let a = trainAlly, allies.indices.contains(a) {
            allies[a].level = min(3, allies[a].level + 1)
            promotion = allies.firstIndex { $0.level >= 3 && $0.cls == nil }
        }
        leaveNode()
    }

    /// HP the campfire's "rest" option restores.
    public var restHealAmount: Int { maxHP * ((omenLevel >= 5 ? 25 : 30) + bonus.restHealBonus) / 100 }

    /// Growing the machine is a real trade: it costs max HP (Reforge stays the safe pick).
    public static let growCost = 6
    public var canExpandColumns: Bool { cols < Self.maxCols && maxHP > Self.growCost + 10 }
    public var canExpandRows: Bool { rows < Self.maxRows && maxHP > Self.growCost + 10 }

    /// Forge: upgrade one symbol, or grow the machine (+1 column or +1 row).
    public mutating func forge(upgrade instance: Int? = nil, addColumn: Bool = false, addRow: Bool = false, reforge: Int? = nil) {
        guard screen == .forge, !forgeUsed else { return }
        if let id = reforge {
            guard let k = bag.firstIndex(where: { $0.id == id }), canReforge(id) else { return }
            let d = Catalog.symbol(bag[k].defID)
            let next = Rarity(rawValue: min(Rarity.legendary.rawValue, d.rarity.rawValue + 1)) ?? .legendary
            guard let new = randomSymbol(minRarity: next, excluding: [d.id]) else { return }
            bag[k].defID = new
            forgeUsed = true
            leaveNode()
            return
        }
        if addColumn, canExpandColumns { cols += 1; expansions += 1; maxHP -= Self.growCost; hp = min(hp, maxHP) }
        else if addRow, canExpandRows { rows += 1; expansions += 1; maxHP -= Self.growCost; hp = min(hp, maxHP) }
        else if let id = instance, let k = bag.firstIndex(where: { $0.id == id }) { bag[k].level = 2 }
        else { return }
        forgeUsed = true
        leaveNode()
    }

    /// ★★★ class choice: 0 = first class, 1 = second.
    public mutating func promote(_ choice: Int) {
        guard let k = promotion, allies.indices.contains(k), allies[k].cls == nil else { promotion = nil; return }
        let pair = allies[k].id.classes
        allies[k].cls = choice == 0 ? pair.0 : pair.1
        promotion = allies.firstIndex { $0.level >= 3 && $0.cls == nil }
    }

    /// Reforge turns a plain symbol into a random one of a higher rarity (never a curse or a temporary one).
    public func canReforge(_ id: Int) -> Bool {
        guard let i = bag.first(where: { $0.id == id }) else { return false }
        let d = Catalog.symbol(i.defID)
        return !i.temporary && !d.isCurse && !d.evolvedOnly && d.rarity < .legendary
    }
    public var canReforgeAny: Bool { bag.contains { canReforge($0.id) } }

    /// Which of the Sphinx's three riddles this run hears (0–2), and the answer each one wants.
    public var sphinxRiddle: Int { Int(seed % 3) }
    public static let sphinxAnswers = ["answer_own", "answer_gold", "answer_none"]

    /// A choice is offered only if it can be paid for and would do something (no ally with a full party).
    public func canChoose(event id: String, choice: Int) -> Bool {
        guard let c = Events.event(id).choices[safe: choice], gold >= c.cost else { return false }
        if c.outcomes.contains(.allyRandom), allies.count >= Battle.maxSquad { return false }
        return true
    }

    public mutating func choose(event id: String, choice: Int) {
        guard screen == .event(id), canChoose(event: id, choice: choice), let c = Events.event(id).choices[safe: choice] else { return }
        gold -= c.cost
        if id == "sphinx", c.id.hasPrefix("answer_") {
            // Three riddles, one per run (by seed): only the answer that fits this run's riddle wins.
            let right = Self.sphinxAnswers[sphinxRiddle]
            if c.id == right { apply(.arcanaRandom); apply(.fate(20)) }
            else if c.id == "answer_none" { apply(.addCurse) } else { apply(.hp(-10)) }
            if hp <= 0 { hp = 0; screen = .defeat; return }
            leaveNode()
            return
        }
        for o in c.outcomes { apply(o) }
        // A lost gamble can be fatal (only gambles can kill; plain HP costs leave at least 1).
        if hp <= 0 { hp = 0; screen = .defeat; return }
        leaveNode()
    }

    /// `lethal`: HP loss may drop HP to 0 (used for the losing side of a gamble).
    public mutating func apply(_ o: Outcome, lethal: Bool = false) {
        switch o {
        case let .gold(g): gold = max(0, gold + g); if g > 0 { stats.goldEarned += g }
        case let .hp(d): hp = max(lethal ? 0 : 1, min(maxHP, hp + d))
        case let .hpPercent(p): hp = min(maxHP, hp + maxHP * p / 100)
        case let .maxHP(m): maxHP += m; hp += m
        case let .addSymbol(s): addSymbol(s)
        case let .addRandom(r): if let s = randomSymbol(minRarity: r, excluding: []) { addSymbol(s) }
        case .addCurse: addSymbol(rng.chance(0.5) ? "curse_chain" : "curse_eye")
        case .removeRandom:
            let pool = bag.filter { !Catalog.symbol($0.defID).isCurse }
            if nonCurseCount > Self.minBagSize, let s = rng.pick(pool) { _ = removeSymbol(s.id) }
        case let .removeCurses(n):
            // removeSymbol counts each curse it removes (stats.cursesRemoved), so do not count here too.
            for s in bag.filter({ Catalog.symbol($0.defID).isCurse }).prefix(n) { _ = removeSymbol(s.id) }
        case let .upgradeRandom(n):
            let ids = rng.shuffled(bag.filter { $0.level < 2 && !Catalog.symbol($0.defID).isCurse }.map(\.id)).prefix(n)
            for id in ids { if let k = bag.firstIndex(where: { $0.id == id }) { bag[k].level = 2 } }
        case .duplicateRandom:
            if let s = rng.pick(bag.filter { !Catalog.symbol($0.defID).isCurse }) { addSymbol(s.defID, level: s.level) }
        case .arcanaRandom:
            // Every arcana already owned: pay out gold instead, so the fee is never wasted.
            if let a = randomArcana(minRarity: .common) { arcana.append(a) } else { gold += 60; stats.goldEarned += 60 }
        case .allyRandom: if allies.count < Battle.maxSquad, let a = randomAlly() { allies.append(AllyInstance(id: a)) }
        case let .fate(f): fate = min(Battle.fateMax, fate + f)
        case let .gamble(chance, win, lose):
            if rng.chance(chance) { for x in win { apply(x) } } else { for x in lose { apply(x, lethal: true) } }
        }
    }

    /// Back to the map. After the boss: next act (or victory).
    public mutating func leaveNode() {
        guard let p = position, map.node(p).kind == .boss else { screen = .map; return }
        if act >= 3 { screen = .victory; return }
        act += 1
        var r = rng.fork()
        map = ActMap.generate(act: act, rng: &r)
        position = nil
        trail = []
        hp = min(maxHP, hp + (maxHP - hp) * 6 / 10)
        screen = .map
    }

    // MARK: Helpers

    @discardableResult
    public mutating func addSymbol(_ defID: String, level: Int = 1) -> Int {
        nextID += 1
        bag.append(SymbolInstance(id: nextID, defID: defID, level: level))
        stats.symbolsOwned.insert(defID)
        return nextID
    }

    @discardableResult
    public mutating func removeSymbol(_ id: Int) -> Bool {
        guard canRemove(id), let k = bag.firstIndex(where: { $0.id == id }) else { return false }
        if Catalog.symbol(bag[k].defID).isCurse { stats.cursesRemoved += 1 }
        bag.remove(at: k)
        return true
    }

    mutating func randomSymbol(minRarity: Rarity, excluding: [String]) -> String? {
        let pool = Catalog.rewardPool(for: hero).filter { $0.rarity >= minRarity && !excluding.contains($0.id) && !$0.isWild || ($0.isWild && minRarity >= .uncommon && !excluding.contains($0.id)) }
        return rng.pick(pool) { $0.rarity.rewardWeight * ($0.hero == hero ? 1.5 : 1) }?.id
    }

    mutating func randomArcana(minRarity: Rarity, excluding: [ArcanaID] = []) -> ArcanaID? {
        let pool = ArcanaID.allCases.filter { !arcana.contains($0) && !excluding.contains($0) && $0.rarity >= minRarity && ($0.milestone == nil || bonus.unlockedArcana.contains($0)) }
        return rng.pick(pool) { [6.0, 4, 2, 1][$0.rarity.rawValue] }
    }

    mutating func randomAlly() -> AllyID? {
        rng.pick(AllyID.allCases.filter { a in !allies.contains { $0.id == a } })
    }
}

extension Array {
    public subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
