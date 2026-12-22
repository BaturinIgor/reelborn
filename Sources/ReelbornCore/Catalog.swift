/// All symbol definitions. Numbers are first-pass balance; `reelsim` checks them.
public enum Catalog {
    public static let symbols: [SymbolDef] = {
        var s: [SymbolDef] = []
        func add(_ d: SymbolDef) { s.append(d) }

        // MARK: Weapons
        add(.init("sword", tags: [.blade], rarity: .common, base: Effect(damage: 3),
                  evolve: EvolveRule(partner: .tag(.fire), times: 3, into: "flame_sword")))
        add(.init("longsword", family: "sword", tags: [.blade], rarity: .uncommon, base: Effect(damage: 5),
                  hero: .knight))
        add(.init("dagger", tags: [.blade], rarity: .common, base: Effect(damage: 2),
                  rules: [.perNeighbor(.id("dagger"), Effect(damage: 2))],
                  evolve: EvolveRule(partner: .tag(.luck), times: 3, into: "fortune_blade")))
        add(.init("spear", tags: [.blade], rarity: .common, base: Effect(damage: 2, aoe: 1),
                  evolve: EvolveRule(partner: .tag(.lightning), times: 3, into: "thunder_spear")))
        add(.init("mace", tags: [.blunt], rarity: .uncommon, base: Effect(damage: 4, weaken: 1), hero: .knight))
        add(.init("gauntlet", tags: [.blunt], rarity: .uncommon, base: Effect(damage: 1),
                  rules: [.buffNeighbors(.tag(.blade), Effect(damage: 1)), .buffNeighbors(.tag(.blunt), Effect(damage: 1))],
                  hero: .knight))
        add(.init("arrow", tags: [.arrow], rarity: .common, base: Effect(damage: 2),
                  rules: [.perOnReel(.id("arrow"), Effect(damage: 1))]))
        add(.init("feather", tags: [.arrow, .nature], rarity: .uncommon, base: Effect(fate: 1),
                  rules: [.multiplyNeighbors(.tag(.arrow), 2)]))

        // MARK: Squad — a line of three summons a fighter (or merges into the one on the field).
        for a in AllyID.allCases {
            add(.init(a.summonSymbol, tags: [a.comboTag], rarity: .uncommon, base: Effect(fate: 1)))
        }

        // MARK: Defence
        // R12: 4 block (was 3) and the banner gives +2 (was +1): the knight, the first hero, cleared act 1 in a first
        // run 62% for a regular player against the witch's 88%; his gap is damage and block, not HP (HP sweep).
        add(.init("shield", tags: [.shield], rarity: .common, base: Effect(block: 4),
                  evolve: EvolveRule(partner: .id("lion_crest"), times: 3, into: "aegis")))
        add(.init("tower_shield", family: "shield", tags: [.shield], rarity: .uncommon, base: Effect(block: 6), hero: .knight))
        add(.init("great_helm", tags: [.shield], rarity: .uncommon, base: Effect(block: 2),
                  rules: [.perNeighbor(.tag(.shield), Effect(block: 2))], hero: .knight))
        add(.init("lion_crest", tags: [.holy, .banner], rarity: .rare, base: Effect(fate: 2),
                  rules: [.buffNeighbors(.tag(.shield), Effect(block: 2)), .buffNeighbors(.tag(.blade), Effect(damage: 2))]))
        add(.init("war_banner", tags: [.banner], rarity: .uncommon, base: Effect(fate: 1),
                  rules: [.buffNeighbors(.any, Effect(damage: 2))]))
        add(.init("war_horn", tags: [.banner], rarity: .rare, base: Effect(fate: 3),
                  rules: [.multiplyNeighbors(.tag(.blade), 1.5), .extraHold]))

        // MARK: Elements
        add(.init("fireball", tags: [.fire], rarity: .common, base: Effect(damage: 2, burn: 2),
                  evolve: EvolveRule(partner: .tag(.poison), times: 5, into: "hellfire")))
        add(.init("lightning", tags: [.lightning], rarity: .common, base: Effect(aoe: 2)))
        add(.init("ice_shard", tags: [.ice], rarity: .common, base: Effect(damage: 1, weaken: 2)))
        add(.init("poison", tags: [.poison], rarity: .common, base: Effect(poison: 3)))
        add(.init("rune_stone", tags: [.rune], rarity: .uncommon, base: Effect(fate: 2),
                  rules: [.multiplyNeighbors(.tag(.lightning), 2)]))
        add(.init("candle", tags: [.fire, .holy], rarity: .common, base: Effect(heal: 1),
                  rules: [.buffNeighbors(.tag(.fire), Effect(burn: 2))]))
        add(.init("bomb", tags: [.explosive], rarity: .uncommon, base: Effect(aoe: 4),
                  rules: [.perNeighbor(.tag(.fire), Effect(aoe: 4))]))

        // MARK: Light & stars
        add(.init("sun", tags: [.holy, .celestial], rarity: .uncommon, base: Effect(heal: 2),
                  rules: [.perOnReel(.tag(.celestial), Effect(block: 1, heal: 1))]))
        add(.init("moon", tags: [.celestial], rarity: .uncommon, base: Effect(fate: 3),
                  // Set bonus needs 2 of moon/sun/star (moon + either); all three pay both halves.
                  rules: [.setOnReel(["sun"], Effect(aoe: 4, fate: 6)), .setOnReel(["star"], Effect(aoe: 4, fate: 6))]))
        add(.init("star", tags: [.celestial, .luck], rarity: .uncommon, base: Effect(fate: 4),
                  rules: [.perOnReel(.tag(.celestial), Effect(fate: 2))]))
        add(.init("potion", tags: [.potion], rarity: .common, base: Effect(heal: 3),
                  evolve: EvolveRule(partner: .tag(.gem), times: 3, into: "elixir")))

        // MARK: Luck & riches
        add(.init("clover", tags: [.luck, .nature], rarity: .uncommon, base: Effect(gold: 1),
                  rules: [.multiplyNeighbors(.any, 1.5)]))
        add(.init("horseshoe", tags: [.luck], rarity: .common, base: Effect(gold: 1, fate: 1),
                  rules: [.perNeighbor(.tag(.luck), Effect(gold: 2))]))
        // Gold and gems also feed the Fate meter, so they help in battle and are not dead draws.
        add(.init("gold_nugget", tags: [.gold], rarity: .common, base: Effect(gold: 2, fate: 1)))
        add(.init("ruby", tags: [.gem], rarity: .uncommon, base: Effect(gold: 2, fate: 1),
                  rules: [.buffNeighbors(.tag(.fire), Effect(damage: 2)), .setOnReel(["ruby", "emerald", "sapphire"], Effect(gold: 10, fate: 5))]))
        add(.init("emerald", tags: [.gem], rarity: .uncommon, base: Effect(gold: 2, fate: 1),
                  rules: [.buffNeighbors(.tag(.poison), Effect(poison: 2))]))
        add(.init("sapphire", tags: [.gem], rarity: .uncommon, base: Effect(gold: 2, fate: 1),
                  rules: [.buffNeighbors(.tag(.ice), Effect(weaken: 2))]))
        add(.init("crown", tags: [.gold, .holy], rarity: .rare, base: Effect(gold: 3),
                  rules: [.perOnReel(.tag(.gem), Effect(damage: 2, gold: 2))]))
        add(.init("key", tags: [.tool], rarity: .common, base: Effect(gold: 1),
                  rules: [.cleanseNeighbors, .perNeighbor(.tag(.curse), Effect(gold: 3))]))
        add(.init("eye", tags: [.rune], rarity: .uncommon, base: Effect(fate: 2),
                  rules: [.cleanseNeighbors, .extraNudge]))
        add(.init("hourglass", tags: [.tool, .rune], rarity: .rare, base: Effect(fate: 2),
                  rules: [.extraHold, .extraNudge]))
        add(.init("anvil", tags: [.tool], rarity: .uncommon, base: Effect(block: 1),
                  rules: [.buffNeighbors(.tag(.blade), Effect(damage: 2)), .buffNeighbors(.tag(.blunt), Effect(damage: 2))]))

        // MARK: Dark
        add(.init("skull", tags: [.bone], rarity: .common, base: Effect(damage: 4, selfDamage: 1)))
        add(.init("bone", tags: [.bone], rarity: .common, base: Effect(damage: 2),
                  rules: [.perOnReel(.tag(.bone), Effect(damage: 1))],
                  evolve: EvolveRule(partner: .id("skull"), times: 5, into: "reaper_scythe")))
        add(.init("mushroom", tags: [.nature, .poison], rarity: .common, base: Effect(heal: 1, poison: 1)))
        add(.init("spider_web", tags: [.nature], rarity: .uncommon, base: Effect(weaken: 3),
                  rules: [.perNeighbor(.tag(.poison), Effect(poison: 2))]))

        // MARK: Hero symbols (art: prompts 179–182 in reelborn-prompts-v1.md)
        add(.init("cauldron", tags: [.potion, .poison], rarity: .uncommon, base: Effect(poison: 2),
                  rules: [.buffNeighbors(.tag(.poison), Effect(poison: 2))], hero: .witch))
        add(.init("black_cat", tags: [.luck, .nature], rarity: .uncommon, base: Effect(fate: 3),
                  rules: [.perOnReel(.tag(.fire), Effect(damage: 1))], hero: .witch))
        add(.init("voodoo_doll", tags: [.rune], rarity: .rare, base: Effect(weaken: 2),
                  rules: [.cleanseNeighbors, .perOnReel(.tag(.curse), Effect(damage: 5))], hero: .witch))
        add(.init("crystal_ball", tags: [.rune, .celestial], rarity: .rare, base: Effect(fate: 4),
                  rules: [.extraNudge, .extraHold], hero: .witch))
        add(.init("lockpick", tags: [.tool], rarity: .common, base: Effect(gold: 2), rules: [.extraNudge], hero: .rogue))
        add(.init("smoke_bomb", tags: [.explosive], rarity: .uncommon, base: Effect(block: 4, weaken: 2), hero: .rogue))
        add(.init("throwing_knives", family: "dagger", tags: [.blade], rarity: .uncommon, base: Effect(damage: 2),
                  rules: [.perOnReel(.id("dagger"), Effect(damage: 1))], hero: .rogue))
        add(.init("loaded_dice", tags: [.luck], rarity: .rare, base: Effect(gold: 3, fate: 3),
                  rules: [.perNeighbor(.tag(.luck), Effect(gold: 2))], hero: .rogue))
        add(.init("tombstone", tags: [.bone], rarity: .uncommon, base: Effect(block: 4),
                  rules: [.perNeighbor(.tag(.bone), Effect(block: 2))], hero: .necromancer))
        add(.init("soul_lantern", tags: [.bone, .holy], rarity: .uncommon, base: Effect(heal: 2),
                  rules: [.perOnReel(.tag(.bone), Effect(fate: 1))], hero: .necromancer))
        add(.init("raven", tags: [.nature, .bone], rarity: .common, base: Effect(damage: 2),
                  rules: [.perNeighbor(.tag(.bone), Effect(damage: 2))], hero: .necromancer))
        add(.init("bone_wand", tags: [.bone, .rune], rarity: .rare, base: Effect(aoe: 3),
                  rules: [.buffNeighbors(.tag(.bone), Effect(damage: 2))], hero: .necromancer))
        add(.init("mortar", tags: [.tool, .potion], rarity: .common, base: Effect(heal: 1),
                  rules: [.buffNeighbors(.tag(.potion), Effect(damage: 2, heal: 1))], hero: .alchemist))
        add(.init("fire_flask", tags: [.potion, .fire, .explosive], rarity: .uncommon, base: Effect(aoe: 3, burn: 2), hero: .alchemist))
        add(.init("philter", tags: [.potion, .gem], rarity: .uncommon, base: Effect(gold: 3),
                  rules: [.perNeighbor(.tag(.gem), Effect(gold: 2))], hero: .alchemist))
        add(.init("transmutation_circle", tags: [.rune, .gold], rarity: .rare, base: Effect(fate: 3),
                  rules: [.multiplyNeighbors(.tag(.potion), 1.5)], hero: .alchemist))

        // MARK: Special
        add(.init("wild", tags: [.wild], rarity: .rare, base: Effect(fate: 2)))
        add(.init("curse_chain", tags: [.curse], rarity: .common, base: .none, rules: [.silenceNeighbors]))
        add(.init("curse_eye", tags: [.curse], rarity: .common, base: Effect(selfDamage: 3)))

        // MARK: Evolved (art needed: prompts in the art list)
        add(.init("flame_sword", family: "sword", tags: [.blade, .fire], rarity: .rare,
                  base: Effect(damage: 6, burn: 3), evolvedOnly: true))
        add(.init("thunder_spear", family: "spear", tags: [.blade, .lightning], rarity: .rare,
                  base: Effect(damage: 3, aoe: 4), evolvedOnly: true))
        add(.init("aegis", family: "shield", tags: [.shield, .holy], rarity: .rare,
                  base: Effect(block: 9, heal: 1), evolvedOnly: true))
        add(.init("elixir", family: "potion", tags: [.potion, .gem, .holy], rarity: .rare,
                  base: Effect(heal: 6, gold: 1), evolvedOnly: true))   // gold 3 gave the alchemist ~5× the gold of other heroes
        // Evolutions for witch, rogue and necromancer. Art "sym_<id>" is owed (prompts 311–313);
        // until it arrives the base symbol's art stands in (drop the art: argument then).
        add(.init("hellfire", family: "fireball", tags: [.fire], rarity: .rare,
                  base: Effect(damage: 3, poison: 1, burn: 2), evolvedOnly: true))
        add(.init("fortune_blade", family: "dagger", tags: [.blade, .gold], rarity: .rare,
                  base: Effect(damage: 5, gold: 2), rules: [.perNeighbor(.id("dagger"), Effect(damage: 2))], evolvedOnly: true))
        add(.init("reaper_scythe", family: "bone", tags: [.bone, .blade], rarity: .rare,
                  base: Effect(damage: 3, aoe: 2), evolvedOnly: true))
        return s
    }()

    public static let byID: [String: SymbolDef] = Dictionary(uniqueKeysWithValues: symbols.map { ($0.id, $0) })

    /// Stand-in for an id that no longer exists (old save after a rename). Harmless and always present.
    public static let fallbackSymbolID = "potion"

    public static func isKnown(_ id: String) -> Bool { byID[id] != nil }

    /// Never crashes: an unknown id (only possible from an old save) resolves to the fallback symbol.
    public static func symbol(_ id: String) -> SymbolDef {
        if let d = byID[id] { return d }
        return byID[fallbackSymbolID] ?? symbols[0]
    }

    /// Symbols that can show up in rewards and shops for this hero.
    public static func rewardPool(for hero: HeroID) -> [SymbolDef] {
        symbols.filter { !$0.isCurse && !$0.evolvedOnly && ($0.hero == nil || $0.hero == hero) }
    }
}
