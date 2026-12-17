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
        newRun()
        nextBattle()
    }

    func newRun() {
        let hero = arg("hero").flatMap(HeroID.init(rawValue:)) ?? .knight
        let seed = arg("seed").flatMap(UInt64.init) ?? UInt64.random(in: 1...UInt64.max / 2)
        run = RunState(hero: hero, seed: seed)
    }

    func relayout() {
        guard let v = view, let s = v.scene as? BattleScene else { return }
        s.size = v.bounds.size
        s.safe = v.safeAreaInsets
        s.layout()
    }

    /// Walk the map until a battle starts, then show it.
    func nextBattle() {
        var guardSteps = 0
        while run.screen != .battle && guardSteps < 40 {
            guardSteps += 1
            switch run.screen {
            case .map:
                let nodes = run.availableNodes
                guard !nodes.isEmpty else { run.leaveNode(); continue }
                let pick = nodes.first { $0.kind == .fight || $0.kind == .elite || $0.kind == .boss } ?? nodes[0]
                run.enter(pick.id)
            case .reward: run.takeReward(symbol: run.reward?.symbols.first)
            case .rest: run.rest(heal: true)
            case .event(let id):
                let before = run.screen
                for k in 0..<4 where run.screen == before { run.choose(event: id, choice: k) }
                if run.screen == before { run.leaveNode() }
            case .victory, .defeat: newRun()
            default: run.leaveNode()
            }
        }
        present(BattleScene())
    }

    func battleEnded() {
        run.finishBattle()
        if run.screen == .defeat { newRun() }
        nextBattle()
    }

    func present(_ scene: SKScene) {
        guard let v = view else { return }
        scene.size = v.bounds.size
        scene.scaleMode = .resizeFill
        if let b = scene as? BattleScene { b.safe = v.safeAreaInsets }
        if v.scene == nil { v.presentScene(scene) }
        else { v.presentScene(scene, transition: .crossFade(withDuration: 0.45)) }
    }
}
