/// Deterministic RNG (SplitMix64). Same seed → same run, used for daily runs, replays and bots.
public struct SeededRNG: RandomNumberGenerator, Codable, Equatable {
    public private(set) var state: UInt64

    public init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    public mutating func int(_ upper: Int) -> Int { upper <= 1 ? 0 : Int(next() % UInt64(upper)) }
    public mutating func int(in range: ClosedRange<Int>) -> Int { range.lowerBound + int(range.count) }
    public mutating func chance(_ p: Double) -> Bool { Double(next() % 1_000_000) / 1_000_000 < p }
    public mutating func pick<T>(_ items: [T]) -> T? { items.isEmpty ? nil : items[int(items.count)] }

    /// Weighted pick; weights <= 0 are skipped.
    public mutating func pick<T>(_ items: [T], weight: (T) -> Double) -> T? {
        let total = items.reduce(0) { $0 + max(0, weight($1)) }
        guard total > 0 else { return nil }
        var r = Double(next() % 1_000_000) / 1_000_000 * total
        for item in items {
            let w = max(0, weight(item))
            if w <= 0 { continue }
            if r < w { return item }
            r -= w
        }
        return items.last { weight($0) > 0 }
    }

    public mutating func shuffled<T>(_ items: [T]) -> [T] {
        var a = items
        if a.count < 2 { return a }
        for i in stride(from: a.count - 1, to: 0, by: -1) { a.swapAt(i, int(i + 1)) }
        return a
    }

    /// Derive an independent stream (e.g. map vs. battle) so one system's draws don't shift another's.
    public mutating func fork() -> SeededRNG { SeededRNG(seed: next()) }

    /// Seed for the daily run: same for every player on a given day.
    public static func dailySeed(year: Int, month: Int, day: Int) -> UInt64 {
        var r = SeededRNG(seed: UInt64(year * 10_000 + month * 100 + day))
        return r.next()
    }
}
