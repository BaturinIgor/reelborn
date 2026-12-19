import SpriteKit
import ReelbornCore

/// The magic machine: Igor's frame (border 9-sliced so it fits 5x3 up to 6x4), one drawn slot per
/// cell, and a cropped strip per column that spins.
final class ReelView: SKNode {
    // Frame geometry in texture pixels (machine_frame 1094x697, window 855x469 for 5x3).
    private static let tex = CGSize(width: 1094, height: 697)
    private static let cellPx = CGSize(width: 171, height: 156.33)
    private static let border = (l: 110.0, r: 129.0, t: 137.0, b: 91.0)

    let cols: Int
    let rows: Int
    let cw: CGFloat
    let ch: CGFloat
    private(set) var frameSize = CGSize.zero
    private(set) var window = CGRect.zero

    private var strips: [SKNode] = []
    private var cells: [[SKSpriteNode]] = []      // [col][row] current visible symbol sprites
    private var locks: [SKSpriteNode] = []
    private let symbolSide: CGFloat

    /// Size of the whole machine for a given cell width.
    static func frameSize(cols: Int, rows: Int, cellWidth cw: CGFloat) -> CGSize {
        let ch = cw * cellPx.height / cellPx.width
        let kb = borderScale(cols: cols, rows: rows, cellWidth: cw)
        return CGSize(width: cw * CGFloat(cols) + (border.l + border.r) * kb,
                      height: ch * CGFloat(rows) + (border.t + border.b) * kb)
    }

    /// Points per border texture pixel. The frame art is drawn for 5x3; a smaller reel gets a
    /// proportionally thinner border so the 9-slice never has to shrink (corners would overlap).
    static func borderScale(cols: Int, rows: Int, cellWidth cw: CGFloat) -> CGFloat {
        cw / cellPx.width * min(1, CGFloat(cols) / 5, CGFloat(rows) / 3)
    }

    /// Largest cell width so the machine fits `box`.
    static func cellWidth(cols: Int, rows: Int, fitting box: CGSize) -> CGFloat {
        let one = frameSize(cols: cols, rows: rows, cellWidth: 1)
        return min(box.width / one.width, box.height / one.height)
    }

    /// Side gears and their turn direction/speed factor.
    private var gears: [(SKSpriteNode, CGFloat)] = []

    /// Idle gears creep; during a spin they race.
    func setGears(fast: Bool) {
        for (g, k) in gears {
            g.removeAction(forKey: "turn")
            let a = SKAction.repeatForever(.rotate(byAngle: k * .pi * 2, duration: fast ? 1.2 : 24))
            g.run(a, withKey: "turn")
        }
    }

    init(cols: Int, rows: Int, cellWidth: CGFloat) {
        self.cols = cols; self.rows = rows; cw = cellWidth
        ch = cellWidth * Self.cellPx.height / Self.cellPx.width
        symbolSide = min(cw, ch) * 0.84
        super.init()
        build()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        let b = Self.border
        let k = Self.borderScale(cols: cols, rows: rows, cellWidth: cw)   // points per border pixel
        frameSize = Self.frameSize(cols: cols, rows: rows, cellWidth: cw)
        let l = CGFloat(b.l) * k, r = CGFloat(b.r) * k, t = CGFloat(b.t) * k, bt = CGFloat(b.b) * k
        window = CGRect(x: -frameSize.width / 2 + l, y: -frameSize.height / 2 + bt,
                        width: frameSize.width - l - r, height: frameSize.height - t - bt)

        let well = SKSpriteNode(color: UIColor(red: 0.06, green: 0.07, blue: 0.11, alpha: 1), size: window.insetBy(dx: -4, dy: -4).size)
        well.position = CGPoint(x: window.midX, y: window.midY)
        well.zPosition = 0
        addChild(well)

        // Border: natural 5x3 size, centre stretched by scale (centerRect keeps the ornaments).
        let base = CGSize(width: Self.tex.width * k, height: Self.tex.height * k)
        let border = SKSpriteNode(texture: Art.tex("machine_border"), size: base)
        border.centerRect = CGRect(x: b.l / Self.tex.width, y: b.b / Self.tex.height,
                                   width: (Self.tex.width - b.l - b.r) / Self.tex.width,
                                   height: (Self.tex.height - b.t - b.b) / Self.tex.height)
        border.xScale = frameSize.width / base.width
        border.yScale = frameSize.height / base.height
        border.position = .zero
        border.zPosition = 30
        addChild(border)

        // Clockwork from the style anchor: a big and a small gear half hidden behind each side of the
        // frame, and a rune glow breathing behind it. The gears creep while idle and race during a spin.
        if Art.has("machine_runes_glow_additive") {
            let glow = Art.sprite("machine_runes_glow_additive", width: frameSize.width * 1.18)
            glow.blendMode = .add; glow.alpha = 0.35; glow.zPosition = -1
            glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.55, duration: 1.6), .fadeAlpha(to: 0.3, duration: 1.6)])))
            addChild(glow)
        }
        if Art.has("machine_gear_big") {
            let big = frameSize.height * 0.42, small = frameSize.height * 0.28
            for side: CGFloat in [-1, 1] {
                let g1 = Art.sprite("machine_gear_big", side: big)
                g1.position = CGPoint(x: side * (frameSize.width / 2 - big * 0.12), y: frameSize.height * 0.12)
                g1.zPosition = 25
                let g2 = Art.sprite("machine_gear_small", side: small)
                g2.position = CGPoint(x: side * (frameSize.width / 2 - small * 0.05), y: -frameSize.height * 0.24)
                g2.zPosition = 25
                addChild(g1); addChild(g2)
                gears.append((g1, -side)); gears.append((g2, side * 1.6))
            }
            setGears(fast: false)
        }

        for c in 0..<cols {
            for r in 0..<rows {
                let slot = SKSpriteNode(texture: Art.tex("machine_slot"), size: CGSize(width: cw, height: ch))
                slot.position = center(Cell(c, r))
                slot.zPosition = 1
                addChild(slot)
            }
            // One crop node for the whole window (5 stencil passes per frame before).
            if sharedCrop == nil {
                let crop = SKCropNode()
                let mask = SKSpriteNode(color: .white, size: CGSize(width: window.width, height: ch * CGFloat(rows)))
                mask.position = CGPoint(x: window.midX, y: window.midY)
                crop.maskNode = mask
                crop.zPosition = 5
                addChild(crop)
                sharedCrop = crop
            }
            let strip = SKNode()
            sharedCrop?.addChild(strip)
            strips.append(strip)
            cells.append([])

            let lock = Art.sprite("hold_lock", side: cw * 0.62)
            lock.position = CGPoint(x: colX(c), y: window.minY + ch * 0.12)
            lock.zPosition = 40
            lock.alpha = 0
            addChild(lock)
            locks.append(lock)
        }
    }

    func colX(_ c: Int) -> CGFloat { window.minX + (CGFloat(c) + 0.5) * cw }
    func rowY(_ r: Int) -> CGFloat { window.maxY - (CGFloat(r) + 0.5) * ch }
    func center(_ cell: Cell) -> CGPoint { CGPoint(x: colX(cell.col), y: rowY(cell.row)) }

    /// Column under a point in this node's space (nil outside the window).
    func column(at p: CGPoint) -> Int? {
        guard window.insetBy(dx: 0, dy: -ch * 0.3).contains(p) else { return nil }
        let c = Int((p.x - window.minX) / cw)
        return (0..<cols).contains(c) ? c : nil
    }

    func symbolSprite(_ c: Cell) -> SKSpriteNode? { cells[safe: c.col]?[safe: c.row] }

    private var sharedCrop: SKCropNode?
    /// Symbol sprites are recycled (the reel used to allocate ~140 nodes per spin, a spike on every Strike).
    private var pool: [String: [SKSpriteNode]] = [:]
    private func recycle(_ n: SKNode) {
        guard let s = n as? SKSpriteNode, let key = s.userData?["pool"] as? String else { return }
        s.removeAllActions(); s.removeFromParent()
        s.setScale(s.userData?["scale"] as? CGFloat ?? 1); s.alpha = 1; s.zRotation = 0; s.colorBlendFactor = 0
        for c in s.children where c.userData?["extra"] != nil { c.removeFromParent() }
        if pool[key, default: []].count < 12 { pool[key, default: []].append(s) }
    }

    private func makeSymbol(_ defID: String, plain: Bool = false) -> SKSpriteNode {
        let key = defID + (plain ? "|p" : "")
        if var list = pool[key], let s = list.popLast() { pool[key] = list
            s.userData = ["pool": key, "scale": s.xScale]; return s }
        let s = buildSymbol(defID, plain: plain)
        s.userData = ["pool": key, "scale": s.xScale]
        return s
    }

    private func buildSymbol(_ defID: String, plain: Bool) -> SKSpriteNode {
        let def = Catalog.symbol(defID)
        let s = SKSpriteNode(texture: Art.first([def.art, "sym_wild"]))
        Art.fit(s, side: symbolSide)
        if plain { return s }   // blurred-by-speed fillers need no glow
        // Rarity reads at a glance: uncommon and better symbols sit in a softly glowing frame of their colour,
        // rare and legendary ones breathe. Commons stay plain so the good stuff pops.
        // Every symbol sits on a soft wash of its element's colour, so the reel reads as fire / ice / poison /
        // gold at a glance instead of one blue field.
        if def.rarity < .uncommon, Art.has("tile_highlight"), let tint = Describe.elementColor(def) {
            let g = SKSpriteNode(texture: Art.tex("tile_highlight"))
            let side = min(cw, ch) * 0.98 / max(s.xScale, 0.01)
            g.size = CGSize(width: side, height: side)
            g.blendMode = .add
            g.color = tint; g.colorBlendFactor = 0.9
            g.alpha = def.isCurse ? 0.55 : 0.5
            g.zPosition = -1
            s.addChild(g)
        }
        if def.rarity >= .uncommon, Art.has("tile_highlight") {
            let g = SKSpriteNode(texture: Art.tex("tile_highlight"))
            let side = min(cw, ch) * 1.02 / max(s.xScale, 0.01)
            g.size = CGSize(width: side, height: side)
            g.blendMode = .add
            g.color = Describe.rarityColor(def.rarity); g.colorBlendFactor = 0.75
            g.alpha = def.rarity >= .rare ? 0.75 : 0.5
            g.zPosition = -1
            s.addChild(g)
            if def.rarity >= .rare {
                g.run(.repeatForever(.sequence([.fadeAlpha(to: 0.45, duration: 0.9), .fadeAlpha(to: 0.85, duration: 0.9)])))
            }
        }
        return s
    }

    /// Put the column's strip back to exactly `ids` (top to bottom), extra items at given row indices.
    private func fill(_ c: Int, _ items: [(Int, String)], plainFrom: Int = .max) {
        let strip = strips[c]
        strip.removeAllActions()
        for n in strip.children { recycle(n) }
        strip.removeAllChildren()
        strip.position = .zero
        var visible = Array(repeating: SKSpriteNode(), count: rows)
        for it in items {
            let s = makeSymbol(it.1, plain: it.0 >= rows && it.0 < plainFrom)
            s.position = CGPoint(x: colX(c), y: rowY(it.0))
            strip.addChild(s)
            if (0..<rows).contains(it.0) { visible[it.0] = s }
        }
        cells[c] = visible
    }

    func show(_ reel: Reel) {
        for c in 0..<cols { fill(c, (0..<rows).map { ($0, reel.at(Cell(c, $0)).defID) }) }
    }

    /// Spin `columns` from what is shown now to `reel`. Columns stop left to right with a bounce.
    /// `tease`: a big result is coming, so the last column spins longer behind a glow (anticipation before the reveal).
    func spin(columns: [Int], to reel: Reel, fillers: [String], fast: Bool = false, tease: Bool = false, done: @escaping () -> Void) {
        guard !columns.isEmpty else { done(); return }
        setGears(fast: true)
        Sound.shared.startSpinLoop()
        let finishAll = { Sound.shared.stopSpinLoop(); done() }
        let done: () -> Void = { [weak self] in self?.setGears(fast: false); finishAll() }
        var finished = 0
        for (i, c) in columns.enumerated() {
            let old = (0..<rows).map { r -> String in
                (cells[c][safe: r]?.userData?["id"] as? String) ?? fillers.randomElement() ?? "sword" }
            let teased = tease && i == columns.count - 1 && columns.count > 1
            // A teased reel carries a longer strip so it can visibly crawl through the last symbols.
            let k = max(rows + 2, (fast ? 5 : 8) + i * 2) + (teased ? 9 : 0)
            var items: [(Int, String)] = (0..<rows).map { ($0, reel.at(Cell(c, $0)).defID) }
            for j in rows..<k { items.append((j, fillers.randomElement() ?? "sword")) }
            for (j, id) in old.enumerated() { items.append((k + j, id)) }
            fill(c, items, plainFrom: k)
            for r in 0..<rows { cells[c][r].userData?["id"] = reel.at(Cell(c, r)).defID }
            let strip = strips[c]
            let dist = CGFloat(k) * ch
            strip.position = CGPoint(x: 0, y: dist)
            var t = (fast ? 0.32 : 0.5) + Double(i) * (fast ? 0.07 : 0.12)
            if teased {
                let lead = t
                t += 1.2
                // Gold column glow that swells while the reel slows, plus a quickening heartbeat.
                let glow = Art.sprite("tile_highlight", width: cw * 1.15)
                glow.size.height = window.height * 1.05
                glow.position = CGPoint(x: colX(c), y: window.midY)
                glow.blendMode = .add; glow.alpha = 0; glow.zPosition = 29
                addChild(glow)
                glow.run(.sequence([.wait(forDuration: lead * 0.6), .fadeAlpha(to: 0.55, duration: 0.2),
                                    .repeat(.sequence([.fadeAlpha(to: 1, duration: 0.14), .fadeAlpha(to: 0.6, duration: 0.14)]),
                                            count: Int((t - lead * 0.6) / 0.28)),
                                    .fadeAlpha(to: 1, duration: 0.05), .fadeOut(withDuration: 0.35), .removeFromParent()]))
                var beats: [SKAction] = [.wait(forDuration: lead * 0.6)]
                var gap = 0.34, at = lead * 0.6, n = 0
                while at + gap < t - 0.05 {
                    let step = n
                    beats.append(.run { Haptics.tick(); Sound.shared.play(.tick, volume: 0.5, pitch: 0.8 + Float(step) * 0.07) })
                    beats.append(.wait(forDuration: gap)); at += gap; gap = max(0.12, gap * 0.86); n += 1
                }
                run(.sequence(beats))
            }
            let fall = SKAction.moveTo(y: -ch * 0.16, duration: t)
            let ease = teased ? 4.2 : 2.6
            fall.timingFunction = { x in 1 - pow(1 - x, Float(ease)) }
            let back = SKAction.moveTo(y: 0, duration: 0.14)
            back.timingMode = .easeOut
            strip.run(.sequence([fall, back, .run { [weak self] in
                guard let self else { return }
                self.fill(c, (0..<self.rows).map { ($0, reel.at(Cell(c, $0)).defID) })
                for r in 0..<self.rows { self.cells[c][r].userData?["id"] = reel.at(Cell(c, r)).defID }
                self.cells[c].forEach { $0.run(.sequence([.scale(to: 1.12, duration: 0.06), .scale(to: 1, duration: 0.1)])) }
                Haptics.tick(); Sound.shared.play(Sfx.stoneStop(), volume: 0.55, pitch: Sound.step(i))
                finished += 1
                if finished == columns.count { done() }
            }]))
        }
    }

    /// One-step nudge animation. `up = true`: the symbol above slides in from the top.
    func nudge(col c: Int, up: Bool, to reel: Reel, previous: [String], done: @escaping () -> Void) {
        var items: [(Int, String)] = (0..<rows).map { ($0, reel.at(Cell(c, $0)).defID) }
        if up { items.append((rows, previous[rows - 1])) } else { items.append((-1, previous[0])) }
        fill(c, items)
        for r in 0..<rows { cells[c][r].userData?["id"] = reel.at(Cell(c, r)).defID }
        let strip = strips[c]
        strip.position = CGPoint(x: 0, y: up ? ch : -ch)
        let move = SKAction.moveTo(y: up ? -ch * 0.08 : ch * 0.08, duration: 0.2)
        move.timingMode = .easeOut
        strip.run(.sequence([move, .moveTo(y: 0, duration: 0.1), .run { [weak self] in
            guard let self else { return }
            self.fill(c, (0..<self.rows).map { ($0, reel.at(Cell(c, $0)).defID) })
            for r in 0..<self.rows { self.cells[c][r].userData?["id"] = reel.at(Cell(c, r)).defID }
            done()
        }]))
    }

    func currentIDs(_ c: Int) -> [String] { (0..<rows).map { (cells[c][safe: $0]?.userData?["id"] as? String) ?? "sword" } }

    func remember(_ reel: Reel) {
        for c in 0..<cols { for r in 0..<rows { cells[c][safe: r]?.userData?["id"] = reel.at(Cell(c, r)).defID } }
    }

    func setHeld(_ held: Set<Int>, animated: Bool) {
        for c in 0..<cols {
            let on = held.contains(c)
            let lock = locks[c]
            lock.removeAllActions()
            if animated {
                lock.run(on ? .group([.fadeIn(withDuration: 0.12), .sequence([.scale(to: 1.25, duration: 0.08), .scale(to: 1, duration: 0.12)])])
                            : .fadeOut(withDuration: 0.12))
            } else { lock.alpha = on ? 1 : 0 }
            for s in cells[c] { s.color = Theme.gold; s.colorBlendFactor = on ? 0.18 : 0 }
        }
    }

    /// Cells that will pay a line if you strike now breathe softly, so the player sees the combo before
    /// pressing. One scale action per paying cell (usually 3–6), removed as soon as the reel moves.
    func setLive(_ live: Set<Cell>) {
        for c in 0..<cols { for r in 0..<rows {
            guard let s = cells[c][safe: r] else { continue }
            let on = live.contains(Cell(c, r))
            let base = s.userData?["scale"] as? CGFloat ?? s.xScale
            if on {
                if s.action(forKey: "live") == nil {
                    s.run(.repeatForever(.sequence([.scale(to: base * 1.08, duration: 0.5), .scale(to: base, duration: 0.5)])), withKey: "live")
                }
            } else if s.action(forKey: "live") != nil {
                s.removeAction(forKey: "live"); s.setScale(base)
            }
        } }
    }

    /// A single star glint on one random rare-or-better visible symbol (called every few seconds while idle).
    func twinkle(u: CGFloat) {
        let art = Art.has("particle_star") ? "particle_star" : "vfx_spark"
        guard Art.has(art) else { return }
        var rare: [SKSpriteNode] = []
        for c in 0..<cols { for r in 0..<rows {
            if let s = cells[c][safe: r], let id = s.userData?["id"] as? String,
               Catalog.symbol(id).rarity >= .rare { rare.append(s) }
        } }
        guard let s = rare.randomElement(), let parent = s.parent else { return }
        let g = Art.sprite(art, side: min(cw, ch) * 0.5)
        g.blendMode = .add; g.alpha = 0; g.setScale(0.2); g.zPosition = s.zPosition + 2
        g.position = s.position + CGPoint(x: min(cw, ch) * 0.22, y: min(cw, ch) * 0.22)
        parent.addChild(g)
        g.run(.sequence([.group([.fadeIn(withDuration: 0.15), .scale(to: 1, duration: 0.25), .rotate(byAngle: 1.2, duration: 0.5)]),
                         .fadeOut(withDuration: 0.25), .removeFromParent()]))
    }

    /// Dim curse-silenced cells in the live preview.
    func setSilenced(_ cells: Set<Cell>) {
        for c in 0..<cols { for r in 0..<rows {
            guard let s = self.cells[c][safe: r] else { continue }
            let off = cells.contains(Cell(c, r))
            s.alpha = off ? 0.45 : 1
        } }
    }
}
