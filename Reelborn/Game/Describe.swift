import UIKit
import ReelbornCore

/// Turns symbol data into short readable lines for cards, the codex and tooltips.
enum Describe {
    static func name(_ id: String) -> String {
        if id.hasPrefix("summon_") { return Loc.t("sym.summon", Loc.t("ally." + id.dropFirst(7))) }
        return Loc.t("sym.\(id)")
    }

    static func effect(_ e: Effect) -> String {
        var parts: [String] = []
        func add(_ v: Int, _ key: String) { if v != 0 { parts.append(Loc.t(key, v)) } }
        add(e.damage, "eff.damage"); add(e.aoe, "eff.aoe"); add(e.block, "eff.block"); add(e.heal, "eff.heal")
        add(e.poison, "eff.poison"); add(e.burn, "eff.burn"); add(e.weaken, "eff.weaken")
        add(e.gold, "eff.gold"); add(e.fate, "eff.fate"); add(e.selfDamage, "eff.self")
        return parts.joined(separator: ", ")
    }

    static func match(_ m: Match) -> String {
        if let id = m.id { return name(id) }
        if let t = m.tag { return Loc.t("tag.\(t.rawValue)") }
        return Loc.t("rule.any")
    }

    static func rule(_ r: Rule) -> String {
        switch r {
        case .perNeighbor(let m, let e): return Loc.t("rule.perNeighbor", "+" + effect(e), match(m))
        case .perOnReel(let m, let e): return Loc.t("rule.perOnReel", "+" + effect(e), match(m))
        case .buffNeighbors(let m, let e): return Loc.t("rule.buffNeighbors", match(m), "+" + effect(e))
        case .multiplyNeighbors(let m, let x):
            let s = x.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(x))" : String(format: "%.1f", x)
            return Loc.t("rule.multiplyNeighbors", match(m), s)
        case .setOnReel(let ids, let e): return Loc.t("rule.setOnReel", ids.map(name).joined(separator: " + "), effect(e))
        case .cleanseNeighbors: return Loc.t("rule.cleanse")
        case .silenceNeighbors: return Loc.t("rule.silence")
        case .extraHold: return Loc.t("rule.extraHold")
        case .extraNudge: return Loc.t("rule.extraNudge")
        }
    }

    /// Base effect first, then each rule, then how it evolves.
    static func lines(_ d: SymbolDef) -> [String] {
        var out: [String] = []
        let base = effect(d.base)
        if !base.isEmpty { out.append(base.prefix(1).uppercased() + base.dropFirst()) }
        for r in d.rules { let s = rule(r); out.append(s.prefix(1).uppercased() + s.dropFirst()) }
        if let ev = d.evolve { out.append("→ " + Loc.t("rule.evolve", ev.times, match(ev.partner))) }
        return out
    }

    static func outcome(_ o: Outcome) -> String {
        switch o {
        case .gold(let g): return Loc.t("out.gold", g)
        case .hp(let h): return Loc.t("out.hp", h)
        case .hpPercent(let p): return Loc.t("out.hpPercent", p)
        case .maxHP(let m): return Loc.t("out.maxHP", m)
        case .addSymbol(let id): return Loc.t("out.addSymbol", name(id))
        case .addRandom(let r): return Loc.t("out.addRandom", Loc.t("rarity.\(r.rawValue)").lowercased())
        case .addCurse: return Loc.t("out.addCurse")
        case .removeRandom: return Loc.t("out.removeRandom")
        case .removeCurses(let n): return Loc.t("out.removeCurses", n)
        case .upgradeRandom(let n): return Loc.t("out.upgradeRandom", n)
        case .duplicateRandom: return Loc.t("out.duplicateRandom")
        case .arcanaRandom: return Loc.t("out.arcanaRandom")
        case .allyRandom: return Loc.t("out.allyRandom")
        case .fate(let f): return Loc.t("out.fate", f)
        case .gamble(let c, let w, let l):
            return Loc.t("out.gamble", Int(c * 100), outcomes(w), outcomes(l))
        }
    }

    static func outcomes(_ list: [Outcome]) -> String {
        list.isEmpty ? Loc.t("out.nothing") : list.map(outcome).joined(separator: ", ")
    }

    /// The colour of a symbol's element (first matching tag), used to tint its reel cell. nil = no tint.
    static func elementColor(_ d: SymbolDef) -> UIColor? {
        let order: [(Tag, UIColor)] = [
            (.curse, UIColor(red: 0.62, green: 0.20, blue: 0.85, alpha: 1)),
            (.fire, UIColor(red: 1.00, green: 0.42, blue: 0.12, alpha: 1)),
            (.explosive, UIColor(red: 1.00, green: 0.35, blue: 0.10, alpha: 1)),
            (.ice, UIColor(red: 0.35, green: 0.85, blue: 1.00, alpha: 1)),
            (.lightning, UIColor(red: 1.00, green: 0.90, blue: 0.30, alpha: 1)),
            (.poison, UIColor(red: 0.40, green: 0.95, blue: 0.30, alpha: 1)),
            (.nature, UIColor(red: 0.45, green: 0.85, blue: 0.35, alpha: 1)),
            (.holy, UIColor(red: 1.00, green: 0.85, blue: 0.45, alpha: 1)),
            (.celestial, UIColor(red: 0.55, green: 0.65, blue: 1.00, alpha: 1)),
            (.gold, UIColor(red: 1.00, green: 0.78, blue: 0.20, alpha: 1)),
            (.gem, UIColor(red: 0.85, green: 0.35, blue: 1.00, alpha: 1)),
            (.luck, UIColor(red: 0.35, green: 1.00, blue: 0.55, alpha: 1)),
            (.potion, UIColor(red: 1.00, green: 0.35, blue: 0.55, alpha: 1)),
            (.bone, UIColor(red: 0.90, green: 0.88, blue: 0.75, alpha: 1)),
            (.rune, UIColor(red: 0.40, green: 0.70, blue: 1.00, alpha: 1)),
            (.shield, UIColor(red: 0.45, green: 0.65, blue: 1.00, alpha: 1)),
            (.banner, UIColor(red: 1.00, green: 0.30, blue: 0.30, alpha: 1)),
            (.blade, UIColor(red: 1.00, green: 0.45, blue: 0.35, alpha: 1)),
            (.arrow, UIColor(red: 0.95, green: 0.60, blue: 0.35, alpha: 1)),
            (.blunt, UIColor(red: 0.95, green: 0.60, blue: 0.35, alpha: 1)),
            (.tool, UIColor(red: 0.80, green: 0.70, blue: 0.55, alpha: 1)),
        ]
        return order.first { d.tags.contains($0.0) }?.1
    }

    static func rarityColor(_ r: Rarity) -> UIColor {
        switch r {
        case .common: return Theme.cream
        case .uncommon: return Theme.block
        case .rare: return Theme.fate
        case .legendary: return Theme.gold
        }
    }
}

