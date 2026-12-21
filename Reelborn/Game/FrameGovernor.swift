import SpriteKit
import UIKit

/// Frame-rate governor (R11 heat: Igor's phone got hot on menus, which redrew 60 times a second forever).
///
/// - A quiet screen (no touch for `idleAfter` seconds, entrance animation over) drops to 30 fps; the next touch
///   brings 60 back at once.
/// - While the phone is hot (thermal state serious or critical) or in Low Power Mode nothing runs above 30 fps.
/// - `calm` (hot, Low Power Mode or Reduce Motion) tells scenes to skip decorative effects.
/// - BattleScene has its own busy/idle switch and writes the view's rate itself: the governor leaves its timing
///   alone and only applies the heat cap (through `GameSKView`), until the scene reports with `setBusy`.
/// - CI screenshots (`-shot`): frozen, nothing changes with time, heat or power.
///
/// Scenes reach it through `Director.shared` (`calm`, `keepAwake`, `setBusy`).
final class FrameGovernor {
    static let shared = FrameGovernor()

    /// Seconds without a touch before a quiet screen drops to the idle rate.
    static let idleAfter: TimeInterval = 3
    /// A freshly shown screen keeps the full rate this long, so its entrance plays smoothly.
    static let entranceHold: TimeInterval = 6
    static let fullRate = 60
    static let idleRate = 30

    let frozen = ProcessInfo.processInfo.arguments.contains("-shot")

    private weak var view: SKView?
    /// What the screen asks for, before the heat cap.
    private var requested = FrameGovernor.fullRate
    /// 30 while the phone is hot or in Low Power Mode, otherwise 60.
    private(set) var cap = FrameGovernor.fullRate
    /// Hot phone, Low Power Mode or Reduce Motion: scenes skip decorative effects.
    private(set) var calm = false
    /// The scene on screen switches its own rate (BattleScene, until it calls `setBusy`).
    private var selfManaged = false
    /// A scene reported that something is playing: full rate until it reports the end.
    private var busy = false
    private var deadline: TimeInterval = 0
    private var timer: Timer?
    private var observing = false
    private var applying = false

    private init() {}

    func attach(_ v: SKView) {
        view = v
        guard !frozen, !observing else { return }
        observing = true
        let nc = NotificationCenter.default
        nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        nc.addObserver(forName: NSNotification.Name.NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        nc.addObserver(forName: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        // Back from the background: the state may have changed while no notification could arrive.
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
            self?.keepAwake(FrameGovernor.idleAfter)
        }
        refresh()
    }

    /// Every write to the view's `preferredFramesPerSecond` passes through here (see `GameSKView`), also the ones
    /// BattleScene and Director make directly: the wish is remembered and the heat cap applied.
    func clamped(_ fps: Int) -> Int {
        if !applying { requested = fps }
        return min(fps, cap)
    }

    /// A new scene is on screen. `selfManaged`: it switches its own rate (BattleScene).
    func sceneChanged(selfManaged: Bool) {
        self.selfManaged = selfManaged
        busy = false
        disarm()
        guard !frozen else { return }
        requested = FrameGovernor.fullRate
        apply()
        if !selfManaged { arm(FrameGovernor.entranceHold) }
    }

    /// A touch began anywhere on the screen.
    func touched() { keepAwake(FrameGovernor.idleAfter) }

    /// Full rate for at least `seconds` from now (a long animation that plays without touches).
    func keepAwake(_ seconds: TimeInterval) {
        guard !frozen, !selfManaged else { return }
        if requested != FrameGovernor.fullRate { requested = FrameGovernor.fullRate; apply() }
        if !busy { arm(seconds) }
    }

    /// For scenes that know when something is playing: `true` holds the full rate, `false` lets the screen go idle
    /// `idleAfter` seconds later. From the first call the governor runs this scene's rate.
    func setBusy(_ on: Bool, idleAfter: TimeInterval) {
        guard !frozen else { return }
        selfManaged = false
        busy = on
        if on {
            disarm()
            if requested != FrameGovernor.fullRate { requested = FrameGovernor.fullRate; apply() }
        } else {
            arm(idleAfter)
        }
    }

    private func refresh() {
        let info = ProcessInfo.processInfo
        let hot = info.thermalState == .serious || info.thermalState == .critical
        let saving = info.isLowPowerModeEnabled
        calm = hot || saving || UIAccessibility.isReduceMotionEnabled
        let newCap = (hot || saving) ? FrameGovernor.idleRate : FrameGovernor.fullRate
        if newCap != cap {
            cap = newCap
            apply()
        }
    }

    private func apply() {
        guard let v = view else { return }
        let fps = min(requested, cap)
        guard v.preferredFramesPerSecond != fps else { return }
        applying = true
        v.preferredFramesPerSecond = fps
        applying = false
    }

    private func arm(_ seconds: TimeInterval) {
        let now = ProcessInfo.processInfo.systemUptime
        deadline = max(deadline, now + seconds)
        if timer == nil { schedule(deadline - now) }
    }

    private func schedule(_ delay: TimeInterval) {
        let t = Timer(timeInterval: max(0.05, delay), repeats: false) { [weak self] _ in self?.fired() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func fired() {
        timer = nil
        guard !frozen, !selfManaged, !busy else { return }
        let left = deadline - ProcessInfo.processInfo.systemUptime
        if left > 0.05 { schedule(left); return }
        requested = FrameGovernor.idleRate
        apply()
    }

    private func disarm() {
        timer?.invalidate()
        timer = nil
        deadline = 0
    }
}

/// The game's one SKView. It tells the governor about every touch and passes every frame-rate request through the
/// governor's heat cap, so no scene has to know about thermal state or Low Power Mode.
final class GameSKView: SKView {
    override var preferredFramesPerSecond: Int {
        get { super.preferredFramesPerSecond }
        set {
            let fps = FrameGovernor.shared.clamped(newValue)
            if super.preferredFramesPerSecond != fps { super.preferredFramesPerSecond = fps }
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        FrameGovernor.shared.touched()
        super.touchesBegan(touches, with: event)
    }
}
