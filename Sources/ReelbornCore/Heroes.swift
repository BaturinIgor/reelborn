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
    public static let all: [HeroDef] = [
        HeroDef(id: .knight, maxHP: 62, startingBag: ["sword", "sword", "sword", "sword", "shield", "shield", "shield", "potion", "war_banner"],
                startingGold: 60, ultimate: .oath, art: "knight"),
        HeroDef(id: .witch, maxHP: 65, startingBag: ["fireball", "fireball", "fireball", "fireball", "poison", "poison", "candle", "mushroom", "moon"],
                startingGold: 60, ultimate: .coven, art: "witch"),
        HeroDef(id: .rogue, maxHP: 67, startingBag: ["dagger", "dagger", "dagger", "dagger", "clover", "horseshoe", "gold_nugget", "gold_nugget", "shield"],
                startingGold: 90, ultimate: .allIn, art: "rogue"),
        HeroDef(id: .necromancer, maxHP: 83, startingBag: ["bone", "bone", "bone", "bone", "skull", "skull", "spider_web", "mushroom", "tombstone"],
                startingGold: 60, ultimate: .harvest, art: "necromancer"),
        HeroDef(id: .alchemist, maxHP: 48, startingBag: ["potion", "potion", "potion", "potion", "bomb", "mortar", "ice_shard", "poison", "shield"],
                startingGold: 75, ultimate: .magnumOpus, art: "alchemist"),
    ]
    public static func hero(_ id: HeroID) -> HeroDef { all.first { $0.id == id } ?? all[0] }
}

/// Passive relics (major arcana cards). The run holds any number; each is unique.
public enum ArcanaID: String, Codable, CaseIterable {
    case fool, magician, priestess, empress, emperor, chariot, strength, hermit, wheel, justice, tower, star

    public var rarity: Rarity {
        switch self {
        case .fool, .chariot, .strength, .priestess: return .common
        case .emperor, .empress, .wheel, .justice: return .uncommon
        case .magician, .hermit, .tower, .star: return .rare
        }
    }
    public var art: String { "arcana_\(rawValue)" }
}

/// Party members («Отряд»). They act after the player's spin, every turn.
public enum AllyID: String, Codable, CaseIterable {
    case swordsman, archer, priestess, battlemage

    /// Effect per level. Allies grow with level (rest site / shop).
    public func effect(level: Int) -> Effect {
        let l = max(1, level)
        switch self {
        case .swordsman: return Effect(damage: 4 + 2 * l)
        case .archer: return Effect(aoe: 2 + l)
        case .priestess: return Effect(block: 2 + l, heal: 1 + l)
        case .battlemage: return Effect(aoe: 1 + l, burn: 1 + l)
        }
    }
    /// A line of this tag makes the ally strike twice (the "squad combo" moment).
    public var comboTag: Tag {
        switch self {
        case .swordsman: return .blade
        case .archer: return .arrow
        case .priestess: return .holy
        case .battlemage: return .fire
        }
    }
    public var price: Int { 110 }
    public var art: String { "ally_\(rawValue)" }
}

public struct AllyInstance: Codable, Equatable {
    public var id: AllyID
    public var level: Int
    public init(id: AllyID, level: Int = 1) { self.id = id; self.level = level }
}
