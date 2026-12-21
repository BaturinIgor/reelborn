/// Heroes: starting bag, HP and the Fate ultimate.
public struct HeroDef: Codable, Equatable {
    public var id: HeroID
    public var maxHP: Int
    public var startingBag: [String]
    public var startingGold: Int
    public var ultimate: UltimateKind
    public var art: String
}

public enum UltimateKind: String, Codable {
    /// Knight «Клятва света»: this spin ×2 damage and +20 block.
    case oath
    /// Witch «Шабаш»: fire and poison ×3 this spin.
    case coven
    /// Rogue «Ва-банк»: all columns respin until a line appears (max 5 tries), gold ×3.
    case allIn
    /// Necromancer «Жатва»: bone ×3, heal half of the damage dealt.
    case harvest
    /// Alchemist «Великое делание»: curses on the reel turn into potions, everything ×1.5.
    case magnumOpus
}

public enum Heroes {
    /// Balance knob used by reelsim's hero sweep.
    public static var hpOffset: [HeroID: Int] = [:]
    /// Every starting bag holds at least this many of one family, so a first-battle line is plausible.
    public static let minStartingFamily = 4
    /// R11 bots (tiers.txt, b3b2401): the knight is the first hero a new player meets and was the harder of the two
    /// trial heroes for every kind of player (act 1 cleared in the first run: novice 31% against the witch's 45%,
    /// regular 59% against 88%), so he starts with 63 HP (was 57).
    public static let all: [HeroDef] = [
        HeroDef(id: .knight, maxHP: 63, startingBag: ["summon_swordsman", "summon_swordsman", "sword", "sword", "sword", "sword", "shield", "shield", "shield", "potion", "war_banner"],
                startingGold: 60, ultimate: .oath, art: "knight"),
        HeroDef(id: .witch, maxHP: 64, startingBag: ["summon_battlemage", "summon_battlemage", "fireball", "fireball", "fireball", "fireball", "poison", "poison", "candle", "mushroom", "moon"],
                startingGold: 60, ultimate: .coven, art: "witch"),
        HeroDef(id: .rogue, maxHP: 84, startingBag: ["summon_archer", "summon_archer", "dagger", "dagger", "dagger", "dagger", "clover", "horseshoe", "gold_nugget", "gold_nugget", "shield"],
                startingGold: 90, ultimate: .allIn, art: "rogue"),
        HeroDef(id: .necromancer, maxHP: 59, startingBag: ["summon_hound", "summon_hound", "bone", "bone", "bone", "bone", "skull", "skull", "spider_web", "mushroom", "tombstone"],
                startingGold: 60, ultimate: .harvest, art: "necromancer"),
        HeroDef(id: .alchemist, maxHP: 45, startingBag: ["summon_golem", "summon_golem", "potion", "potion", "potion", "potion", "bomb", "mortar", "ice_shard", "poison", "shield"],
                startingGold: 75, ultimate: .magnumOpus, art: "alchemist"),
    ]
    public static func hero(_ id: HeroID) -> HeroDef { all.first { $0.id == id } ?? all[0] }
}

/// Passive relics (major arcana cards). The run holds any number; each is unique.
public enum ArcanaID: String, Codable, CaseIterable {
    case fool, magician, priestess, empress, emperor, chariot, strength, hermit, wheel, justice, tower, star
    // Unlocked for the run pool by earning the matching milestone (achievement).
    case hierophant, lovers, hangedMan = "hanged_man", death, temperance, devil, moon, sun, judgement, world

    public var rarity: Rarity {
        switch self {
        case .fool, .chariot, .strength, .priestess, .hierophant, .hangedMan, .temperance, .judgement: return .common
        case .emperor, .empress, .wheel, .justice, .lovers, .death, .moon, .sun: return .uncommon
        case .magician, .hermit, .tower, .star, .devil, .world: return .rare
        }
    }
    /// The milestone that adds this card to the run pool; nil = always in the pool.
    public var milestone: Milestone? {
        switch self {
        case .hierophant: return .hierophant
        case .lovers: return .lovers
        case .hangedMan: return .hangedMan
        case .death: return .death
        case .temperance: return .temperance
        case .devil: return .devil
        case .moon: return .moon
        case .sun: return .sun
        case .judgement: return .judgement
        case .world: return .world
        default: return nil
        }
    }
    public static func unlocked(by milestones: Set<Milestone>) -> [ArcanaID] {
        allCases.filter { a in a.milestone.map { milestones.contains($0) } ?? false }
    }
    /// Base shop price by rarity (the shop then rolls ±10% and applies discounts).
    public var shopPrice: Int { [140, 180, 240, 300][rarity.rawValue] }
    public var art: String { "arcana_\(rawValue)" }
}

/// Party members («Отряд»). Summoned by a line of their symbol, merged up to ★★★, then promoted into one of two classes.
/// They act after the player's spin, every turn.
public enum AllyID: String, Codable, CaseIterable {
    case swordsman, archer, priestess, battlemage, hound, golem

    /// Effect per level (1–3). Allies grow by merging repeat summons (and at the rest site).
    public func effect(level: Int) -> Effect {
        let l = max(1, level)
        switch self {
        case .swordsman: return Effect(damage: 3 + 2 * l)
        case .archer: return Effect(aoe: 2 + 2 * l)
        case .priestess: return Effect(block: 2 + l, heal: l)
        case .battlemage: return Effect(aoe: 1 + l, burn: l)
        case .hound: return Effect(damage: 2 + 2 * l, poison: l)
        case .golem: return Effect(damage: 2 + l, block: l)
        }
    }
    /// A line of this tag makes the ally strike twice (the "squad combo" moment).
    public var comboTag: Tag {
        switch self {
        case .swordsman: return .blade
        case .archer: return .arrow
        case .priestess: return .holy
        case .battlemage: return .fire
        case .hound: return .bone
        case .golem: return .shield
        }
    }
    public var classes: (AllyClass, AllyClass) {
        switch self {
        case .swordsman: return (.guardian, .berserker)
        case .archer: return (.sniper, .volley)
        case .priestess: return (.saint, .oracle)
        case .battlemage: return (.pyromancer, .stormcaller)
        case .hound: return (.alpha, .hellhound)
        case .golem: return (.bastion, .titan)
        }
    }
    /// The reel symbol whose line summons this ally.
    public var summonSymbol: String { "summon_\(rawValue)" }
    public static func summoned(by family: String) -> AllyID? {
        family.hasPrefix("summon_") ? AllyID(rawValue: String(family.dropFirst(7))) : nil
    }
    public var price: Int { 110 }
    public var art: String { "ally_\(rawValue)" }
}

/// The ★★★ promotion: each ally picks one of two classes that reshape what it does.
public enum AllyClass: String, Codable, CaseIterable {
    case guardian, berserker, sniper, volley, saint, oracle, pyromancer, stormcaller, alpha, hellhound, bastion, titan

    /// Applied on top of the ★★★ base effect.
    public func shape(_ e: Effect, squad: Int) -> Effect {
        var e = e
        switch self {
        case .guardian: e.block += 10; e.damage = e.damage * 2 / 3
        case .berserker: e.damage *= 2; e.selfDamage += 2   // a real trade, not a free ×2
        case .sniper: e.damage += e.aoe * 3; e.aoe = 0
        case .volley: e.aoe = e.aoe * 3 / 2 + 2
        case .saint: e.heal *= 2; e.block += 4
        case .oracle: e.fate += 6; e.gold += 3
        case .pyromancer: e.burn *= 2; e.aoe += 2
        case .stormcaller: e.aoe *= 2; e.weaken += 1
        case .alpha: e.damage += 3 * squad
        case .hellhound: e.burn += 5; e.poison += 2
        case .bastion: e.block = e.block * 2 + 4   // a wall worth choosing over the Titan (×3+6 made the golem hero win 49%)
        case .titan: e.damage *= 3; e.weaken += 2
        }
        return e
    }
    public var art: String { "ally_\(base.rawValue)_\(rawValue)" }
    public var base: AllyID { AllyID.allCases.first { $0.classes.0 == self || $0.classes.1 == self } ?? .swordsman }
}

public struct AllyInstance: Codable, Equatable {
    public var id: AllyID
    public var level: Int
    /// Chosen at ★★★ (nil before, and in saves from before the squad update).
    public var cls: AllyClass?
    /// 1 = golden (×1.6), 2 = starborn (×3). nil/0 = normal.
    public var rarity: Int?
    public init(id: AllyID, level: Int = 1, cls: AllyClass? = nil, rarity: Int? = nil) {
        self.id = id; self.level = level; self.cls = cls; self.rarity = rarity
    }
    public var art: String { cls?.art ?? id.art }
    public func effect(squad: Int) -> Effect {
        var e = id.effect(level: level)
        if let c = cls { e = c.shape(e, squad: squad) }
        let k: Double = (rarity ?? 0) >= 2 ? 3 : ((rarity ?? 0) == 1 ? 1.6 : 1)
        if k > 1 {
            func m(_ v: Int) -> Int { Int((Double(v) * k).rounded()) }
            e = Effect(damage: m(e.damage), aoe: m(e.aoe), block: m(e.block), heal: m(e.heal), gold: e.gold, fate: e.fate,
                       poison: m(e.poison), burn: m(e.burn), weaken: e.weaken, selfDamage: e.selfDamage)
        }
        return e
    }
}
