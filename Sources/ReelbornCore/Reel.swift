/// Grid position. Column 0 is the left, row 0 is the top.
public struct Cell: Codable, Hashable {
    public var col: Int
    public var row: Int
    public init(_ col: Int, _ row: Int) { self.col = col; self.row = row }
}

/// The magic machine: `cols` spinning columns, `rows` visible rows.
/// Each column holds a strip of rows + 2 symbols so "Nudge" can reveal the one above or below.
public struct Reel: Codable, Equatable {
    public var cols: Int
    public var rows: Int
    /// strips[col] has rows + 2 entries; visible window starts at offsets[col] (0...2).
    public var strips: [[SymbolInstance]]
    public var offsets: [Int]

    public init(cols: Int, rows: Int) {
        self.cols = cols; self.rows = rows; strips = Array(repeating: [], count: cols); offsets = Array(repeating: 1, count: cols)
    }

    public func at(_ c: Cell) -> SymbolInstance { strips[c.col][offsets[c.col] + c.row] }

    public var cells: [Cell] { (0..<cols).flatMap { c in (0..<rows).map { r in Cell(c, r) } } }

    public var visible: [[SymbolInstance]] { (0..<cols).map { c in (0..<rows).map { at(Cell(c, $0)) } } }

    public func neighbors(_ c: Cell) -> [Cell] {
        var out: [Cell] = []
        for dc in -1...1 { for dr in -1...1 where !(dc == 0 && dr == 0) {
            let n = Cell(c.col + dc, c.row + dr)
            if n.col >= 0, n.col < cols, n.row >= 0, n.row < rows { out.append(n) }
        } }
        return out
    }

    /// Every cell draws independently from the bag (with replacement), so a thin bag is a strong bag.
    public mutating func spin(columns: [Int], bag: [SymbolInstance], rng: inout SeededRNG) {
        guard !bag.isEmpty else { return }
        for c in columns {
            strips[c] = (0..<(rows + 2)).map { _ in bag[rng.int(bag.count)] }
            offsets[c] = 1
        }
    }

    public mutating func spinAll(bag: [SymbolInstance], rng: inout SeededRNG) {
        spin(columns: Array(0..<cols), bag: bag, rng: &rng)
    }

    /// Shift a column one step. `up = true` shows the symbol that was above. Returns false at the end of the strip.
    @discardableResult
    public mutating func nudge(col: Int, up: Bool) -> Bool {
        let o = offsets[col] + (up ? -1 : 1)
        guard o >= 0, o + rows <= strips[col].count else { return false }
        offsets[col] = o
        return true
    }

    /// Put a specific symbol into a visible cell (bosses do this with curses).
    public mutating func replace(_ c: Cell, with s: SymbolInstance) { strips[c.col][offsets[c.col] + c.row] = s }
}
