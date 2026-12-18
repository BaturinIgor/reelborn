public enum NodeKind: String, Codable, CaseIterable {
    case fight, elite, event, shop, rest, forge, treasure, boss
    public var art: String { "node_\(rawValue)" }
}

public struct MapNode: Codable, Equatable, Identifiable {
    public var id: Int
    public var floor: Int
    public var col: Int
    public var kind: NodeKind
    public var next: [Int]
}

/// One act: 13 floors of branching paths plus the boss (floor 13).
public struct ActMap: Codable, Equatable {
    public var act: Int
    public var nodes: [MapNode]
    public static let floors = 13
    public static let width = 4

    /// Never crashes: an id that is not on the map (damaged save) gives an empty fight node with no exits.
    public func node(_ id: Int) -> MapNode {
        nodes.first { $0.id == id } ?? MapNode(id: id, floor: 0, col: 0, kind: .fight, next: [])
    }
    public func floor(_ f: Int) -> [MapNode] { nodes.filter { $0.floor == f } }

    public static func generate(act: Int, rng: inout SeededRNG) -> ActMap {
        var nodes: [MapNode] = []
        var id = 0
        var cols: [[Int]] = []
        for f in 0..<floors {
            let count = f == 0 ? 3 : rng.int(in: 2...4)
            let chosen = Array(rng.shuffled(Array(0..<width)).prefix(count)).sorted()
            cols.append(chosen)
            for c in chosen {
                nodes.append(MapNode(id: id, floor: f, col: c, kind: kind(floor: f, rng: &rng), next: []))
                id += 1
            }
        }
        let boss = MapNode(id: id, floor: floors, col: 1, kind: .boss, next: [])
        // Edges never cross: a staircase merge of two sorted floors gives every node a way in and out,
        // then a few extra forks are added only where they keep the drawing planar.
        for f in 0..<(floors - 1) {
            let here = nodes.indices.filter { nodes[$0].floor == f }.sorted { nodes[$0].col < nodes[$1].col }
            let there = nodes.indices.filter { nodes[$0].floor == f + 1 }.sorted { nodes[$0].col < nodes[$1].col }
            var edges: [(Int, Int)] = []
            var i = 0, j = 0
            edges.append((0, 0))
            while i < here.count - 1 || j < there.count - 1 {
                if i == here.count - 1 { j += 1 }
                else if j == there.count - 1 { i += 1 }
                else {
                    let di = abs(nodes[here[i + 1]].col - nodes[there[j]].col)
                    let dj = abs(nodes[here[i]].col - nodes[there[j + 1]].col)
                    if di < dj { i += 1 } else if dj < di { j += 1 } else { i += 1; j += 1 }
                }
                edges.append((i, j))
            }
            // Extra forks: (i, j+1) is planar when no edge (i', j') with i' > i, j' <= j exists — i.e. i is the last
            // node linking to j. Add one at about a third of the chances so there are real choices.
            for (a, b) in edges where b + 1 < there.count && rng.int(in: 0...2) == 0 {
                let crosses = edges.contains { $0.0 > a && $0.1 <= b }
                let dup = edges.contains { $0.0 == a && $0.1 == b + 1 }
                if !crosses && !dup && abs(nodes[here[a]].col - nodes[there[b + 1]].col) <= 1 { edges.append((a, b + 1)) }
            }
            for (a, b) in edges { nodes[here[a]].next.append(nodes[there[b]].id) }
        }
        for k in nodes.indices where nodes[k].floor == floors - 1 { nodes[k].next = [boss.id] }
        nodes.append(boss)
        // Never two shops or two rests in a row on one path: soften by turning repeats into fights.
        for k in nodes.indices {
            for n in nodes[k].next {
                guard let j = nodes.firstIndex(where: { $0.id == n }) else { continue }
                let a = nodes[k].kind, b = nodes[j].kind
                if a == b, [NodeKind.shop, .rest, .forge, .elite].contains(a), nodes[j].floor < floors - 1, nodes[j].floor != 6 {
                    nodes[j].kind = .fight
                }
            }
        }
        _ = cols
        return ActMap(act: act, nodes: nodes)
    }

    static func kind(floor f: Int, rng: inout SeededRNG) -> NodeKind {
        if f == 0 { return .fight }
        if f == 6 { return .treasure }
        if f == floors - 1 { return .rest }
        var table: [(NodeKind, Double)] = [(.fight, 0.45), (.event, 0.22)]
        if f >= 3 { table.append((.shop, 0.10)); table.append((.forge, 0.06)) }
        if f >= 4 { table.append((.elite, 0.12)) }
        if f >= 5 { table.append((.rest, 0.08)) }
        return rng.pick(table) { $0.1 }?.0 ?? .fight
    }
}
