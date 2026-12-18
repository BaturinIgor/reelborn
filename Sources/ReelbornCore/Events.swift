/// What a choice in an event (or a talent, or a reward) does to the run.
public indirect enum Outcome: Codable, Equatable {
    case gold(Int)
    case hp(Int)                 // negative = damage (leaves at least 1, except on the losing side of a gamble)
    case hpPercent(Int)          // heal % of max HP
    case maxHP(Int)
    case addSymbol(String)
    case addRandom(Rarity)       // random symbol of at least this rarity for the hero
    case addCurse                // permanent curse in the bag until removed
    case removeRandom
    case removeCurses(Int)
    case upgradeRandom(Int)
    case duplicateRandom
    case arcanaRandom
    case allyRandom
    case fate(Int)
    case gamble(chance: Double, win: [Outcome], lose: [Outcome])
}

public struct EventChoice: Codable, Equatable {
    /// Localization key: "event.<event>.<choice>".
    public var id: String
    public var cost: Int          // gold needed (0 = free)
    public var outcomes: [Outcome]
}

public struct EventDef: Codable, Equatable, Identifiable {
    public var id: String
    public var choices: [EventChoice]
    public var art: String { "event_\(id)" }
}

public enum Events {
    public static let all: [EventDef] = [
        EventDef(id: "altar", choices: [
            EventChoice(id: "blood", cost: 0, outcomes: [.hp(-9), .addRandom(.rare)]),
            EventChoice(id: "pray", cost: 0, outcomes: [.hpPercent(20)]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "fortune_teller", choices: [
            EventChoice(id: "pay", cost: 45, outcomes: [.arcanaRandom]),
            EventChoice(id: "draw", cost: 0, outcomes: [.gamble(chance: 0.5, win: [.gold(70), .fate(30)], lose: [.addCurse])]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "fountain", choices: [
            EventChoice(id: "drink", cost: 0, outcomes: [.hpPercent(30)]),
            EventChoice(id: "coin", cost: 15, outcomes: [.upgradeRandom(2)]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "grave", choices: [
            EventChoice(id: "dig", cost: 0, outcomes: [.addRandom(.uncommon), .addRandom(.uncommon), .addCurse]),
            EventChoice(id: "honor", cost: 0, outcomes: [.maxHP(6)]),
        ]),
        EventDef(id: "merchant", choices: [
            EventChoice(id: "trade", cost: 0, outcomes: [.removeRandom, .addRandom(.rare)]),
            EventChoice(id: "potion", cost: 30, outcomes: [.addSymbol("potion"), .hpPercent(15)]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "bridge", choices: [
            EventChoice(id: "run", cost: 0, outcomes: [.gamble(chance: 0.6, win: [.gold(55)], lose: [.hp(-12)])]),
            EventChoice(id: "around", cost: 0, outcomes: [.fate(15)]),
        ]),
        EventDef(id: "mushrooms", choices: [
            EventChoice(id: "eat", cost: 0, outcomes: [.gamble(chance: 0.55, win: [.maxHP(8), .hpPercent(10)], lose: [.hp(-10)])]),
            EventChoice(id: "gather", cost: 0, outcomes: [.addSymbol("mushroom"), .addSymbol("mushroom")]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "mirror", choices: [
            EventChoice(id: "look", cost: 0, outcomes: [.duplicateRandom]),
            EventChoice(id: "shatter", cost: 0, outcomes: [.removeCurses(3), .hp(-5)]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        // Story events (the Weaver's world). Art from Igor's prompts 314–321; until then `standIn` art is shown.
        EventDef(id: "spinner", choices: [
            EventChoice(id: "retie", cost: 0, outcomes: [.hp(-8), .upgradeRandom(3)]),
            EventChoice(id: "listen", cost: 0, outcomes: [.fate(30)]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "thread_shrine", choices: [
            EventChoice(id: "tie", cost: 0, outcomes: [.removeCurses(2), .hpPercent(15)]),
            EventChoice(id: "take", cost: 0, outcomes: [.gold(75), .addCurse]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "fallen_knight", choices: [
            EventChoice(id: "bury", cost: 0, outcomes: [.maxHP(6)]),
            EventChoice(id: "blade", cost: 0, outcomes: [.addSymbol("sword"), .addRandom(.uncommon), .hp(-5)]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "sphinx", choices: [
            // A real riddle, not a coin flip: the story's answer ("your own") wins; the odds stay hidden in the UI.
            EventChoice(id: "answer_own", cost: 0, outcomes: [.arcanaRandom, .fate(20)]),
            EventChoice(id: "answer_gold", cost: 0, outcomes: [.hp(-10)]),
            EventChoice(id: "answer_none", cost: 0, outcomes: [.addCurse]),
            EventChoice(id: "pay", cost: 40, outcomes: [.addRandom(.rare)]),
        ]),
        EventDef(id: "forge_spirit", choices: [
            EventChoice(id: "temper", cost: 25, outcomes: [.upgradeRandom(3)]),
            EventChoice(id: "melt", cost: 0, outcomes: [.removeRandom, .removeRandom, .gold(25)]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "star_well", choices: [
            EventChoice(id: "gaze", cost: 0, outcomes: [.gamble(chance: 0.6, win: [.addRandom(.rare), .fate(20)], lose: [.addCurse])]),
            EventChoice(id: "drink", cost: 0, outcomes: [.hpPercent(25)]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "squire", choices: [
            EventChoice(id: "hire", cost: 60, outcomes: [.allyRandom]),
            EventChoice(id: "train", cost: 0, outcomes: [.upgradeRandom(1), .gold(20)]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
        EventDef(id: "loom_shard", choices: [
            EventChoice(id: "weave", cost: 0, outcomes: [.duplicateRandom, .duplicateRandom, .hp(-9)]),
            EventChoice(id: "sell", cost: 0, outcomes: [.gold(85)]),
            EventChoice(id: "leave", cost: 0, outcomes: []),
        ]),
    ]
    /// Shown until Igor's illustration for a new event arrives.
    public static let standIn: [String: String] = [
        "spinner": "story_01_loom", "thread_shrine": "event_altar", "fallen_knight": "event_grave", "sphinx": "event_fortune_teller",
        "forge_spirit": "bg_forge", "star_well": "event_fountain", "squire": "story_04_oath", "loom_shard": "story_02_cut",
    ]
    public static let byID: [String: EventDef] = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

    /// Never crashes: an unknown id (old save after a rename) gives an event whose only choice is to leave.
    public static func event(_ id: String) -> EventDef {
        byID[id] ?? EventDef(id: id, choices: [EventChoice(id: "leave", cost: 0, outcomes: [])])
    }
}
