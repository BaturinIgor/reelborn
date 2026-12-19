/// A line of 3+ symbols of one family (2+ with the Magician; wilds join any family).
public struct Combo: Codable, Equatable {
    public var family: String
    public var cells: [Cell]
    public var multiplier: Double
    public var isColumn: Bool
}

/// Modifiers that come from outside the reel: arcana, ultimate, allies, omens.
public struct ResolveModifiers: Codable, Equatable {
    public var tagMultiplier: [Tag: Double] = [:]
    public var tagFlat: [Tag: Effect] = [:]
    public var globalMultiplier: Double = 1
    public var comboFate: Int = 10
    public var fateMultiplier: Double = 1
    public var lineBonus: Double = 0
    /// Shortest run that counts as a line. The Magician lowers it to 2, and every line then pays
    /// like one symbol longer (2 → ×2, 3 → ×3, 4 → ×5).
    public var minLine: Int = 3
    public init() {}
}

public struct SpinResult: Codable, Equatable {
    public var total: Effect
    public var perCell: [Cell: Effect]
    public var combos: [Combo]
    public var silenced: Set<Cell>
    /// Instances that grew toward evolution this spin (for the "glow" animation).
    public var evolveTicks: [Int]
    public var extraHolds: Int
    public var extraNudges: Int
    /// Set bonuses that fired (moon+sun+star, three gems) — big moments for the UI.
    public var setsFired: [String]
    /// Damage + area damage before lines and arcana/ultimate multipliers: the "chips" half of the tally (base × mult).
    public var baseDamage: Int = 0
}

public enum Resolver {
    public static func resolve(_ reel: Reel, mods: ResolveModifiers = ResolveModifiers()) -> SpinResult {
        let cells = reel.cells
        var def: [Cell: SymbolDef] = [:]
        var inst: [Cell: SymbolInstance] = [:]
        for c in cells { let i = reel.at(c); inst[c] = i; def[c] = Catalog.symbol(i.defID) }

        // 1. Curses silence neighbours, unless a cleanser touches the curse.
        var cleansed = Set<Cell>()
        for c in cells where def[c]!.rules.contains(.cleanseNeighbors) {
            for n in reel.neighbors(c) where def[n]!.isCurse { cleansed.insert(n) }
        }
        var silenced = Set<Cell>()
        for c in cells where def[c]!.rules.contains(.silenceNeighbors) && !cleansed.contains(c) {
            for n in reel.neighbors(c) where !def[n]!.isCurse { silenced.insert(n) }
        }
        func active(_ c: Cell) -> Bool { !silenced.contains(c) && !cleansed.contains(c) }
        /// Counts for "per curse" rules: a cleansed curse is still on the reel (the key/doll pays for it).
        func present(_ c: Cell) -> Bool { active(c) || cleansed.contains(c) }

        // 2. Base effects + self rules.
        var eff: [Cell: Effect] = [:]
        var setsFired: [String] = []
        var extraHolds = 0, extraNudges = 0
        let reelIDs = Set(cells.filter(active).map { def[$0]!.id })
        for c in cells {
            let d = def[c]!
            guard active(c) else { eff[c] = Effect.none; continue }
            var e = d.base.scaled(inst[c]!.levelMultiplier)
            e.fate = d.base.fate
            e.selfDamage = d.base.selfDamage
            for r in d.rules {
                switch r {
                case let .perNeighbor(m, add):
                    e += add.scaled(Double(reel.neighbors(c).filter { present($0) && m.matches(def[$0]!) }.count))
                case let .perOnReel(m, add):
                    e += add.scaled(Double(cells.filter { $0 != c && present($0) && m.matches(def[$0]!) }.count))
                case let .setOnReel(ids, add):
                    if ids.allSatisfy(reelIDs.contains) { e += add; if !setsFired.contains(d.id) { setsFired.append(d.id) } }
                case .extraHold: extraHolds += 1
                case .extraNudge: extraNudges += 1
                default: break
                }
            }
            for t in d.tags { if let f = mods.tagFlat[t] { e += f } }
            eff[c] = e
        }

        // 3. Neighbour buffs (flat) then multipliers.
        for c in cells where active(c) {
            for r in def[c]!.rules {
                if case let .buffNeighbors(m, add) = r {
                    for n in reel.neighbors(c) where active(n) && m.matches(def[n]!) { eff[n]! += add }
                }
            }
        }
        for c in cells where active(c) {
            for r in def[c]!.rules {
                if case let .multiplyNeighbors(m, k) = r {
                    for n in reel.neighbors(c) where active(n) && m.matches(def[n]!) { eff[n] = eff[n]!.scaled(k) }
                }
            }
        }

        let baseDamage = cells.reduce(0) { active($1) ? $0 + (eff[$1]?.damage ?? 0) + (eff[$1]?.aoe ?? 0) : $0 }
        // 4. Lines.
        let combos = findCombos(reel: reel, def: def, active: active, lineBonus: mods.lineBonus, minLine: mods.minLine)
        // A cell in a row line and a column line takes the bigger multiplier, not the product.
        var cellMult: [Cell: Double] = [:]
        for combo in combos { for c in combo.cells { cellMult[c] = max(cellMult[c] ?? 1, combo.multiplier) } }
        for (c, m) in cellMult { eff[c] = eff[c]!.scaled(m) }

        // 5. Tag multipliers (arcana / ultimate) and global.
        for c in cells where active(c) {
            var m = mods.globalMultiplier
            for t in def[c]!.tags { if let k = mods.tagMultiplier[t] { m *= k } }
            if m != 1 { eff[c] = eff[c]!.scaled(m) }
        }

        // 6. Evolution progress: a symbol next to its partner grows.
        var ticks: [Int] = []
        for c in cells where active(c) {
            if let ev = def[c]!.evolve, reel.neighbors(c).contains(where: { active($0) && ev.partner.matches(def[$0]!) }) {
                ticks.append(inst[c]!.id)
            }
        }

        var total = cells.reduce(Effect.none) { $0 + eff[$1]! }
        total.fate = Int((Double(total.fate + combos.count * mods.comboFate) * mods.fateMultiplier).rounded())
        return SpinResult(total: total, perCell: eff, combos: combos, silenced: silenced, evolveTicks: ticks,
                          extraHolds: extraHolds, extraNudges: extraNudges, setsFired: setsFired, baseDamage: baseDamage)
    }

    static func lineMultiplier(_ n: Int, bonus: Double) -> Double {
        switch n { case ..<3: return 1; case 3: return 2 + bonus; case 4: return 3 + bonus; default: return 5 + bonus }
    }

    static func findCombos(reel: Reel, def: [Cell: SymbolDef], active: (Cell) -> Bool, lineBonus: Double, minLine: Int = 3) -> [Combo] {
        var out: [Combo] = []
        let minLen = max(2, minLine)
        // With a shorter minimum, each line pays like one that is (3 - minLen) symbols longer.
        let shift = 3 - minLen
        func runs(_ line: [Cell], isColumn: Bool) {
            var i = 0
            while i < line.count {
                // Try every family that could start here (wild can be anything).
                var best: (fam: String, len: Int)? = nil
                let start = line[i]
                let candidates: [String] = {
                    guard active(start), !def[start]!.isCurse else { return [] }
                    if !def[start]!.isWild { return [def[start]!.family] }
                    return Array(Set(line[i...].compactMap { c -> String? in
                        guard active(c), let d = def[c], !d.isWild, !d.isCurse else { return nil }
                        return d.family
                    }))
                }()
                for fam in candidates {
                    var j = i
                    while j < line.count, active(line[j]), let d = def[line[j]], !d.isCurse, d.isWild || d.family == fam { j += 1 }
                    if j - i >= minLen, best == nil || j - i > best!.len { best = (fam, j - i) }
                }
                if let b = best {
                    let cs = Array(line[i..<(i + b.len)])
                    // All-wild lines count as wild family.
                    let fam = cs.allSatisfy { def[$0]!.isWild } ? "wild" : b.fam
                    out.append(Combo(family: fam, cells: cs, multiplier: lineMultiplier(b.len + shift, bonus: lineBonus), isColumn: isColumn))
                    i += b.len
                } else { i += 1 }
            }
        }
        for r in 0..<reel.rows { runs((0..<reel.cols).map { Cell($0, r) }, isColumn: false) }
        if reel.rows >= minLen { for c in 0..<reel.cols { runs((0..<reel.rows).map { Cell(c, $0) }, isColumn: true) } }
        return out
    }
}
