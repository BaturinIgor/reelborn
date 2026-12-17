/// What a symbol (or a whole spin) does this turn. All fields are additive.
public struct Effect: Codable, Equatable, Hashable {
    public var damage = 0      // single target
    public var aoe = 0         // every enemy
    public var block = 0
    public var heal = 0
    public var gold = 0
    public var fate = 0        // charges the ultimate meter
    public var poison = 0      // on target, ticks each enemy turn
    public var burn = 0        // on target, ticks once, stacks
    public var weaken = 0      // target deals this much less on its next attack
    public var selfDamage = 0  // curses, risky symbols

    public init(damage: Int = 0, aoe: Int = 0, block: Int = 0, heal: Int = 0, gold: Int = 0,
                fate: Int = 0, poison: Int = 0, burn: Int = 0, weaken: Int = 0, selfDamage: Int = 0) {
        self.damage = damage; self.aoe = aoe; self.block = block; self.heal = heal; self.gold = gold
        self.fate = fate; self.poison = poison; self.burn = burn; self.weaken = weaken; self.selfDamage = selfDamage
    }

    public static let none = Effect()

    public var isEmpty: Bool { self == Effect.none }

    /// Rough "how good is this" number, used by bots and reward ranking.
    public var value: Double {
        Double(damage) + Double(aoe) * 1.8 + Double(block) * 0.9 + Double(heal) * 1.1 + Double(gold) * 0.6
            + Double(fate) * 0.4 + Double(poison) * 1.3 + Double(burn) * 1.0 + Double(weaken) * 0.9
            - Double(selfDamage) * 1.2
    }

    public static func + (a: Effect, b: Effect) -> Effect {
        Effect(damage: a.damage + b.damage, aoe: a.aoe + b.aoe, block: a.block + b.block, heal: a.heal + b.heal,
               gold: a.gold + b.gold, fate: a.fate + b.fate, poison: a.poison + b.poison, burn: a.burn + b.burn,
               weaken: a.weaken + b.weaken, selfDamage: a.selfDamage + b.selfDamage)
    }

    public static func += (a: inout Effect, b: Effect) { a = a + b }

    /// Scales the "good" parts. Self damage and fate are never multiplied (fate comes from combos instead).
    public func scaled(_ m: Double) -> Effect {
        func s(_ v: Int) -> Int { Int((Double(v) * m).rounded()) }
        return Effect(damage: s(damage), aoe: s(aoe), block: s(block), heal: s(heal), gold: s(gold),
                      fate: fate, poison: s(poison), burn: s(burn), weaken: s(weaken), selfDamage: selfDamage)
    }
}
