/// What an enemy is about to do. Shown above its head so the player can plan the spin.
public enum IntentKind: String, Codable, CaseIterable {
    case attack        // value × times damage
    case block         // gains value block
    case buff          // gains value strength (adds to every hit)
    case curse         // shuffles `value` curse symbols into the player's bag for this battle
    case hex           // puts `value` curses straight onto the reel next spin (bosses)
    case heal          // heals value (self)
    case summon        // calls `summon` into the fight
    case drain         // steals `value` fate from the ultimate meter
    case attackBlock   // attacks for value and gains the same block
}

public struct Intent: Codable, Equatable, Hashable {
    public var kind: IntentKind
    public var value: Int
    public var times: Int
    public var summon: String?
    public init(_ kind: IntentKind, _ value: Int, times: Int = 1, summon: String? = nil) {
        self.kind = kind; self.value = value; self.times = times; self.summon = summon
    }
    public static func attack(_ v: Int, times: Int = 1) -> Intent { Intent(.attack, v, times: times) }
    public static func block(_ v: Int) -> Intent { Intent(.block, v) }
    public static func buff(_ v: Int) -> Intent { Intent(.buff, v) }
    public static func curse(_ v: Int) -> Intent { Intent(.curse, v) }
    public static func hex(_ v: Int) -> Intent { Intent(.hex, v) }
    public static func heal(_ v: Int) -> Intent { Intent(.heal, v) }
    public static func drain(_ v: Int) -> Intent { Intent(.drain, v) }
    public static func attackBlock(_ v: Int) -> Intent { Intent(.attackBlock, v) }
    public static func summon(_ id: String) -> Intent { Intent(.summon, 0, summon: id) }
}

public enum EnemyTier: String, Codable { case normal, elite, boss }

public struct EnemyDef: Codable, Equatable, Identifiable {
    public var id: String
    public var act: Int
    public var tier: EnemyTier
    public var hp: ClosedRange<Int>
    /// Played in order, looping. `opening` is played once first.
    public var opening: [Intent]
    public var pattern: [Intent]
    /// Below half HP the boss switches to this loop (phase 2: a big moment in the UI).
    public var phase2: [Intent]
    public var art: String
    /// Art still has to be drawn (acts 2–3): the app shows a silhouette until then.
    public var hasArt: Bool

    public init(_ id: String, act: Int, tier: EnemyTier = .normal, hp: ClosedRange<Int>, opening: [Intent] = [],
                pattern: [Intent], phase2: [Intent] = [], hasArt: Bool = true) {
        self.id = id; self.act = act; self.tier = tier; self.hp = hp; self.opening = opening
        self.pattern = pattern; self.phase2 = phase2; self.art = "enemy_\(id)"; self.hasArt = hasArt
    }
}

/// An encounter = which enemies appear together.
public struct Encounter: Codable, Equatable {
    public var enemies: [String]
    public var tier: EnemyTier
    public var act: Int
    /// Early floors use the easy list.
    public var easy: Bool
    public init(enemies: [String], tier: EnemyTier, act: Int, easy: Bool) {
        self.enemies = enemies; self.tier = tier; self.act = act; self.easy = easy
    }
}

public enum Bestiary {
    public static let enemies: [EnemyDef] = [
        // MARK: Act 1 — Катакомбы (art done)
        .init("goblin", act: 1, hp: 22...26, pattern: [.attack(6), .attack(3, times: 2), .block(5)]),
        .init("rat", act: 1, hp: 12...15, pattern: [.attack(3, times: 2), .attack(4)]),
        .init("bat", act: 1, hp: 14...17, pattern: [.attack(2, times: 3), .drain(10)]),
        .init("slime", act: 1, hp: 30...34, pattern: [.attack(7), .curse(1), .attack(5)]),
        .init("skeleton_archer", act: 1, hp: 20...23, pattern: [.attack(4, times: 2), .block(6), .attack(9)]),
        .init("cultist", act: 1, hp: 26...30, opening: [.buff(2)], pattern: [.attack(6), .attack(6), .buff(2)]),
        .init("mimic", act: 1, hp: 34...38, pattern: [.block(8), .attack(12), .attack(4)]),
        .init("ghoul", act: 1, hp: 32...36, pattern: [.attack(8), .heal(6), .attack(5, times: 2)]),
        .init("spider", act: 1, hp: 18...22, pattern: [.attack(5), .curse(1), .attack(3, times: 2)]),
        .init("bone_guard", act: 1, hp: 38...42, pattern: [.attackBlock(7), .block(10), .attack(11)]),
        .init("elite_ogre", act: 1, tier: .elite, hp: 82...88, opening: [.buff(2)],
              pattern: [.attack(14), .attack(5, times: 3), .block(12), .attack(18)]),
        .init("elite_lich", act: 1, tier: .elite, hp: 64...70, opening: [.summon("bone_guard")],
              pattern: [.curse(2), .attack(9, times: 2), .drain(20), .attack(16)]),
        .init("boss_bone_oracle", act: 1, tier: .boss, hp: 130...130, opening: [.hex(2)],
              pattern: [.attack(12), .attack(4, times: 4), .hex(3), .block(20), .attack(18)],
              phase2: [.summon("skeleton_archer"), .attack(6, times: 4), .hex(4), .attack(24), .buff(3)]),
        // The second act-1 boss (1.0.1): slow and heavy where the Oracle is quick. He hides behind his bell, fills the
        // bag with curses and lands few, big blows; phase 2 trades the guard for anger.
        // First numbers (136 HP, 15/20/24 blows, 2 curses a loop) let a fresh knight win 1 fight in 100 (the Oracle: 48).
        .init("boss_grave_bellringer", act: 1, tier: .boss, hp: 116...116, opening: [.block(10)],
              pattern: [.attack(11), .curse(1), .attackBlock(7), .block(12), .attack(15)],
              phase2: [.buff(2), .attack(6, times: 3), .curse(1), .attack(18), .block(12)]),

        // MARK: Act 2 — Затонувший собор (art: prompts in reelborn-act2-3-prompts.md)
        .init("drowned_monk", act: 2, hp: 44...50, pattern: [.attack(9), .heal(8), .attack(6, times: 2)], hasArt: false),
        .init("eel", act: 2, hp: 30...34, pattern: [.attack(4, times: 3), .drain(15)], hasArt: false),
        .init("crab_knight", act: 2, hp: 56...62, pattern: [.block(14), .attack(15), .attackBlock(9)], hasArt: false),
        .init("siren", act: 2, hp: 38...42, pattern: [.curse(2), .attack(11), .drain(20)], hasArt: false),
        .init("coral_golem", act: 2, hp: 70...76, pattern: [.block(12), .attack(18), .buff(3)], hasArt: false),
        .init("lantern_fish", act: 2, hp: 34...38, pattern: [.attack(7, times: 2), .block(8)], hasArt: false),
        .init("bell_wraith", act: 2, hp: 46...52, pattern: [.hex(1), .attack(13), .attack(5, times: 3)], hasArt: false),
        .init("barnacle", act: 2, hp: 24...28, pattern: [.block(10), .attack(8)], hasArt: false),
        .init("elite_leviathan_spawn", act: 2, tier: .elite, hp: 130...140, opening: [.block(20)],
              pattern: [.attack(22), .attack(7, times: 4), .buff(3), .attackBlock(16)], hasArt: false),
        .init("elite_abbess", act: 2, tier: .elite, hp: 110...118, opening: [.summon("drowned_monk")],
              pattern: [.curse(3), .attack(12, times: 2), .heal(20), .attack(26)], hasArt: false),
        .init("boss_tide_bishop", act: 2, tier: .boss, hp: 280...280, opening: [.curse(3)],
              pattern: [.attack(20), .hex(3), .attack(8, times: 4), .block(30), .drain(30), .attack(28)],
              phase2: [.summon("bell_wraith"), .attack(10, times: 5), .hex(5), .attack(36), .heal(30)], hasArt: false),

        // MARK: Act 3 — Звёздная обсерватория
        .init("star_wisp", act: 3, hp: 40...46, pattern: [.attack(6, times: 3), .drain(20)], hasArt: false),
        .init("clockwork_sentinel", act: 3, hp: 82...90, pattern: [.block(18), .attack(22), .attackBlock(14)], hasArt: false),
        .init("astral_hound", act: 3, hp: 58...64, pattern: [.attack(12, times: 2), .buff(3), .attack(16)], hasArt: false),
        .init("void_seer", act: 3, hp: 52...58, pattern: [.hex(2), .attack(17), .curse(2)], hasArt: false),
        .init("comet_imp", act: 3, hp: 36...40, pattern: [.attack(5, times: 4), .block(10)], hasArt: false),
        .init("orrery_knight", act: 3, hp: 90...98, pattern: [.attackBlock(15), .attack(26), .buff(4)], hasArt: false),
        .init("moth_of_dusk", act: 3, hp: 44...48, pattern: [.drain(25), .attack(9, times: 2), .heal(12)], hasArt: false),
        .init("glass_angel", act: 3, hp: 66...72, pattern: [.block(16), .attack(10, times: 3), .curse(1)], hasArt: false),
        .init("elite_celestial_hydra", act: 3, tier: .elite, hp: 190...205, opening: [.buff(3)],
              pattern: [.attack(9, times: 4), .attack(30), .heal(25), .attack(12, times: 3)], hasArt: false),
        .init("elite_starforged", act: 3, tier: .elite, hp: 170...180, opening: [.block(30)],
              pattern: [.attackBlock(22), .hex(3), .attack(34), .buff(4)], hasArt: false),
        .init("boss_fate_weaver", act: 3, tier: .boss, hp: 420...420, opening: [.hex(3), .drain(40)],
              pattern: [.attack(26), .attack(9, times: 5), .hex(4), .block(40), .curse(3), .attack(40)],
              phase2: [.summon("star_wisp"), .attack(12, times: 5), .hex(6), .attack(50), .buff(5), .drain(50)],
              hasArt: false),
    ]

    public static let byID: [String: EnemyDef] = Dictionary(uniqueKeysWithValues: enemies.map { ($0.id, $0) })
    public static func enemy(_ id: String) -> EnemyDef {
        // Never crashes: an unknown id (old save after a rename) resolves to the first act-1 enemy.
        byID[id] ?? enemies[0]
    }

    /// Fixed encounter lists per act (easy ones on floors 1–3).
    public static let encounters: [Encounter] = {
        var out: [Encounter] = []
        func n(_ act: Int, _ ids: [String], easy: Bool = false) { out.append(Encounter(enemies: ids, tier: .normal, act: act, easy: easy)) }
        n(1, ["goblin"], easy: true); n(1, ["rat", "rat"], easy: true); n(1, ["slime"], easy: true); n(1, ["bat", "rat"], easy: true)
        n(1, ["skeleton_archer", "goblin"]); n(1, ["cultist"]); n(1, ["mimic"]); n(1, ["ghoul", "rat"])
        n(1, ["spider", "spider"]); n(1, ["bone_guard", "bat"]); n(1, ["cultist", "skeleton_archer"]); n(1, ["slime", "spider"])
        n(2, ["drowned_monk"], easy: true); n(2, ["eel", "eel"], easy: true); n(2, ["barnacle", "lantern_fish"], easy: true)
        n(2, ["crab_knight"]); n(2, ["siren", "eel"]); n(2, ["coral_golem"]); n(2, ["bell_wraith", "barnacle"])
        n(2, ["lantern_fish", "lantern_fish", "barnacle"]); n(2, ["drowned_monk", "siren"])
        n(3, ["star_wisp", "comet_imp"], easy: true); n(3, ["astral_hound"], easy: true); n(3, ["moth_of_dusk", "star_wisp"], easy: true)
        n(3, ["clockwork_sentinel"]); n(3, ["void_seer", "comet_imp"]); n(3, ["orrery_knight"]); n(3, ["glass_angel", "star_wisp"])
        n(3, ["astral_hound", "moth_of_dusk"]); n(3, ["comet_imp", "comet_imp", "void_seer"])
        for e in enemies where e.tier != .normal {
            out.append(Encounter(enemies: [e.id], tier: e.tier, act: e.act, easy: false))
        }
        return out
    }()

    public static func encounters(act: Int, tier: EnemyTier, easy: Bool) -> [Encounter] {
        let all = encounters.filter { $0.act == act && $0.tier == tier }
        if tier != .normal { return all }
        let pool = all.filter { $0.easy == easy }
        return pool.isEmpty ? all : pool
    }
}
