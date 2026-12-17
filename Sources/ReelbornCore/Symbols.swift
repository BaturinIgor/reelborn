public enum Tag: String, Codable, CaseIterable {
    case blade, blunt, shield, arrow, fire, ice, lightning, poison, holy, celestial
    case luck, gem, gold, bone, nature, rune, banner, tool, potion, explosive, curse, wild
}

public enum Rarity: Int, Codable, CaseIterable, Comparable {
    case common, uncommon, rare, legendary
    public static func < (a: Rarity, b: Rarity) -> Bool { a.rawValue < b.rawValue }
    public var rewardWeight: Double { [60, 30, 9, 1][rawValue] }
    public var shopPrice: Int { [35, 60, 100, 160][rawValue] }
}

public enum HeroID: String, Codable, CaseIterable {
    case knight, witch, rogue, necromancer, alchemist
}

/// Matches symbols by tag or by exact id. `nil` for both = any symbol that is not a curse.
public struct Match: Codable, Equatable, Hashable {
    public var tag: Tag?
    public var id: String?
    public init(tag: Tag? = nil, id: String? = nil) { self.tag = tag; self.id = id }
    public static func tag(_ t: Tag) -> Match { Match(tag: t) }
    public static func id(_ i: String) -> Match { Match(id: i) }
    public static let any = Match()

    public func matches(_ def: SymbolDef) -> Bool {
        if let id { return def.id == id }
        if let tag { return def.tags.contains(tag) }
        return !def.isCurse
    }
}

public enum Rule: Codable, Equatable, Hashable {
    /// This symbol gains `effect` for every neighbour (8 directions) that matches.
    case perNeighbor(Match, Effect)
    /// This symbol gains `effect` for every other matching symbol anywhere on the reel.
    case perOnReel(Match, Effect)
    /// Every matching neighbour gains `effect`.
    case buffNeighbors(Match, Effect)
    /// Every matching neighbour's effect is multiplied.
    case multiplyNeighbors(Match, Double)
    /// If every listed id is on the reel, this symbol gains `effect` (once).
    case setOnReel([String], Effect)
    /// Neighbouring curses do nothing.
    case cleanseNeighbors
    /// Neighbouring symbols do nothing (curse).
    case silenceNeighbors
    /// When this lands, each hold/nudge this turn is +1 (hourglass etc.).
    case extraHold
    case extraNudge
}

public struct EvolveRule: Codable, Equatable, Hashable {
    public var partner: Match
    public var times: Int
    public var into: String
}

public struct SymbolDef: Codable, Equatable, Hashable, Identifiable {
    public var id: String
    /// Symbols of one family make lines together (e.g. all swords).
    public var family: String
    public var tags: Set<Tag>
    public var rarity: Rarity
    public var base: Effect
    public var rules: [Rule]
    public var evolve: EvolveRule?
    /// nil = shared pool; otherwise only this hero finds it in rewards.
    public var hero: HeroID?
    /// Sprite name in the app bundle.
    public var art: String
    /// Evolved forms never appear in rewards; you only get them by evolving.
    public var evolvedOnly: Bool

    public var isCurse: Bool { tags.contains(.curse) }
    public var isWild: Bool { tags.contains(.wild) }

    public init(_ id: String, family: String? = nil, tags: Set<Tag>, rarity: Rarity, base: Effect,
                rules: [Rule] = [], evolve: EvolveRule? = nil, hero: HeroID? = nil, art: String? = nil,
                evolvedOnly: Bool = false) {
        self.id = id; self.family = family ?? id; self.tags = tags; self.rarity = rarity; self.base = base
        self.rules = rules; self.evolve = evolve; self.hero = hero; self.art = art ?? "sym_\(id)"
        self.evolvedOnly = evolvedOnly
    }
}

/// One symbol owned by the player. Two swords in the bag are two instances.
public struct SymbolInstance: Codable, Equatable, Hashable, Identifiable {
    public var id: Int
    public var defID: String
    /// 1 = base, 2 = upgraded at forge/rest (+50%).
    public var level: Int
    public var evolveProgress: Int
    /// Curses added in battle disappear when the battle ends.
    public var temporary: Bool

    public init(id: Int, defID: String, level: Int = 1, evolveProgress: Int = 0, temporary: Bool = false) {
        self.id = id; self.defID = defID; self.level = level; self.evolveProgress = evolveProgress; self.temporary = temporary
    }

    public var levelMultiplier: Double { level >= 2 ? 1.5 : 1 }
}
