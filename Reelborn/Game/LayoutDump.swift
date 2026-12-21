import SpriteKit
import UIKit

/// CI layout dump (R11): next to every screenshot the app writes what is on screen as data, so a script
/// (tools/ci/layout_check.py) finds overlapping texts, text off the screen and text under 12 pt instead of Igor.
///
/// One entry per visible label, button, art sprite (named "art:<name>" by `Art.sprite`) and large plain-colour
/// sprite (a dim behind a popup). Rectangles are [x, y, width, height] in points with the origin at the TOP-LEFT
/// corner of the screen, like the picture. Keys: k kind, t text, r rect, pt effective font size, fs font size before
/// scaling, m [top, bottom] insets from the text box to the ink (cap height / baseline), z accumulated zPosition,
/// o draw order in the tree, a accumulated alpha, p ancestors, b id of the button the entry sits in, id (buttons),
/// crop (inside an SKCropNode), rot (a rotated ancestor: the rect is the bounding box).
enum LayoutDump {
    struct Result {
        let json: Data?
        /// Every node in the tree, visible or not.
        let nodes: Int
        /// Nodes with at least one running action.
        let acting: Int
    }

    private struct Walk {
        let scene: SKScene
        let width: CGFloat
        let height: CGFloat
        var items: [[String: Any]] = []
        var nodes = 0
        var acting = 0
        var order = 0
        var buttons = 0
    }

    /// What a node inherits from its ancestors.
    private struct Inherited {
        var alpha: CGFloat = 1
        var z: CGFloat = 0
        var sx: CGFloat = 1
        var sy: CGFloat = 1
        var visible = true
        var button = 0
        var crop = false
        var rotated = false
        var path: [String] = []
    }

    static func dump(_ scene: SKScene, tag: String) -> Result {
        var w = Walk(scene: scene, width: scene.size.width, height: scene.size.height)
        w.nodes += 1
        if scene.hasActions() { w.acting += 1 }
        let top = Inherited()
        for c in scene.children { visit(c, parent: scene, &w, top) }
        let root: [String: Any] = [
            "v": 1,
            "scene": String(describing: type(of: scene)),
            "tag": tag,
            "lang": Loc.lang,
            "w": num(w.width),
            "h": num(w.height),
            "nodes": w.nodes,
            "acting": w.acting,
            "items": dedupe(w.items),
        ]
        var data: Data? = nil
        if JSONSerialization.isValidJSONObject(root) {
            data = try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        }
        return Result(json: data, nodes: w.nodes, acting: w.acting)
    }

    private static func visit(_ node: SKNode, parent: SKNode, _ w: inout Walk, _ inh: Inherited) {
        w.nodes += 1
        if node.hasActions() { w.acting += 1 }
        w.order += 1
        var me = inh
        me.alpha = inh.alpha * node.alpha
        me.z = inh.z + node.zPosition
        me.sx = inh.sx * node.xScale
        me.sy = inh.sy * node.yScale
        me.visible = inh.visible && !node.isHidden && me.alpha > 0.05
        me.rotated = inh.rotated || abs(node.zRotation) > 0.01

        if me.visible {
            if let b = node as? ButtonNode {
                w.buttons += 1
                me.button = w.buttons
                var e = entry("button", rect(b.frame, in: parent, w), me, w, inh.path)
                e["id"] = w.buttons
                e["t"] = b.caption.text ?? ""
                e["on"] = b.isEnabled
                w.items.append(e)
            } else if let l = node as? SKLabelNode {
                // OutlinedLabel keeps its text in an override of `text` and reports the text box in `frame`.
                let text = l.text ?? l.attributedText?.string ?? ""
                if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    var f = l.frame
                    if f.width <= 0 || f.height <= 0 { f = l.calculateAccumulatedFrame() }
                    var e = entry("text", rect(f, in: parent, w), me, w, inh.path)
                    e["t"] = text
                    e["fs"] = num(l.fontSize)
                    e["pt"] = num(l.fontSize * min(abs(me.sx), abs(me.sy)))
                    // The text box is a full line box (ascender to descender plus leading); the ink is smaller.
                    if l is OutlinedLabel, let fn = l.fontName, let font = UIFont(name: fn, size: l.fontSize) {
                        e["m"] = [num((font.ascender - font.capHeight) * abs(me.sy)),
                                  num((font.leading - font.descender) * abs(me.sy))]
                    }
                    w.items.append(e)
                }
            } else if let s = node as? SKSpriteNode {
                if let n = s.name, n.hasPrefix("art:") {
                    var e = entry("art", rect(s.frame, in: parent, w), me, w, inh.path)
                    e["art"] = String(n.dropFirst(4))
                    w.items.append(e)
                } else if s.texture == nil {
                    // A big plain-colour sprite is a dim behind a popup: texts under it are not compared with texts over it.
                    let ca = s.color.cgColor.alpha * me.alpha
                    let r = rect(s.frame, in: parent, w)
                    if ca > 0.3, r[2] * r[3] >= 0.25 * Double(w.width * w.height) {
                        var e = entry("fill", r, me, w, inh.path)
                        e["ca"] = num(ca, 100)
                        w.items.append(e)
                    }
                }
            }
        }
        if node is SKCropNode { me.crop = true }
        me.path = inh.path + [title(node)]
        for c in node.children { visit(c, parent: node, &w, me) }
    }

    private static func entry(_ kind: String, _ r: [Double], _ me: Inherited, _ w: Walk, _ path: [String]) -> [String: Any] {
        var e: [String: Any] = [
            "k": kind,
            "r": r,
            "z": num(me.z),
            "o": w.order,
            "a": num(me.alpha, 100),
            "p": path.suffix(6).joined(separator: "/"),
        ]
        if me.button > 0 && kind != "button" { e["b"] = me.button }
        if me.crop { e["crop"] = true }
        if me.rotated { e["rot"] = true }
        return e
    }

    /// `f` is a frame in `space`'s coordinates. Returns its bounding box on screen: [x, y, width, height] in points,
    /// origin at the top-left corner. All four corners are converted, so scaled and anchored parents are counted.
    private static func rect(_ f: CGRect, in space: SKNode, _ w: Walk) -> [Double] {
        let corners = [CGPoint(x: f.minX, y: f.minY), CGPoint(x: f.maxX, y: f.minY),
                       CGPoint(x: f.minX, y: f.maxY), CGPoint(x: f.maxX, y: f.maxY)]
        var minX = CGFloat.greatestFiniteMagnitude, minY = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude, maxY = -CGFloat.greatestFiniteMagnitude
        for c in corners {
            let p = space === w.scene ? c : space.convert(c, to: w.scene)
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        let ax = w.scene.anchorPoint.x * w.width, ay = w.scene.anchorPoint.y * w.height
        return [num(minX + ax), num(w.height - (maxY + ay)), num(maxX - minX), num(maxY - minY)]
    }

    private static func title(_ node: SKNode) -> String {
        if let n = node.name, !n.isEmpty { return n }
        return String(describing: type(of: node))
    }

    /// Rounded for the file (0.1 pt by default); never NaN or infinity, which JSON cannot hold.
    private static func num(_ v: CGFloat, _ k: Double = 10) -> Double {
        let d = Double(v)
        return d.isFinite ? (d * k).rounded() / k : 0
    }

    /// One logical text = one entry: copies of the same text within 4 pt of each other (outline or shadow layers)
    /// are dropped.
    private static func dedupe(_ items: [[String: Any]]) -> [[String: Any]] {
        var out: [[String: Any]] = []
        var seen: [(String, [Double])] = []
        for e in items {
            guard (e["k"] as? String) == "text", let t = e["t"] as? String,
                  let r = e["r"] as? [Double], r.count == 4 else { out.append(e); continue }
            let dup = seen.contains { s in
                s.0 == t && abs(s.1[0] - r[0]) <= 4 && abs(s.1[1] - r[1]) <= 4
                    && abs(s.1[2] - r[2]) <= 4 && abs(s.1[3] - r[3]) <= 4
            }
            if dup { continue }
            seen.append((t, r))
            out.append(e)
        }
        return out
    }
}
