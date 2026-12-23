import Foundation

// Save-game migration helpers. Persisted types (Profile, RunState and what they hold) decode with
// `decodeIfPresent` + defaults, so an old save that lacks a new field still loads, and unknown ids
// (a symbol, arcana, enemy, event or map node kind renamed or removed in an update) are dropped or
// mapped to a safe default instead of crashing.

/// Bumped whenever the save format changes in a way a decoder may want to know about.
/// RAISE IT WITH EVERY NEW PROFILE FIELD: the iCloud copy is shared with older installs, and an older version
/// only knows to leave a newer copy alone by this number (`version(of:)`, CloudSave.push).
public enum SaveSchema {
    public static let current = 1

    /// The schema number written in a saved profile, read from the raw JSON (the decoder resets it to `current`).
    /// 0 when the data is not a profile at all.
    public static func version(of data: Data) -> Int {
        struct Probe: Decodable { var schemaVersion: Int? }
        return (try? JSONDecoder().decode(Probe.self, from: data))?.schemaVersion ?? 0
    }
}

/// Decodes any JSON value and throws it away (used to step over an array element that failed to decode).
struct SkipDecodable: Decodable {
    init(from decoder: Decoder) throws {}
}

/// An array that keeps only the elements that decode; bad elements are skipped, not fatal.
struct LossyArray<T: Decodable>: Decodable {
    var values: [T]
    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        var out: [T] = []
        while !c.isAtEnd {
            if let v = try? c.decode(T.self) {
                out.append(v)
            } else if (try? c.decode(SkipDecodable.self)) == nil {
                break
            }
        }
        values = out
    }
}

/// A dictionary keyed by a String-backed enum. Swift encodes such dictionaries as a flat array
/// `[key, value, key, value, ...]`; entries with an unknown key or a bad value are skipped.
struct LossyEnumDictionary<K: RawRepresentable & Hashable, V: Decodable>: Decodable where K.RawValue == String {
    var values: [K: V]
    init(from decoder: Decoder) throws {
        if let keyed = try? decoder.container(keyedBy: AnyKey.self) {
            var out: [K: V] = [:]
            for k in keyed.allKeys {
                if let key = K(rawValue: k.stringValue), let v = try? keyed.decode(V.self, forKey: k) { out[key] = v }
            }
            values = out
            return
        }
        var c = try decoder.unkeyedContainer()
        var out: [K: V] = [:]
        while !c.isAtEnd {
            guard let raw = try? c.decode(String.self) else { break }
            if c.isAtEnd { break }
            if let v = try? c.decode(V.self) {
                if let key = K(rawValue: raw) { out[key] = v }
            } else if (try? c.decode(SkipDecodable.self)) == nil {
                break
            }
        }
        values = out
    }
}

struct AnyKey: CodingKey {
    var stringValue: String
    var intValue: Int?
    init?(stringValue: String) { self.stringValue = stringValue; intValue = nil }
    init?(intValue: Int) { stringValue = "\(intValue)"; self.intValue = intValue }
}

extension KeyedDecodingContainer {
    /// The value for `key`, or `fallback` when it is missing or does not decode.
    func value<T: Decodable>(_ key: Key, or fallback: @autoclosure () -> T) -> T {
        if let v = try? decodeIfPresent(T.self, forKey: key) { return v }
        return fallback()
    }

    /// A String-backed enum value; nil when missing, null or unknown.
    func rawEnum<E: RawRepresentable>(_ type: E.Type, _ key: Key) -> E? where E.RawValue == String {
        if let s = try? decodeIfPresent(String.self, forKey: key) { return E(rawValue: s) }
        return nil
    }

    /// Elements that decode; bad ones are dropped. nil when the key is missing.
    func lossyArray<T: Decodable>(_ type: T.Type, _ key: Key) -> [T]? {
        guard let w = try? decodeIfPresent(LossyArray<T>.self, forKey: key) else { return nil }
        return w.values
    }

    /// Enum values stored as strings; unknown raw values are dropped. nil when the key is missing.
    func lossyEnums<E: RawRepresentable>(_ type: E.Type, _ key: Key) -> [E]? where E.RawValue == String {
        lossyArray(String.self, key).map { $0.compactMap(E.init(rawValue:)) }
    }

    func lossyEnumDictionary<DK: RawRepresentable & Hashable, V: Decodable>(_ k: DK.Type, _ v: V.Type, _ key: Key) -> [DK: V]?
        where DK.RawValue == String {
        guard let w = try? decodeIfPresent(LossyEnumDictionary<DK, V>.self, forKey: key) else { return nil }
        return w.values
    }
}

// MARK: - Meta

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum RunStatsKey: String, CodingKey {
    case battlesWon, elitesWon, bossesWon, turns, nodesVisited, damage, biggestHit, combos, goldEarned, evolutions, ultimates, cursesRemoved, kills, oneTurnWins, enemiesMet, symbolsOwned
}

extension RunStats {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RunStatsKey.self)
        self.init()
        battlesWon = c.value(.battlesWon, or: 0)
        elitesWon = c.value(.elitesWon, or: 0)
        bossesWon = c.value(.bossesWon, or: 0)
        turns = c.value(.turns, or: 0)
        nodesVisited = c.value(.nodesVisited, or: 0)
        damage = c.value(.damage, or: 0)
        biggestHit = c.value(.biggestHit, or: 0)
        combos = c.value(.combos, or: 0)
        goldEarned = c.value(.goldEarned, or: 0)
        evolutions = c.value(.evolutions, or: 0)
        ultimates = c.value(.ultimates, or: 0)
        cursesRemoved = c.value(.cursesRemoved, or: 0)
        kills = c.value(.kills, or: 0)
        oneTurnWins = c.value(.oneTurnWins, or: 0)
        enemiesMet = c.value(.enemiesMet, or: [])
        symbolsOwned = c.value(.symbolsOwned, or: [])
    }
}

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum RunStartBonusKey: String, CodingKey {
    case maxHP, gold, fate, extraSymbols, arcana, ally, shopDiscount, restHealBonus, removeStarting, unlockedArcana, allyLevel
}

extension RunStartBonus {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RunStartBonusKey.self)
        self.init()
        maxHP = c.value(.maxHP, or: 0)
        gold = c.value(.gold, or: 0)
        fate = c.value(.fate, or: 0)
        extraSymbols = (c.lossyArray(String.self, .extraSymbols) ?? []).filter(Catalog.isKnown)
        arcana = c.lossyEnums(ArcanaID.self, .arcana) ?? []
        ally = c.rawEnum(AllyID.self, .ally)
        shopDiscount = c.value(.shopDiscount, or: 0)
        restHealBonus = c.value(.restHealBonus, or: 0)
        removeStarting = c.value(.removeStarting, or: 0)
        allyLevel = c.value(.allyLevel, or: 0)
        unlockedArcana = c.lossyEnums(ArcanaID.self, .unlockedArcana) ?? []
    }
}

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum ProfileKey: String, CodingKey {
    case schemaVersion, stardust, talents, unlockedHeroes, lastHero, omenBeaten, milestones, codexSymbols, codexEnemies, codexArcana, runs, wins, totalKills, totalUltimates, winsByHero, dailyBest, bestScore
}

extension Profile {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: ProfileKey.self)
        self.init()
        stardust = c.value(.stardust, or: 0)
        talents = Set(c.lossyArray(String.self, .talents) ?? [])
        unlockedHeroes = Set(c.lossyEnums(HeroID.self, .unlockedHeroes) ?? [.knight])
        unlockedHeroes.insert(.knight)
        lastHero = c.rawEnum(HeroID.self, .lastHero) ?? .knight
        omenBeaten = c.lossyEnumDictionary(HeroID.self, Int.self, .omenBeaten) ?? [:]
        milestones = Set(c.lossyEnums(Milestone.self, .milestones) ?? [])
        codexSymbols = Set(c.lossyArray(String.self, .codexSymbols) ?? [])
        codexEnemies = Set(c.lossyArray(String.self, .codexEnemies) ?? [])
        codexArcana = Set(c.lossyEnums(ArcanaID.self, .codexArcana) ?? [])
        runs = c.value(.runs, or: 0)
        wins = c.value(.wins, or: 0)
        totalKills = c.value(.totalKills, or: 0)
        totalUltimates = c.value(.totalUltimates, or: 0)
        winsByHero = Set(c.lossyEnums(HeroID.self, .winsByHero) ?? [])
        dailyBest = c.value(.dailyBest, or: [:])
        bestScore = c.value(.bestScore, or: 0)
        // Migrated in memory: the next save is written in the current format.
        schemaVersion = SaveSchema.current
    }
}

// MARK: - Run pieces

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum SymbolInstanceKey: String, CodingKey {
    case id, defID, level, evolveProgress, temporary
}

extension SymbolInstance {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: SymbolInstanceKey.self)
        self.init(id: try c.decode(Int.self, forKey: .id),
                  defID: try c.decode(String.self, forKey: .defID),
                  level: c.value(.level, or: 1),
                  evolveProgress: c.value(.evolveProgress, or: 0),
                  temporary: c.value(.temporary, or: false))
    }
}

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum AllyInstanceKey: String, CodingKey {
    case id, level, cls, rarity
}

extension AllyInstance {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AllyInstanceKey.self)
        // Class and rarity must survive a relaunch (R8 QA: they were dropped, so ★★★ was offered again and golden was lost).
        self.init(id: try c.decode(AllyID.self, forKey: .id), level: c.value(.level, or: 1),
                  cls: try? c.decodeIfPresent(AllyClass.self, forKey: .cls), rarity: try? c.decodeIfPresent(Int.self, forKey: .rarity))
    }
}

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum MapNodeKey: String, CodingKey {
    case id, floor, col, kind, next
}

extension MapNode {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: MapNodeKey.self)
        self.init(id: try c.decode(Int.self, forKey: .id),
                  floor: c.value(.floor, or: 0),
                  col: c.value(.col, or: 0),
                  kind: c.rawEnum(NodeKind.self, .kind) ?? .fight,
                  next: c.value(.next, or: []))
    }
}

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum ActMapKey: String, CodingKey {
    case act, nodes
}

extension ActMap {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: ActMapKey.self)
        self.init(act: c.value(.act, or: 1), nodes: c.lossyArray(MapNode.self, .nodes) ?? [])
    }
}

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum RewardOfferKey: String, CodingKey {
    case gold, symbols, arcana, ally, arcanaAlt, taken
}

extension RewardOffer {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RewardOfferKey.self)
        self.init(gold: c.value(.gold, or: 0),
                  symbols: (c.lossyArray(String.self, .symbols) ?? []).filter(Catalog.isKnown),
                  arcana: c.rawEnum(ArcanaID.self, .arcana),
                  ally: c.rawEnum(AllyID.self, .ally),
                  arcanaAlt: c.rawEnum(ArcanaID.self, .arcanaAlt),
                  taken: c.value(.taken, or: false))
    }
}

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum ShopItemKey: String, CodingKey {
    case kind, price, sold
}

extension ShopItem {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: ShopItemKey.self)
        let kind = try c.decode(ShopKind.self, forKey: .kind)
        if case let .symbol(s) = kind, !Catalog.isKnown(s) {
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "unknown symbol \(s)")
        }
        self.init(kind: kind, price: c.value(.price, or: 0), sold: c.value(.sold, or: false))
    }
}

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum EnemyStateKey: String, CodingKey {
    case id, defID, hp, maxHP, block, poison, burn, weaken, strength, step, inPhase2, intent
}

extension EnemyState {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: EnemyStateKey.self)
        let defID = try c.decode(String.self, forKey: .defID)
        guard Bestiary.byID[defID] != nil else {
            throw DecodingError.dataCorruptedError(forKey: .defID, in: c, debugDescription: "unknown enemy \(defID)")
        }
        let hp = try c.decode(Int.self, forKey: .hp)
        let fallbackIntent = Battle.intent(Bestiary.enemy(defID), step: 0, phase2: false)
        self.init(id: try c.decode(Int.self, forKey: .id), defID: defID, hp: hp, maxHP: c.value(.maxHP, or: max(1, hp)),
                  block: c.value(.block, or: 0), poison: c.value(.poison, or: 0), burn: c.value(.burn, or: 0),
                  weaken: c.value(.weaken, or: 0), strength: c.value(.strength, or: 0), step: c.value(.step, or: 0),
                  inPhase2: c.value(.inPhase2, or: false), intent: c.value(.intent, or: fallbackIntent))
    }
}

extension Reel {
    /// Swap symbols whose id no longer exists for a harmless one, keeping the strip geometry.
    mutating func sanitizeUnknownSymbols() {
        for c in strips.indices {
            for k in strips[c].indices where !Catalog.isKnown(strips[c][k].defID) {
                strips[c][k].defID = Catalog.fallbackSymbolID
                strips[c][k].temporary = true
            }
        }
        // Repair a strip that is too short for the window (old or damaged save).
        if strips.count < cols { strips += Array(repeating: [], count: cols - strips.count) }
        if offsets.count < cols { offsets += Array(repeating: 1, count: cols - offsets.count) }
        for c in 0..<cols where strips[c].count < rows + 2 || offsets[c] < 0 || offsets[c] + rows > strips[c].count {
            let filler = SymbolInstance(id: -1 - c, defID: Catalog.fallbackSymbolID, temporary: true)
            strips[c] = Array(repeating: filler, count: rows + 2)
            offsets[c] = 1
        }
    }
}

// MARK: - Battle

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum BattleKey: String, CodingKey {
    case hero, reel, bag, enemies, hp, maxHP, block, fate, goldGained, turn, respinsLeft, nudgesLeft, held, phase, target, arcana, allies, omen, pendingHex, ultArmed, evolvedInto, evolveProgress, events, damageDealt, biggestHit, combosMade, ultimatesUsed, rng, luckyCell, nextEnemyID, nextInstanceID, summonPity, opener, stagedNudge
}

extension Battle {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: BattleKey.self)
        hero = try c.decode(HeroID.self, forKey: .hero)
        var r = try c.decode(Reel.self, forKey: .reel)
        r.sanitizeUnknownSymbols()
        reel = r
        bag = (c.lossyArray(SymbolInstance.self, .bag) ?? []).filter { Catalog.isKnown($0.defID) }
        enemies = c.lossyArray(EnemyState.self, .enemies) ?? []
        let rawHP = try c.decode(Int.self, forKey: .hp)
        maxHP = max(1, c.value(.maxHP, or: max(1, rawHP)))
        hp = min(max(rawHP, 0), maxHP)
        block = c.value(.block, or: 0)
        fate = c.value(.fate, or: 0)
        goldGained = c.value(.goldGained, or: 0)
        turn = c.value(.turn, or: 1)
        respinsLeft = c.value(.respinsLeft, or: 0)
        nudgesLeft = c.value(.nudgesLeft, or: 0)
        let nCols = r.cols
        held = Set((c.value(.held, or: []) as Set<Int>).filter { $0 >= 0 && $0 < nCols })
        phase = c.value(.phase, or: .player)
        target = c.value(.target, or: 0)
        arcana = Set(c.lossyEnums(ArcanaID.self, .arcana) ?? [])
        allies = c.lossyArray(AllyInstance.self, .allies) ?? []
        summonPity = try? c.decodeIfPresent(Int.self, forKey: .summonPity)
        omen = c.value(.omen, or: OmenModifiers())
        pendingHex = c.value(.pendingHex, or: 0)
        ultArmed = c.rawEnum(UltimateKind.self, .ultArmed)
        let evo: [Int: String] = c.value(.evolvedInto, or: [:])
        evolvedInto = evo.filter { Catalog.isKnown($0.value) }
        evolveProgress = c.value(.evolveProgress, or: [:])
        events = c.value(.events, or: [])
        damageDealt = c.value(.damageDealt, or: 0)
        biggestHit = c.value(.biggestHit, or: 0)
        combosMade = c.value(.combosMade, or: 0)
        ultimatesUsed = c.value(.ultimatesUsed, or: 0)
        rng = try c.decode(SeededRNG.self, forKey: .rng)
        luckyCell = try? c.decodeIfPresent(Cell.self, forKey: .luckyCell)
        opener = c.value(.opener, or: false)
        stagedNudge = try? c.decodeIfPresent(Int.self, forKey: .stagedNudge)
        nextEnemyID = c.value(.nextEnemyID, or: enemies.map(\.id).max() ?? 0)
        let maxInstance = (bag.map(\.id) + reel.strips.flatMap { $0.map(\.id) }).max() ?? 0
        nextInstanceID = max(c.value(.nextInstanceID, or: 0), maxInstance)
        // Every enemy was dropped (all unknown): the fight cannot go on, count it as won.
        if phase == .player, aliveEnemies.isEmpty { phase = .won }
        if phase == .player, !enemies.contains(where: { $0.id == target && $0.isAlive }) { target = aliveEnemies.first?.id ?? 0 }
    }
}

// MARK: - Run

/// Keys match the property names, so they read what the synthesized `encode(to:)` writes.
private enum RunStateKey: String, CodingKey {
    case schemaVersion, hero, seed, omenLevel, hp, maxHP, gold, fate, bag, arcana, allies, cols, rows, act, map, position, screen, battle, reward, shop, removePrice, forgeUsed, expansions, bonus, stats, rng, nextID, seenEvents, trail, promotion, summonPity, firstRun
}

extension RunState {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: RunStateKey.self)
        schemaVersion = SaveSchema.current
        hero = try c.decode(HeroID.self, forKey: .hero)
        seed = c.value(.seed, or: 0)
        omenLevel = c.value(.omenLevel, or: 0)
        maxHP = try c.decode(Int.self, forKey: .maxHP)
        hp = c.value(.hp, or: maxHP)
        gold = c.value(.gold, or: 0)
        fate = c.value(.fate, or: 0)
        bag = (c.lossyArray(SymbolInstance.self, .bag) ?? []).filter { Catalog.isKnown($0.defID) }
        arcana = c.lossyEnums(ArcanaID.self, .arcana) ?? []
        allies = c.lossyArray(AllyInstance.self, .allies) ?? []
        cols = min(Self.maxCols, max(1, c.value(.cols, or: 5)))
        rows = min(Self.maxRows, max(1, c.value(.rows, or: 3)))
        act = min(3, max(1, c.value(.act, or: 1)))
        rng = try c.decode(SeededRNG.self, forKey: .rng)
        var m = c.value(.map, or: ActMap(act: act, nodes: []))
        if m.nodes.isEmpty || !m.nodes.contains(where: { $0.kind == .boss }) {
            var r = SeededRNG(seed: seed &+ UInt64(act))
            m = ActMap.generate(act: act, rng: &r)
        }
        // Drop links to nodes that no longer exist.
        let ids = Set(m.nodes.map(\.id))
        for k in m.nodes.indices { m.nodes[k].next = m.nodes[k].next.filter(ids.contains) }
        map = m
        position = try? c.decodeIfPresent(Int.self, forKey: .position)
        if let p = position, !ids.contains(p) { position = nil }
        promotion = try? c.decodeIfPresent(Int.self, forKey: .promotion)
        if let k = promotion, !(allies.indices.contains(k) && allies[k].level >= 3 && allies[k].cls == nil) { promotion = nil }
        summonPity = try? c.decodeIfPresent(Int.self, forKey: .summonPity)
        trail = ((try? c.decodeIfPresent([Int].self, forKey: .trail)) ?? nil)?.filter(ids.contains) ?? (position.map { [$0] } ?? [])
        screen = c.value(.screen, or: .map)
        battle = try? c.decodeIfPresent(Battle.self, forKey: .battle)
        reward = try? c.decodeIfPresent(RewardOffer.self, forKey: .reward)
        shop = c.lossyArray(ShopItem.self, .shop) ?? []
        removePrice = c.value(.removePrice, or: 50)
        forgeUsed = c.value(.forgeUsed, or: false)
        expansions = c.value(.expansions, or: 0)
        bonus = c.value(.bonus, or: RunStartBonus())
        firstRun = c.value(.firstRun, or: false)
        stats = c.value(.stats, or: RunStats())
        nextID = max(c.value(.nextID, or: 1), bag.map(\.id).max() ?? 0)
        seenEvents = c.value(.seenEvents, or: [])
        // Symbols that no longer exist were dropped: top the bag back up so fights can spin.
        refillBagIfNeeded()
        // A fight whose bag or reel did not survive the load cannot be played on.
        if let b = battle, b.phase == .player,
           b.bag.isEmpty || b.reel.strips.count < b.reel.cols || b.reel.strips.contains(where: { $0.count < b.reel.rows + 2 }) {
            battle = nil
        }
        // A live hero never loads at 0 HP or above max.
        if screen != .defeat { hp = min(max(1, maxHP), max(1, hp)) }
        // A screen that points at something we could not load falls back to the map.
        switch screen {
        case .battle where battle == nil: screen = .map
        case .reward where reward == nil: screen = .map
        case .shop where shop.isEmpty: screen = .map
        case let .event(id) where Events.byID[id] == nil: screen = .map
        default: break
        }
    }
}
