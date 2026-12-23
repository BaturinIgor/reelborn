import Foundation

/// The Hall of Glory (1.0.2). Every achievement is read from the saved `Profile`, so there is nothing extra to
/// save or to merge between devices, and a 1.0 player gets everything already earned the first time the hall opens.
/// The same ids go to Game Center (`gameCenterID`); the game draws its own screen and never opens Apple's.
public enum Achievement: Hashable, CaseIterable {
    /// One per tarot milestone (22): the feat that unlocks that arcana.
    case arcana(Milestone)
    /// This hero's first win over the Weaver: the Star of Fate keepsake.
    case starOfFate(HeroID)
    case omen5, omen10
    case weeklyTrial, sevenDailies
    case runs25, kills1000

    public static var allCases: [Achievement] {
        Milestone.allCases.map { .arcana($0) } + HeroID.allCases.map { .starOfFate($0) }
            + [.omen5, .omen10, .weeklyTrial, .sevenDailies, .runs25, .kills1000]
    }

    /// Stable id: the text key in the app («ach.<id>») and, with the prefix, the Game Center id.
    public var id: String {
        switch self {
        case .arcana(let m): return "arcana_\(m.rawValue)"
        case .starOfFate(let h): return "star_\(h.rawValue)"
        case .omen5: return "omen5"
        case .omen10: return "omen10"
        case .weeklyTrial: return "weekly"
        case .sevenDailies: return "daily7"
        case .runs25: return "runs25"
        case .kills1000: return "kills1000"
        }
    }

    public var gameCenterID: String { "rb.ach." + id }

    /// How far the player is, as (have, need). `have` is capped at `need`; earned means have == need.
    public func progress(in p: Profile) -> (have: Int, need: Int) {
        func flag(_ ok: Bool) -> (Int, Int) { (ok ? 1 : 0, 1) }
        func count(_ n: Int, _ need: Int) -> (Int, Int) { (min(max(0, n), need), need) }
        let topOmen = (p.omenBeaten.values.max() ?? -1) + 1          // omens beaten: omen 0 beaten = 1
        switch self {
        case .arcana(let m): return flag(p.milestones.contains(m))
        case .starOfFate(let h): return flag(p.winsByHero.contains(h))
        case .omen5: return count(topOmen - 1, 5)                      // beat omen 5 = omens 1...5
        case .omen10: return count(topOmen - 1, 10)
        case .weeklyTrial: return flag(p.dailyBest.contains { $0.key.contains("-W") && $0.value > 0 })
        case .sevenDailies: return count(p.dailyBest.filter { !$0.key.contains("-W") && $0.value > 0 }.count, 7)
        case .runs25: return count(p.runs, 25)
        case .kills1000: return count(p.totalKills, 1000)
        }
    }

    public func earned(in p: Profile) -> Bool { let g = progress(in: p); return g.have >= g.need }

    /// Everything earned in this profile, in the hall's order.
    public static func earned(in p: Profile) -> [Achievement] { allCases.filter { $0.earned(in: p) } }
}
