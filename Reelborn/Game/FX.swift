import SpriteKit
import UIKit

enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    static func tick() { guard Prefs.haptics else { return }; soft.impactOccurred(intensity: 0.5) }
    static func tap() { guard Prefs.haptics else { return }; light.impactOccurred() }
    static func hit(_ strength: CGFloat) { guard Prefs.haptics else { return }; heavy.impactOccurred(intensity: max(0.3, min(1, strength))) }
}

/// Player comfort settings (Settings screen). Shake and flashes also follow iOS Reduce Motion.
enum Prefs {
    private static let d = UserDefaults.standard
    private static func flag(_ k: String) -> Bool { d.object(forKey: k) as? Bool ?? true }
    static var haptics: Bool { get { flag("pref.haptics") } set { d.set(newValue, forKey: "pref.haptics") } }
    static var shake: Bool {
        get { d.object(forKey: "pref.shake") as? Bool ?? !UIAccessibility.isReduceMotionEnabled }
        set { d.set(newValue, forKey: "pref.shake") }
    }
    /// Fast battles (the Settings switch): on = ×1.5, off = ×1. Flipping it resets the finer choice below.
    static var fast: Bool {
        get { d.object(forKey: "pref.fast") as? Bool ?? false }
        set { d.set(newValue, forKey: "pref.fast"); d.removeObject(forKey: "pref.speed") }
    }
    /// Battle speed ×1 / ×1.5 / ×2, chosen in the battle's pause dialog (R11). The battle scene runs every action
    /// at this speed; hit-stop and the ×M slam keep their real length (see BattleScene).
    static var speed: Double {
        get {
            let v = d.double(forKey: "pref.speed")
            return v >= 1 ? min(2, v) : (fast ? 1.5 : 1)
        }
        set { d.set(newValue > 1, forKey: "pref.fast"); d.set(newValue, forKey: "pref.speed") }
    }
    static var flash: Bool {
        get { d.object(forKey: "pref.flash") as? Bool ?? !UIAccessibility.isReduceMotionEnabled }
        set { d.set(newValue, forKey: "pref.flash") }
    }
}

/// Visual effects built only from Igor's art (additive flipbooks on black, sprites, numbers).
enum FX {
    /// Plays vfx frames name_1...name_n additively, centred on `at`, `side` = width of the frame.
    @discardableResult
    static func flipbook(_ name: String, in parent: SKNode, at p: CGPoint, width: CGFloat, z: CGFloat = 60,
                         frameTime: TimeInterval = 0.055, rotation: CGFloat = 0) -> TimeInterval {
        let frames = Art.frames(name)
        guard let first = frames.first else { return 0 }
        let s = SKSpriteNode(texture: first)
        s.size = CGSize(width: width, height: width * first.size().height / max(1, first.size().width))
        s.blendMode = .add
        s.position = p
        s.zPosition = z
        s.zRotation = rotation
        // Flashes off: additive flipbooks (mega combo, ultimates, explosions) play at half brightness.
        if !Prefs.flash { s.alpha = 0.5 }
        parent.addChild(s)
        let total = frameTime * Double(frames.count)
        s.run(.sequence([.animate(with: frames, timePerFrame: frameTime), .fadeOut(withDuration: 0.08), .removeFromParent()]))
        return total
    }

    /// One additive glow sprite that blooms and fades (rays, highlight, spark).
    static func bloom(_ name: String, in parent: SKNode, at p: CGPoint, side: CGFloat, z: CGFloat = 55,
                      duration: TimeInterval = 0.45, spin: CGFloat = 0, peak: CGFloat = 1) {
        guard Art.has(name) else { return }
        // Flashes off (photosensitivity): the brightest additive blooms glow at a third of their peak.
        let peak = Prefs.flash ? peak : peak * 0.35
        let s = Art.sprite(name, side: side)
        s.blendMode = .add
        s.position = p
        s.zPosition = z
        s.alpha = 0
        s.setScale(0.6)
        parent.addChild(s)
        s.run(.sequence([
            .group([.fadeAlpha(to: peak, duration: duration * 0.25), .scale(to: 1.05, duration: duration * 0.25),
                    .rotate(byAngle: spin * 0.25, duration: duration * 0.25)]),
            .group([.fadeOut(withDuration: duration * 0.75), .scale(to: 1.25, duration: duration * 0.75),
                    .rotate(byAngle: spin * 0.75, duration: duration * 0.75)]),
            .removeFromParent()]))
    }

    /// Big readable number that pops and floats up.
    private struct Floater {
        let parent: ObjectIdentifier; let p: CGPoint; let w: CGFloat; let h: CGFloat; let rise: CGFloat
        let start: Double; let end: Double
    }
    private static var live: [Floater] = []

    /// The floater that a new one (centre `c`, `w`×`h`, rising `rise`, alive from `start` to `end`) would land on.
    private static func blocker(_ key: ObjectIdentifier, _ c: CGPoint, _ w: CGFloat, _ h: CGFloat, _ rise: CGFloat,
                                _ start: Double, _ end: Double) -> Floater? {
        live.first { f in
            guard f.parent == key, f.end > start, f.start < end, abs(f.p.x - c.x) < (f.w + w) / 2 + 4 else { return false }
            // Two rising numbers float in step, so their start rows decide. A pop that stays put (rise 0, see
            // `reserve`) blocks the whole path of a number rising through it.
            if f.rise > 0 && rise > 0 { return abs(f.p.y - c.y) < max(f.h, h) }
            return c.y - h / 2 < f.p.y + f.rise + f.h / 2 && f.p.y - f.h / 2 < c.y + rise + h / 2
        }
    }

    /// Marks a place as taken by a pop the caller draws itself (the counting «Blocked N»), so numbers step around it.
    static func reserve(in parent: SKNode, at p: CGPoint, width: CGFloat, height: CGFloat, seconds: TimeInterval) {
        let now = CACurrentMediaTime()
        live.removeAll { $0.end < now }
        live.append(Floater(parent: ObjectIdentifier(parent), p: p, w: width, h: height, rise: 0, start: now, end: now + seconds))
    }

    /// `maxWidth` shrinks a long number to its place (a reel cell). `dodge: false` is for numbers that own their
    /// place (one pop per reel cell): they neither step aside nor push others away.
    static func number(_ text: String, in parent: SKNode, at p: CGPoint, size: CGFloat, color: UIColor,
                       z: CGFloat = 80, rise: CGFloat = 46, delay: TimeInterval = 0, maxY: CGFloat? = nil,
                       maxWidth: CGFloat? = nil, dodge: Bool = true, tag: String? = nil) {
        let l = Theme.label(text, size: size, color: color, stroke: max(3, size * 0.14))
        l.name = tag
        if let maxWidth { Theme.fit(l, width: maxWidth) }
        let k = l.xScale
        // Floaters never land on each other: a number that would overlap one still on screen
        // steps aside (and a little lower), so "+15" and "37" both stay readable.
        let now = CACurrentMediaTime(), start = now + delay, end = start + 1.15
        let key = ObjectIdentifier(parent)
        live.removeAll { $0.end < now }
        let w = l.frame.width, hgt = size * 1.1
        // Never rise under the top bar (e.g. Finnish "3 torjuttu" over a tall hero). The cap is part of every
        // candidate place: applied after the search it pinned two pops to the same row (R11, «Blocked 3» twice).
        func capped(_ c: CGPoint) -> CGPoint {
            guard let maxY else { return c }
            return CGPoint(x: c.x, y: min(c.y, maxY - rise - hgt * 0.6))
        }
        var q = capped(p)
        if dodge, let first = blocker(key, q, w, hgt, rise, start, end) {
            // Big hit numbers once stepped a whole row DOWN and landed over the machine («1800» twice, one over «Сдвиг»).
            // A clash steps sideways past the one in the way (by its real width: a small «+5» used to stay on a wide
            // «1800»), alternating sides, and only a little lower. Every candidate is checked before it is taken.
            var found = false
            search: for n in 1...4 {
                for side in [CGFloat(-1), CGFloat(1)] {   // the hero's side first (R15: «250» stepped right and stood by the next foe)
                    let c = capped(CGPoint(x: first.p.x + side * ((first.w + w) / 2 + 6) * CGFloat(n), y: p.y - hgt * 0.25 * CGFloat(n)))
                    if blocker(key, c, w, hgt, rise, start, end) == nil { q = c; found = true; break search }
                }
            }
            if !found {
                // Last resort: a free row under everything in the way. Never on top of another number.
                var low = q.y
                for f in live where f.parent == key && f.end > start && f.start < end && abs(f.p.x - p.x) < (f.w + w) / 2 + 4 {
                    low = min(low, f.p.y - f.h / 2 - hgt / 2 - 2)
                }
                q = CGPoint(x: p.x, y: low)
            }
        }
        if dodge { live.append(Floater(parent: key, p: q, w: w, h: hgt, rise: rise, start: start, end: end)) }
        l.position = q
        l.zPosition = z
        l.setScale(0.2 * k)
        l.alpha = 0
        parent.addChild(l)
        // The sideways drift stays inside the 4 pt of air every floater keeps around itself.
        let jitter = CGFloat.random(in: -2...2)
        l.run(.sequence([
            .wait(forDuration: delay),
            .group([.fadeIn(withDuration: 0.05), .scale(to: 1.25 * k, duration: 0.11)]),
            .scale(to: k, duration: 0.08),
            .group([.moveBy(x: jitter, y: rise, duration: 0.7), .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.3)])]),
            .removeFromParent()]))
    }

    /// Title text in the display font (combo names, banners).
    /// `tag` names the nodes, so the caller can find and clear them early (a boss entrance skipped by a tap).
    static func shout(_ text: String, in parent: SKNode, at p: CGPoint, size: CGFloat, color: UIColor = Theme.gold,
                      z: CGFloat = 90, hold: TimeInterval = 0.5, maxWidth: CGFloat, banner: String? = nil, tag: String? = nil) {
        let l = Theme.label(text, size: size, font: Theme.title, color: color, stroke: max(4, size * 0.12))
        Theme.fit(l, width: maxWidth)
        l.name = tag
        if let banner, Art.has(banner) {
            // Frame behind the words, popping in with them.
            let b = Art.sprite(banner, width: max(l.frame.width * 1.55, size * 4))
            b.name = tag
            b.position = p; b.zPosition = z - 1; b.setScale(1.8); b.alpha = 0
            parent.addChild(b)
            b.run(.sequence([.group([.fadeIn(withDuration: 0.08), .scale(to: 0.95, duration: 0.14)]), .scale(to: 1, duration: 0.08),
                             .wait(forDuration: hold), .group([.fadeOut(withDuration: 0.25), .moveBy(x: 0, y: 18, duration: 0.25)]),
                             .removeFromParent()]))
        }
        let target = l.xScale
        l.position = p
        l.zPosition = z
        l.setScale(target * 2.2)
        l.alpha = 0
        parent.addChild(l)
        l.run(.sequence([
            .group([.fadeIn(withDuration: 0.08), .scale(to: target * 0.95, duration: 0.14)]),
            .scale(to: target, duration: 0.08),
            .wait(forDuration: hold),
            .group([.fadeOut(withDuration: 0.25), .moveBy(x: 0, y: 18, duration: 0.25)]),
            .removeFromParent()]))
    }

    /// Embers flying out from a point (additive spark sprites).
    static func burst(in parent: SKNode, at p: CGPoint, count: Int, radius: CGFloat, size: CGFloat,
                      art: String = "vfx_spark", z: CGFloat = 70, color: UIColor? = nil) {
        guard Art.has(art) else { return }
        // Painted particle textures (350–355) replace the plain spark when present.
        let pool: [String] = art == "vfx_spark"
            ? ["particle_ember", "particle_ember", "particle_star", "vfx_spark"].filter { Art.has($0) }
            : [art]
        for _ in 0..<count {
            let s = Art.sprite(pool.randomElement() ?? art, side: size * CGFloat.random(in: 0.6...1.2))
            s.zRotation = CGFloat.random(in: 0..<(2 * .pi))
            s.blendMode = .add
            if let color { s.color = color; s.colorBlendFactor = 0.6 }
            s.position = p
            s.zPosition = z
            parent.addChild(s)
            let a = CGFloat.random(in: 0..<(2 * .pi))
            let d = radius * CGFloat.random(in: 0.45...1)
            let t = Double.random(in: 0.35...0.65)
            let move = SKAction.moveBy(x: cos(a) * d, y: sin(a) * d - radius * 0.15, duration: t)
            move.timingMode = .easeOut
            s.run(.sequence([.group([move, .fadeOut(withDuration: t), .scale(to: 0.3, duration: t)]), .removeFromParent()]))
        }
    }

    /// Coins fly on an arc from `from` to `to`, then `land` runs once per coin.
    static func coins(in parent: SKNode, from: CGPoint, to: CGPoint, count: Int, side: CGFloat,
                      z: CGFloat = 95, land: @escaping () -> Void) {
        for i in 0..<count {
            let c = Art.sprite(Art.has("particle_coin") ? "particle_coin" : "vfx_coin", side: side)
            c.position = from
            c.zPosition = z
            c.setScale(0.1)
            parent.addChild(c)
            let spread = CGPoint(x: from.x + CGFloat.random(in: -side * 1.6...side * 1.6), y: from.y + CGFloat.random(in: side * 0.6...side * 2))
            let spin = SKAction.repeatForever(.sequence([.scaleX(to: 0.25, duration: 0.09), .scaleX(to: 1, duration: 0.09)]))
            let pop = SKAction.group([.scale(to: 1, duration: 0.16), .move(to: spread, duration: 0.22)])
            pop.timingMode = .easeOut
            let fly = SKAction.move(to: to, duration: 0.42)
            fly.timingFunction = { x in x * x }
            c.run(spin, withKey: "spin")
            c.run(.sequence([.wait(forDuration: Double(i) * 0.04), pop, .wait(forDuration: 0.08), fly,
                             .run { land() }, .removeFromParent()]))
        }
    }

    /// Screen shake on `node` (the stage), strength in points.
    static func shake(_ node: SKNode, strength: CGFloat, duration: TimeInterval = 0.3) {
        guard Prefs.shake else { return }
        node.removeAction(forKey: "shake")
        let steps = max(4, Int(duration / 0.03))
        var acts: [SKAction] = []
        for i in 0..<steps {
            let k = strength * CGFloat(steps - i) / CGFloat(steps)
            acts.append(.move(to: CGPoint(x: CGFloat.random(in: -k...k), y: CGFloat.random(in: -k...k)), duration: 0.03))
        }
        acts.append(.move(to: .zero, duration: 0.03))
        node.run(.sequence(acts), withKey: "shake")
    }

    /// White flash on a sprite (hit feedback).
    static func flash(_ s: SKSpriteNode, color: UIColor = .white, duration: TimeInterval = 0.16) {
        guard Prefs.flash else { return }
        s.removeAction(forKey: "flash")
        s.run(.sequence([.colorize(with: color, colorBlendFactor: 0.85, duration: 0.02),
                         .colorize(withColorBlendFactor: 0, duration: duration)]), withKey: "flash")
    }
}

extension FX {
    /// Living idle from one picture: a 3×3 warp grid breathes (chest widens), the head and shoulders
    /// sway, the feet stay planted. GPU-only, no new art, no frame swaps (so no jitter).
    static func warpIdle(_ s: SKSpriteNode, amount: Float = 0.018, period: TimeInterval = 2.6, phase: Float = 0) {
        let src: [vector_float2] = [
            vector_float2(0, 0), vector_float2(0.5, 0), vector_float2(1, 0),
            vector_float2(0, 0.5), vector_float2(0.5, 0.5), vector_float2(1, 0.5),
            vector_float2(0, 1), vector_float2(0.5, 1), vector_float2(1, 1)]
        func grid(_ t: Float) -> SKWarpGeometryGrid {
            let sway = amount * sinf(t), breathe = amount * 0.9 * (0.5 + 0.5 * sinf(t * 2 + 1.3))
            let dst: [vector_float2] = [
                src[0], src[1], src[2],
                vector_float2(-breathe + sway * 0.5, 0.5), vector_float2(0.5 + sway * 0.5, 0.5 + breathe * 0.4), vector_float2(1 + breathe + sway * 0.5, 0.5),
                vector_float2(sway, 1 + breathe * 0.6), vector_float2(0.5 + sway, 1 + breathe), vector_float2(1 + sway, 1 + breathe * 0.6)]
            return SKWarpGeometryGrid(columns: 2, rows: 2, sourcePositions: src, destinationPositions: dst)
        }
        let steps = 8
        let warps = (0...steps).map { grid(phase + Float($0) / Float(steps) * 2 * .pi) }
        let times = (0...steps).map { NSNumber(value: period * Double($0) / Double(steps)) }
        s.warpGeometry = warps[0]
        s.subdivisionLevels = 2
        if let a = SKAction.animate(withWarps: warps, times: times, restore: false) {
            s.run(.repeatForever(a), withKey: "warpIdle")
        }
    }
}


extension FX {
    /// Soft smoke puff that swells and fades (enemy death, summon, landing).
    static func smoke(in parent: SKNode, at p: CGPoint, side: CGFloat, z: CGFloat = 65, count: Int = 3) {
        guard Art.has("particle_smoke") else { return }
        for i in 0..<count {
            let s = Art.sprite("particle_smoke", side: side * CGFloat.random(in: 0.7...1.1))
            s.position = CGPoint(x: p.x + CGFloat.random(in: -side * 0.2...side * 0.2), y: p.y)
            s.zPosition = z; s.alpha = 0; s.setScale(0.6)
            s.zRotation = CGFloat.random(in: 0..<(2 * .pi))
            parent.addChild(s)
            let t = Double.random(in: 0.7...1.0)
            s.run(.sequence([.wait(forDuration: Double(i) * 0.06),
                             .group([.sequence([.fadeAlpha(to: 0.75, duration: 0.12), .fadeOut(withDuration: t - 0.12)]),
                                     .scale(to: 1.5, duration: t), .rotate(byAngle: 0.8, duration: t),
                                     .moveBy(x: 0, y: side * 0.35, duration: t)]),
                             .removeFromParent()]))
        }
    }

    /// Glowing rune that flares and spins away (summons, curses, arcana).
    static func rune(in parent: SKNode, at p: CGPoint, side: CGFloat, z: CGFloat = 72, color: UIColor? = nil) {
        guard Art.has("particle_rune") else { return }
        let r = Art.sprite("particle_rune", side: side)
        r.blendMode = .add; r.position = p; r.zPosition = z; r.setScale(0.3); r.alpha = 0
        if let color { r.color = color; r.colorBlendFactor = 0.5 }
        parent.addChild(r)
        r.run(.sequence([.group([.fadeIn(withDuration: 0.1), .scale(to: 1.1, duration: 0.25), .rotate(byAngle: 0.6, duration: 0.25)]),
                         .group([.fadeOut(withDuration: 0.45), .scale(to: 1.5, duration: 0.45), .rotate(byAngle: 0.5, duration: 0.45)]),
                         .removeFromParent()]))
    }

    /// Slow ambient motes drifting upward across `rect` (battle and map atmosphere). Cheap: few sprites, one action each.
    static func motes(in parent: SKNode, rect: CGRect, count: Int = 10, z: CGFloat = -5) {
        guard Art.has("particle_mote"), !UIAccessibility.isReduceMotionEnabled else { return }
        for i in 0..<count {
            let m = Art.sprite("particle_mote", side: CGFloat.random(in: 10...22))
            m.blendMode = .add; m.zPosition = z; m.alpha = 0
            parent.addChild(m)
            let cycle = SKAction.sequence([
                .run { [weak m] in m?.position = CGPoint(x: CGFloat.random(in: rect.minX...rect.maxX), y: CGFloat.random(in: rect.minY...rect.midY)) },
                .group([.sequence([.fadeAlpha(to: CGFloat.random(in: 0.4...0.8), duration: 1.2), .wait(forDuration: 2.6), .fadeOut(withDuration: 1.2)]),
                        .moveBy(x: CGFloat.random(in: -30...30), y: rect.height * 0.35, duration: 5)])])
            m.run(.sequence([.wait(forDuration: Double(i) * 0.5), .repeatForever(cycle)]))
        }
    }
}
