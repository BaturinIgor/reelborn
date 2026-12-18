import Foundation
import AVFoundation

/// Licensed sound (Resources/Audio, see CREDITS.txt). Ambient session: respects the silent switch
/// and lets the player's own music keep playing. `pitch` raises a sound for rising streaks
/// (combo 1, 2, 3… and payout ticks climb), which is the main dopamine cue on a big spin.
enum Sfx: String, CaseIterable {
    case click = "sfx_click", tick = "sfx_tick", coin = "sfx_coin",
         sparkle = "sfx_sparkle",
         heavy = "sfx_stamp", hit = "sfx_thud", fail = "sfx_fail", win = "sfx_win",
         fanfare = "sfx_fanfare", pop = "sfx_merge_pop",
         chime = "sfx_dig_reveal", crumble = "sfx_dig_crumble",
         // Kenney Impact Sounds / Music Jingles / RPG Audio (CC0): one distinct sound per big moment.
         ult = "sfx_ult", mega = "sfx_mega", victory = "sfx_victory", evolve = "sfx_evolve", heal = "sfx_heal",
         defeat = "sfx_defeat", phase = "sfx_phase", bossEnter = "sfx_boss_enter", fateFull = "sfx_fate_full",
         hitHeavy = "sfx_hit_heavy", hitHeavy2 = "sfx_hit_heavy2", hitMed = "sfx_hit_med", hitMed2 = "sfx_hit_med2",
         block = "sfx_block", shield = "sfx_shield", stone = "sfx_reel_stop", stone2 = "sfx_reel_stop2",
         curse = "sfx_curse", hex = "sfx_hex", enemyDie = "sfx_enemy_die", slash = "sfx_slash", coins = "sfx_coins",
         hold = "sfx_hold", nudge = "sfx_nudge", reelSpin = "sfx_reel_spin", page = "sfx_page", open = "sfx_open"

    /// Two takes of the same impact alternate so repeated hits never sound machine-gunned.
    static func hit(heavy: Bool) -> Sfx {
        flip.toggle()
        return heavy ? (flip ? .hitHeavy : .hitHeavy2) : (flip ? .hitMed : .hitMed2)
    }
    static func stoneStop() -> Sfx { flip.toggle(); return flip ? .stone : .stone2 }
    private static var flip = false
}

final class Sound {
    static let shared = Sound()
    static let soundKey = "rb.sound", musicKey = "rb.music"

    var soundOn: Bool {
        get { UserDefaults.standard.object(forKey: Self.soundKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.soundKey) }
    }
    var musicOn: Bool {
        get { UserDefaults.standard.object(forKey: Self.musicKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.musicKey); newValue ? music(wanted ?? "menu") : stopMusic() }
    }

    private var pools: [Sfx: [AVAudioPlayer]] = [:]
    private var player: AVAudioPlayer?
    private var playing: String?
    private var wanted: String?
    private let muted: Bool

    private init() {
        muted = ProcessInfo.processInfo.arguments.contains("-shot")
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        // Pre-warm one player per sound off the main thread, so the first hit never reads from disk mid-animation.
        guard !muted else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var warm: [Sfx: [AVAudioPlayer]] = [:]
            for s in Sfx.allCases {
                guard let u = self?.url(s.rawValue, "caf"), let n = try? AVAudioPlayer(contentsOf: u) else { continue }
                n.enableRate = true; n.prepareToPlay(); warm[s] = [n]
            }
            DispatchQueue.main.async { for (k, v) in warm where self?.pools[k] == nil { self?.pools[k] = v } }
        }
    }

    private func url(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Audio")
            ?? Bundle.main.url(forResource: name, withExtension: ext)
    }

    /// pitch 1 = as recorded; 1.12 ≈ two semitones up.
    func play(_ s: Sfx, volume: Float = 1, pitch: Float = 1) {
        guard soundOn, !muted else { return }
        var pool = pools[s] ?? []
        let p: AVAudioPlayer
        if let free = pool.first(where: { !$0.isPlaying }) { p = free }
        else {
            guard pool.count < 5, let u = url(s.rawValue, "caf"), let n = try? AVAudioPlayer(contentsOf: u) else { return }
            n.enableRate = true
            n.prepareToPlay()
            pool.append(n); pools[s] = pool
            p = n
        }
        p.volume = volume
        p.rate = max(0.5, min(2, pitch))
        p.currentTime = 0
        p.play()
    }

    /// A looping ratchet under the spinning reels (RPG pack, not the casino pack), stopped when the last reel lands.
    private var loop: AVAudioPlayer?
    func startSpinLoop() {
        guard soundOn, !muted else { return }
        if loop == nil, let u = url(Sfx.reelSpin.rawValue, "caf"), let p = try? AVAudioPlayer(contentsOf: u) {
            p.numberOfLoops = -1; p.prepareToPlay(); loop = p
        }
        guard let loop, !loop.isPlaying else { return }
        loop.volume = 0; loop.currentTime = 0; loop.play()
        loop.setVolume(0.35, fadeDuration: 0.12)
    }
    func stopSpinLoop() {
        guard let loop, loop.isPlaying else { return }
        loop.setVolume(0, fadeDuration: 0.15)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            if self?.loop?.volume == 0 { self?.loop?.stop() }
        }
    }

    /// Music steps back for a big moment (ultimate, mega combo, boss kill), then returns.
    func duck(for seconds: TimeInterval) {
        guard let p = player else { return }
        p.setVolume(0.08, fadeDuration: 0.12)
        duckToken += 1
        let token = duckToken
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.duckToken == token, self.player === p else { return }
            p.setVolume(0.32, fadeDuration: 0.8)
        }
    }
    private var duckToken = 0

    /// Rising pitch for the i-th step of a streak (0-based), capped so it never squeaks.
    static func step(_ i: Int) -> Float { min(1.6, 1 + Float(i) * 0.08) }

    /// "menu", "map" or "battle". Crossfades when the track changes.
    func music(_ track: String) {
        wanted = track
        guard musicOn, !muted else { return }
        let name = "music_\(track)"
        if playing == name, player?.isPlaying == true { return }
        let old = player
        old?.setVolume(0, fadeDuration: 0.6)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { old?.stop() }
        guard let u = url(name, "m4a"), let p = try? AVAudioPlayer(contentsOf: u) else { return }
        p.numberOfLoops = -1
        p.volume = 0
        p.play()
        p.setVolume(0.32, fadeDuration: 0.9)
        player = p; playing = name
    }

    func stopMusic() {
        let m = player
        m?.setVolume(0, fadeDuration: 0.3)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { m?.stop() }
        player = nil; playing = nil
    }
}
