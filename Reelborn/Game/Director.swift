import SpriteKit
import ReelbornCore

/// Owns the run and decides which scene is on screen.
/// Until the map / reward / shop screens exist, non-battle nodes are resolved automatically
/// (first fight node, reward gold taken) so the battle can be played end to end.
final class Director {
    static let shared = Director()
    private(set) weak var view: SKView?
    var run: RunState!

    /// Launch arguments used by CI screenshots: -seed N, -hero knight, -shot NAME.
    let args = ProcessInfo.processInfo.arguments
    func arg(_ key: String) -> String? {
        guard let i = args.firstIndex(of: "-" + key), i + 1 < args.count else { return nil }
        return args[i + 1]
    }
    var shot: String? { arg("shot") }

    func attach(_ v: SKView) { view = v }

    func start() {
        if shot != nil { startCapture() }
        newRun()
        route()
    }

    func newRun() {
        let hero = arg("hero").flatMap(HeroID.init(rawValue:)) ?? .knight
        let seed = arg("seed").flatMap(UInt64.init) ?? UInt64.random(in: 1...UInt64.max / 2)
        run = RunState(hero: hero, seed: seed)
    }

    func relayout() {
        guard let v = view else { return }
        if let s = v.scene as? BattleScene { s.size = v.bounds.size; s.safe = v.safeAreaInsets; s.layout() }
        if let s = v.scene as? MapScene { s.safe = v.safeAreaInsets; s.size = v.bounds.size; s.layout() }
        if let s = v.scene as? RewardScene { s.safe = v.safeAreaInsets; s.size = v.bounds.size; s.layout() }
    }

    /// Shows the scene for the run's current screen. Screens that have no scene yet
    /// (reward, shop, rest, forge, event, treasure) are resolved automatically for now.
    func route() {
        var guardSteps = 0
        while guardSteps < 40 {
            guardSteps += 1
            switch run.screen {
            case .map:
                let m = MapScene()
                present(m)
                if shot != nil { m.autoPick() }
                return
            case .battle:
                present(BattleScene()); return
            case .reward:
                present(RewardScene()); return
            case .rest: run.rest(heal: true)
            case .event(let id):
                let before = run.screen
                for k in 0..<4 where run.screen == before { run.choose(event: id, choice: k) }
                if run.screen == before { run.leaveNode() }
            case .victory, .defeat: newRun()
            default: run.leaveNode()
            }
        }
        newRun(); present(MapScene())
    }

    /// CI screenshot mode: the headless simulator stops presenting frames, so the app renders
    /// its own scene offscreen every 1.5 s into Documents/shots/NN.png (CI copies the folder).
    private func startCapture() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("shots")
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var n = 0
        Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] t in
            guard let self, let v = self.view, let scene = v.scene else { return }
            n += 1
            if n > 16 { t.invalidate(); return }
            guard let tex = v.texture(from: scene) else { return }
            let img = UIImage(cgImage: tex.cgImage())
            try? img.pngData()?.write(to: dir.appendingPathComponent(String(format: "%02d.png", n)))
        }
    }

    func enter(_ nodeID: Int) {
        run.enter(nodeID)
        route()
    }

    func battleEnded() {
        run.finishBattle()
        if run.screen == .defeat { newRun() }
        route()
    }

    func present(_ scene: SKScene) {
        guard let v = view else { return }
        scene.size = v.bounds.size
        scene.scaleMode = .resizeFill
        if let b = scene as? BattleScene { b.safe = v.safeAreaInsets }
        if let m = scene as? MapScene { m.safe = v.safeAreaInsets }
        if let m = scene as? RewardScene { m.safe = v.safeAreaInsets }
        if v.scene == nil { v.presentScene(scene) }
        else { v.presentScene(scene, transition: .crossFade(withDuration: 0.45)) }
    }
}
