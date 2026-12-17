import SpriteKit

/// A tappable sprite with an optional caption. Presses scale down a little; disabled = greyed (not hidden).
final class ButtonNode: SKSpriteNode {
    var action: (() -> Void)?
    let caption = OutlinedLabel()
    var isEnabled = true { didSet { refresh() } }
    private var art: String
    private var artDisabled: String?

    init(art: String, disabledArt: String? = nil, size: CGSize) {
        self.art = art; self.artDisabled = disabledArt
        super.init(texture: Art.tex(art), color: .clear, size: size)
        caption.zPosition = 1
        addChild(caption)
    }
    required init?(coder: NSCoder) { fatalError() }

    func setCaption(_ text: String, size: CGFloat, color: UIColor = Theme.cream) {
        Theme.set(caption, text, size: size, font: Theme.title, color: color)
        caption.verticalAlignmentMode = .center
        caption.position = CGPoint(x: 0, y: self.size.height * 0.03)
        Theme.fit(caption, width: self.size.width * 0.78)
    }

    private func refresh() {
        if !isEnabled, let d = artDisabled, let t = Art.tex(d) { texture = t }
        else { texture = Art.tex(art) }
        colorBlendFactor = isEnabled ? 0 : 0.55
        color = .black
        caption.alpha = isEnabled ? 1 : 0.55
    }

    func press() {
        removeAction(forKey: "press")
        run(.sequence([.scale(to: 0.92, duration: 0.06), .scale(to: 1, duration: 0.14)]), withKey: "press")
    }
}

/// Bar from Igor's hpbar_frame + hpbar_fill; the fill is cropped from the right as the value drops.
final class BarNode: SKNode {
    private let frameSprite: SKSpriteNode
    private let fill: SKSpriteNode
    private let crop = SKCropNode()
    private let mask: SKSpriteNode
    let text = OutlinedLabel()
    private let width: CGFloat
    private let height: CGFloat
    private(set) var value = 0
    private(set) var maxValue = 1
    private let showText: Bool

    init(width: CGFloat, tint: UIColor? = nil, showText: Bool = true) {
        self.width = width; self.showText = showText
        frameSprite = Art.sprite("hpbar_frame", width: width)
        height = frameSprite.size.height
        let fw = width * 1138 / 1256
        fill = Art.sprite("hpbar_fill", width: fw)
        if let tint { fill.color = tint; fill.colorBlendFactor = 0.85 }
        mask = SKSpriteNode(color: .white, size: CGSize(width: fw, height: fill.size.height * 1.2))
        mask.anchorPoint = CGPoint(x: 0, y: 0.5)
        mask.position = CGPoint(x: -fw / 2, y: 0)
        super.init()
        crop.maskNode = mask
        crop.addChild(fill)
        crop.zPosition = 0
        frameSprite.zPosition = 1
        addChild(crop)
        addChild(frameSprite)
        text.zPosition = 2
        addChild(text)
    }
    required init?(coder: NSCoder) { fatalError() }

    func set(_ v: Int, max m: Int, animated: Bool) {
        value = v; maxValue = max(1, m)
        let k = CGFloat(max(0, min(v, maxValue))) / CGFloat(maxValue)
        mask.removeAllActions()
        if animated { mask.run(.scaleX(to: max(0.001, k), duration: 0.28)) } else { mask.xScale = max(0.001, k) }
        if showText {
            Theme.set(text, "\(max(0, v))/\(maxValue)", size: height * 0.42, color: Theme.cream, stroke: 3)
            text.verticalAlignmentMode = .center
        }
    }
}
