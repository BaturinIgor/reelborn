import SpriteKit
import ReelbornCore
import UIKit

/// Igor's Gemini art, packed by tools/pack_art.py into the bundle folder "Art" (png or jpg by name).
enum Art {
    private static var cache: [String: SKTexture] = [:]
    private static var missing: Set<String> = []
    /// Decoded size of each cached texture and when it was last used, for least-recently-used eviction.
    private static var bytes: [String: Int] = [:]
    private static var lastUse: [String: UInt64] = [:]
    private static var clock: UInt64 = 0
    private static var totalBytes = 0
    /// Decoded art kept between scenes. Over this, the least recently used pictures are dropped one by one.
    static let budget = 150 * 1024 * 1024
    private static var warming: Set<String> = []

    static func has(_ name: String) -> Bool { tex(name) != nil }

    /// Drops every cached texture (memory warning). Nodes on screen keep theirs.
    static func purge() {
        cache.removeAll(keepingCapacity: true); bytes.removeAll(); lastUse.removeAll(); totalBytes = 0
    }
    /// Keep decoded textures between scenes (no re-decode hitch on every battle entry); over the byte budget,
    /// drop the least recently used ones until it fits. A memory warning clears everything.
    static func purgeIfLarge() {
        if !watching {
            watching = true
            NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification,
                                                   object: nil, queue: .main) { _ in purge() }
        }
        guard totalBytes > budget else { return }
        for (name, _) in lastUse.sorted(by: { $0.value < $1.value }) {
            guard totalBytes > budget * 8 / 10 else { break }
            cache[name] = nil; lastUse[name] = nil
            totalBytes -= bytes.removeValue(forKey: name) ?? 0
        }
    }
    private static var watching = false

    private static func store(_ name: String, _ img: UIImage) -> SKTexture {
        let t = SKTexture(image: img)
        t.filteringMode = .linear
        cache[name] = t
        let b = Int(img.size.width * img.scale * img.size.height * img.scale * 4)
        totalBytes += b - (bytes[name] ?? 0); bytes[name] = b
        return t
    }

    private static func path(_ name: String) -> String? {
        for ext in ["png", "jpg"] {
            if let p = Bundle.main.path(forResource: name, ofType: ext, inDirectory: "Art") { return p }
        }
        return nil
    }

    static func tex(_ name: String) -> SKTexture? {
        clock += 1
        if let t = cache[name] { lastUse[name] = clock; return t }
        if missing.contains(name) { return nil }
        if let p = path(name), let img = UIImage(contentsOfFile: p) {
            lastUse[name] = clock
            return store(name, img)
        }
        // Stand-ins until the squad art (356–379) arrives: a summon symbol shows its fighter,
        // a promoted fighter its base form, new fighters a related one.
        if let alias = standIn(name), let t = tex(alias) { cache[name] = t; return t }
        missing.insert(name)
        return nil
    }

    private static func standIn(_ name: String) -> String? {
        if name.hasPrefix("sym_summon_") { return "ally_" + name.dropFirst(11) }
        let stand = ["ally_hound": "ally_swordsman", "ally_golem": "ally_swordsman",
                     "ally_hound_attack": "ally_swordsman_attack", "ally_golem_attack": "ally_swordsman_attack"]
        if let s = stand[name] { return s }
        if name.hasPrefix("ally_"), name.split(separator: "_").count == 3, !name.hasSuffix("_attack") {
            return name.split(separator: "_").prefix(2).joined(separator: "_")
        }
        return nil
    }

    /// Decode pictures off the main thread (effects and poses needed a moment later), so entering a fight
    /// never stalls on dozens of PNG decodes. Already cached or missing names are skipped.
    static func warm(_ names: [String]) {
        let todo = Array(Set(names)).filter { cache[$0] == nil && !missing.contains($0) && !warming.contains($0) }
        guard !todo.isEmpty else { return }
        warming.formUnion(todo)
        let paths = todo.map { ($0, path($0)) }
        DispatchQueue.global(qos: .userInitiated).async {
            var done: [(String, UIImage?)] = []
            for (n, p) in paths {
                guard let p, let img = UIImage(contentsOfFile: p) else { done.append((n, nil)); continue }
                done.append((n, img.preparingForDisplay() ?? img))
            }
            DispatchQueue.main.async {
                var fresh: [SKTexture] = []
                for (n, img) in done {
                    warming.remove(n)
                    guard cache[n] == nil else { continue }
                    if let img { clock += 1; lastUse[n] = clock; fresh.append(store(n, img)) } else { missing.insert(n) }
                }
                // Upload to the GPU now, not on the first frame a hit shows them.
                if !fresh.isEmpty { SKTexture.preload(fresh) {} }
            }
        }
    }

    /// First texture that exists among `names`.
    static func first(_ names: [String]) -> SKTexture? {
        for n in names { if let t = tex(n) { return t } }
        return nil
    }

    /// A sprite sized so its longer side is `side` (keeps the aspect ratio).
    static func sprite(_ name: String, side: CGFloat) -> SKSpriteNode {
        let s = SKSpriteNode(texture: tex(name))
        tag(s, name)
        fit(s, side: side)
        return s
    }

    /// Every sprite made here carries its art name as the node name "art:<name>" (unless it already has a name),
    /// so the CI layout dump (LayoutDump) can say which picture sits where. A caller may still set its own name.
    private static func tag(_ s: SKSpriteNode, _ name: String) {
        if s.name == nil { s.name = "art:" + name }
    }

    static func sprite(_ name: String, width: CGFloat) -> SKSpriteNode {
        let s = SKSpriteNode(texture: tex(name))
        tag(s, name)
        if let t = s.texture { s.size = CGSize(width: width, height: width * t.size().height / max(1, t.size().width)) }
        return s
    }

    static func sprite(_ name: String, height: CGFloat) -> SKSpriteNode {
        let s = SKSpriteNode(texture: tex(name))
        tag(s, name)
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
    static func arcanaCard(_ a: ArcanaID, height: CGFloat, named: Bool = true) -> SKSpriteNode {
        let card = sprite(a.art, height: height)
        guard named, height >= 90 else { return card }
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
