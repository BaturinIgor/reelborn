import SwiftUI
import SpriteKit

@main
struct ReelbornApp: App {
    var body: some Scene {
        WindowGroup {
            GameView()
                .ignoresSafeArea()
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
    }
}

/// Hosts one SKView for the whole game. Scenes switch inside it (fade transitions only).
struct GameView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> GameViewController { GameViewController() }
    func updateUIViewController(_ vc: GameViewController, context: Context) {}
}

final class GameViewController: UIViewController {
    private var skView: SKView { view as! SKView }
    private var started = false

    override func loadView() {
        let v = SKView()
        v.ignoresSiblingOrder = true
        v.isMultipleTouchEnabled = false
        v.preferredFramesPerSecond = 60
        view = v
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard view.bounds.width > 0 else { return }
        Director.shared.attach(skView)
        if !started {
            started = true
            Director.shared.start()
        } else {
            Director.shared.relayout()
        }
    }
}
