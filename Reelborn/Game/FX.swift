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
    /// Fast battles: the battle scene runs its animations faster (off by default).
    static var fast: Bool { get { d.object(forKey: "pref.fast") as? Bool ?? false } set { d.set(newValue, forKey: "pref.fast") } }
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
    private struct Floater { let parent: ObjectIdentifier; let p: CGPoint; let w: CGFloat; let h: CGFloat; let start: Double; let end: Double }
    private static var live: [Floater] = []

    static func number(_ text: String, in parent: SKNode, at p: CGPoint, size: CGFloat, color: UIColor,
                       z: CGFloat = 80, rise: CGFloat = 46, delay: TimeInterval = 0, maxY: CGFloat? = nil) {
        let l = Theme.label(text, size: size, color: color, stroke: max(3, size * 0.14))
        // Floaters never land on each other: a number that would overlap one still on screen
        // steps down a row (and aside), so "Blocked 3", "+15" and "37" all stay readable.
        let now = CACurrentMediaTime(), start = now + delay, end = start + 1.15
        let key = ObjectIdentifier(parent)
        live.removeAll { $0.end < now }
        var q = p
        let w = l.frame.width, hgt = size * 1.1
        for step in 0..<5 {
            let hit = live.contains { $0.parent == key && $0.end > start && $0.start < end
                && abs($0.p.x - q.x) < ($0.w + w) / 2 && abs($0.p.y - q.y) < max($0.h, hgt) }
            if !hit { break }
            q = CGPoint(x: p.x + (step % 2 == 0 ? 1 : -1) * w * 0.25, y: q.y - hgt)
        }
        // Never rise under the top bar (e.g. Finnish "3 torjuttu" over a tall hero).
        if let maxY { q.y = min(q.y, maxY - rise - hgt * 0.6) }
        live.append(Floater(parent: key, p: q, w: w, h: hgt, start: start, end: end))
        l.position = q
        l.zPosition = z
        l.setScale(0.2)
        l.alpha = 0
        parent.addChild(l)
        let jitter = CGFloat.random(in: -6...6)
        l.run(.sequence([
            .wait(forDuration: delay),
            .group([.fadeIn(withDuration: 0.05), .scale(to: 1.25, duration: 0.11)]),
            .scale(to: 1.0, duration: 0.08),
            .group([.moveBy(x: jitter, y: rise, duration: 0.7), .sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.3)])]),
            .removeFromParent()]))
    }

    /// Title text in the display font (combo names, banners).
    static func shout(_ text: String, in parent: SKNode, at p: CGPoint, size: CGFloat, color: UIColor = Theme.gold,
                      z: CGFloat = 90, hold: TimeInterval = 0.5, maxWidth: CGFloat, banner: String? = nil) {
        let l = Theme.label(text, size: size, font: Theme.title, color: color, stroke: max(4, size * 0.12))
        Theme.fit(l, width: maxWidth)
        if let banner, Art.has(banner) {
            // Frame behind the words, popping in with them.
            let b = Art.sprite(banner, width: max(l.frame.width * 1.55, size * 4))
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
        for _ in 0..<count {
            let s = Art.sprite(art, side: size * CGFloat.random(in: 0.6...1.2))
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
            let c = Art.sprite("vfx_coin", side: side)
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
