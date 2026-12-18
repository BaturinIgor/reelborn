import SpriteKit
import UIKit

/// Igor's Gemini art, packed by tools/pack_art.py into the bundle folder "Art" (png or jpg by name).
enum Art {
    private static var cache: [String: SKTexture] = [:]
    private static var missing: Set<String> = []

    static func has(_ name: String) -> Bool { tex(name) != nil }

    /// Drops cached textures. Nodes on screen keep theirs; the rest are decoded again when next used.
    /// Called on every scene change and on memory warnings, so a long run never holds every picture.
    static func purge() { cache.removeAll(keepingCapacity: true) }
    /// Keep decoded textures between scenes (no re-decode hitch on every battle entry);
    /// drop them only when the cache grows large or iOS warns about memory.
    static func purgeIfLarge() {
        if !watching {
            watching = true
            NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification,
                                                   object: nil, queue: .main) { _ in purge() }
        }
        if cache.count > 260 { purge() }
    }
    private static var watching = false

    static func tex(_ name: String) -> SKTexture? {
        if let t = cache[name] { return t }
        if missing.contains(name) { return nil }
        for ext in ["png", "jpg"] {
            if let path = Bundle.main.path(forResource: name, ofType: ext, inDirectory: "Art"),
               let img = UIImage(contentsOfFile: path) {
                let t = SKTexture(image: img)
                t.filteringMode = .linear
                cache[name] = t
                return t
            }
        }
        missing.insert(name)
        return nil
    }

    /// First texture that exists among `names`.
    static func first(_ names: [String]) -> SKTexture? {
        for n in names { if let t = tex(n) { return t } }
        return nil
    }

    /// A sprite sized so its longer side is `side` (keeps the aspect ratio).
    static func sprite(_ name: String, side: CGFloat) -> SKSpriteNode {
        let s = SKSpriteNode(texture: tex(name))
        fit(s, side: side)
        return s
    }

    static func sprite(_ name: String, width: CGFloat) -> SKSpriteNode {
        let s = SKSpriteNode(texture: tex(name))
        if let t = s.texture { s.size = CGSize(width: width, height: width * t.size().height / max(1, t.size().width)) }
        return s
    }

    static func sprite(_ name: String, height: CGFloat) -> SKSpriteNode {
        let s = SKSpriteNode(texture: tex(name))
        if let t = s.texture { s.size = CGSize(width: height * t.size().width / max(1, t.size().height), height: height) }
        return s
    }

    static func fit(_ s: SKSpriteNode, side: CGFloat) {
        guard let t = s.texture else { s.size = CGSize(width: side, height: side); return }
        let sz = t.size()
        let k = side / max(sz.width, sz.height)
        s.size = CGSize(width: sz.width * k, height: sz.height * k)
    }

    /// Frames name_1 ... name_n that exist.
    static func frames(_ name: String) -> [SKTexture] {
        var out: [SKTexture] = []
        var i = 1
        while let t = tex("\(name)_\(i)") { out.append(t); i += 1 }
        return out
    }

    /// Load every texture up front so the first combo never stutters.
    static func preload(_ names: [String]) {
        let ts = names.compactMap { tex($0) }
        SKTexture.preload(ts) {}
    }
}

extension Art {
    /// A tarot card with its name written on the blank plate at the bottom of Igor's frame.
    /// Names are skipped on tiny cards (under 90 pt), where 12 pt text would not fit the plate.
    static func arcanaCard(_ a: ArcanaID, height: CGFloat) -> SKSpriteNode {
        let card = sprite(a.art, height: height)
        guard height >= 90 else { return card }
        let w = card.size.width
        let name = Theme.label(Loc.t("arc.\(a.rawValue)"), size: height * 0.045, font: Theme.title, color: Theme.gold, stroke: 2)
        name.verticalAlignmentMode = .center
        name.position = CGPoint(x: 0, y: -height * 0.404)
        name.zPosition = 1
        Theme.fit(name, width: w * 0.52)
        card.addChild(name)
        return card
    }
}
