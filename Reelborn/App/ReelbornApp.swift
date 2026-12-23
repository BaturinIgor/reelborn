import SwiftUI
import SpriteKit
import ReelbornCore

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
        // GameSKView reports touches to the frame governor and caps the frame rate while the phone is hot.
        let v = GameSKView()
        v.ignoresSiblingOrder = false   // draw order = z, then add order (true scrambled same-z siblings on device)
        v.isMultipleTouchEnabled = false
        v.preferredFramesPerSecond = 60   // 120 heated phones
        view = v
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            Art.purge()
        }
        // Save the run the moment the app leaves the screen (no restart-the-fight exploit, no lost turns).
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            // Only a run the player started; the placeholder run made at launch is never saved.
            if Director.shared.runStarted, let r = Director.shared.run { Store.saveRun(r) }
            Store.saveProfile()
        }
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
            Purchase.shared.start()
            // Game Center: data only (boards for the weekly and the daily); screenshots and tests run without it.
            if Director.shared.shot == nil { GameCenter.start(host: self) }
            CloudSave.start()
            Director.shared.start()
        } else {
            Director.shared.relayout()
        }
    }
}
