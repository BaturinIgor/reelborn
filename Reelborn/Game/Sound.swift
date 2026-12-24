import Foundation
import AVFoundation
import AudioToolbox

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
         hold = "sfx_hold", nudge = "sfx_nudge", reelSpin = "sfx_reel_spin", page = "sfx_page", open = "sfx_open",
         // Layered from the same CC0 packs for the moments that had no sound of their own.
         actClear = "sfx_act_clear", boom = "sfx_boom", shatter = "sfx_shatter", toll = "sfx_toll", summon = "sfx_summon",
         mergeUp = "sfx_merge_up", crit = "sfx_crit", whoosh = "sfx_whoosh", coinRain = "sfx_coin_rain"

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

    private var player: AVAudioPlayer?
    private var playing: String?
    private var wanted: String?
    private let muted: Bool

    // Sound effects run on one AVAudioEngine with every clip decoded to PCM at launch and 10 voices, each through
    // its own varispeed unit. Nothing is created or read from disk while a hit plays (the old per-sound
    // AVAudioPlayers were created on the main thread mid-animation: one cause of the lag on hits), and the pitch
    // really rises (AVAudioPlayer.rate changed speed but kept pitch, so the rising combo cue was inaudible).
    private let engine = AVAudioEngine()
    private var voices: [(node: AVAudioPlayerNode, speed: AVAudioUnitVarispeed)] = []
    private var buffers: [Sfx: AVAudioPCMBuffer] = [:]
    private var nextVoice = 0
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    // Effects bus (R11, "ear-piercing"): every voice meets in one submixer at 0.7, then a peak limiter, then the output.
    // Before, the voices summed straight into the main mixer and stacked clips (heavy hit + boom) reached +4.1 dBFS
    // and clipped. Music and the reel loop are AVAudioPlayers: they do not pass through this bus and keep their level.
    private let sfxBus = AVAudioMixerNode()
    private var limiter: AVAudioUnitEffect?
    private static let busVolume: Float = 0.7
    /// Pitch range of an effect: past 1.3 the bright clips squeak, under 0.7 they turn to mud.
    private static let pitchRange: ClosedRange<Float> = 0.7...1.3
    /// At most `burstMax` voices may start inside `burstWindow` seconds; the extra ones are dropped (a pile of clips on
    /// one frame is noise, not a bigger hit).
    private static let burstWindow: TimeInterval = 0.06
    private static let burstMax = 3
    private var recentStarts: [TimeInterval] = []

    private init() {
        muted = ProcessInfo.processInfo.arguments.contains("-shot")
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        guard !muted else { return }
        engine.attach(sfxBus)
        for _ in 0..<10 {
            let n = AVAudioPlayerNode(), v = AVAudioUnitVarispeed()
            engine.attach(n); engine.attach(v)
            engine.connect(n, to: v, format: format)
            engine.connect(v, to: sfxBus, format: format)
            voices.append((n, v))
        }
        // Apple's peak limiter (present on iOS; if it ever is not, the bus goes straight to the output).
        var desc = AudioComponentDescription(componentType: kAudioUnitType_Effect,
                                             componentSubType: kAudioUnitSubType_PeakLimiter,
                                             componentManufacturer: kAudioUnitManufacturer_Apple,
                                             componentFlags: 0, componentFlagsMask: 0)
        if AudioComponentFindNext(nil, &desc) != nil {
            let lim = AVAudioUnitEffect(audioComponentDescription: desc)
            engine.attach(lim)
            engine.connect(sfxBus, to: lim, format: format)
            engine.connect(lim, to: engine.mainMixerNode, format: format)
            AudioUnitSetParameter(lim.audioUnit, kLimiterParam_PreGain, kAudioUnitScope_Global, 0, 0, 0)
            AudioUnitSetParameter(lim.audioUnit, kLimiterParam_AttackTime, kAudioUnitScope_Global, 0, 0.005, 0)
            AudioUnitSetParameter(lim.audioUnit, kLimiterParam_DecayTime, kAudioUnitScope_Global, 0, 0.05, 0)
            limiter = lim
        } else {
            engine.connect(sfxBus, to: engine.mainMixerNode, format: format)
        }
        sfxBus.outputVolume = Self.busVolume
        engine.mainMixerNode.outputVolume = 1
        try? engine.start()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            var loaded: [Sfx: AVAudioPCMBuffer] = [:]
            for s in Sfx.allCases { if let b = self.decode(s.rawValue) { loaded[s] = b } }
            DispatchQueue.main.async { self.buffers = loaded }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in
            if self?.engine.isRunning == false { try? self?.engine.start() }
        }
    }

    private func decode(_ name: String) -> AVAudioPCMBuffer? {
        guard let u = url(name, "caf"), let file = try? AVAudioFile(forReading: u) else { return nil }
        let src = file.processingFormat
        guard let raw = AVAudioPCMBuffer(pcmFormat: src, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: raw)) != nil else { return nil }
        if src.sampleRate == format.sampleRate && src.channelCount == format.channelCount && src.commonFormat == format.commonFormat
            && src.isInterleaved == format.isInterleaved { return raw }
        guard let conv = AVAudioConverter(from: src, to: format) else { return nil }
        let cap = AVAudioFrameCount(Double(raw.frameLength) * format.sampleRate / src.sampleRate) + 1024
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: cap) else { return nil }
        var fed = false
        var err: NSError?
        conv.convert(to: out, error: &err) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true; status.pointee = .haveData; return raw
        }
        return err == nil ? out : nil
    }

    private func url(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Audio")
            ?? Bundle.main.url(forResource: name, withExtension: ext)
    }

    /// pitch 1 = as recorded; 1.12 ≈ two semitones up (true pitch via varispeed). Clamped to 0.7…1.3.
    /// A rushed turn (tap-to-finish, scene x8) fires its count-up steps 6–8 ms apart: they would take every voice
    /// slot and the blow itself would be silent (R14). While this is set the small steps are dropped, so the hit,
    /// the boom and the death keep their place.
    var rushing = false
    private static let rushDropped: Set<Sfx> = [.tick, .pop, .chime, .coin, .fateFull]
    /// The blow and the death are never dropped by the burst cap (R15: a rushed kill could be silent).
    private static let alwaysHeard: Set<Sfx> = [.enemyDie, .mega, .boom, .hit, .hitHeavy, .hitHeavy2, .hitMed, .hitMed2, .crumble]

    func play(_ s: Sfx, volume: Float = 1, pitch: Float = 1) {
        guard soundOn, !muted, let b = buffers[s], !voices.isEmpty else { return }
        if rushing, Self.rushDropped.contains(s) { return }
        if !engine.isRunning {
            // Waking the engine takes a few ms: never on the main thread (R9: a hitch on the first tap after silence).
            guard !waking else { return }
            waking = true
            audioQueue.async { [weak self] in
                try? self?.engine.start()
                DispatchQueue.main.async { self?.waking = false; if self?.engine.isRunning == true { self?.play(s, volume: volume, pitch: pitch) } }
            }
            return
        }
        // No more than 3 voices start within 60 ms.
        let now = ProcessInfo.processInfo.systemUptime
        recentStarts.removeAll { now - $0 > Self.burstWindow }
        guard recentStarts.count < Self.burstMax || Self.alwaysHeard.contains(s) else { return }
        recentStarts.append(now)
        // Prefer an idle voice; otherwise steal the oldest.
        var idx = nextVoice
        for k in 0..<voices.count { let j = (nextVoice + k) % voices.count; if !voices[j].node.isPlaying { idx = j; break } }
        nextVoice = (idx + 1) % voices.count
        let v = voices[idx]
        v.node.stop()
        v.speed.rate = max(Self.pitchRange.lowerBound, min(Self.pitchRange.upperBound, pitch))
        v.node.volume = volume
        v.node.scheduleBuffer(b, at: nil, options: .interrupts, completionHandler: nil)
        v.node.play()
        scheduleSleep()
    }

    /// The effects engine pauses after a few silent seconds (R8 perf/heat: it rendered silence at 48 kHz all session).
    /// The longest effect (fanfare) is under 5 s; play() restarts the engine.
    private var sleepToken = 0
    private var waking = false
    private let audioQueue = DispatchQueue(label: "rb.audio", qos: .userInitiated)
    private func scheduleSleep() {
        sleepToken += 1
        let token = sleepToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, self.sleepToken == token, self.engine.isRunning else { return }
            self.audioQueue.async { self.engine.pause() }
        }
    }

    /// A looping ratchet under the spinning reels (RPG pack, not the casino pack), stopped when the last reel lands.
    private var loop: AVAudioPlayer?
    func startSpinLoop() {
        guard soundOn, !muted else { return }
        if loop == nil { warmLoop() }
        guard let loop, !loop.isPlaying else { return }
        loop.volume = 0; loop.currentTime = 0; loop.play()
        loop.setVolume(0.35, fadeDuration: 0.12)
    }
    func warmLoop() {
        guard loop == nil, let u = url(Sfx.reelSpin.rawValue, "caf"), let p = try? AVAudioPlayer(contentsOf: u) else { return }
        p.numberOfLoops = -1; p.prepareToPlay(); loop = p
    }
    /// Music fades out completely (victory stinger plays alone).
    func fadeMusicOut(_ t: TimeInterval = 0.25) { player?.setVolume(0, fadeDuration: t) }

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
    /// About a semitone a step: six audible steps before the 1.3 ceiling (0.08 a step ran out after four).
    static func step(_ i: Int) -> Float { min(1.3, 1 + Float(max(0, i)) * 0.05) }

    /// "menu", "map" or "battle". Crossfades when the track changes.
    func music(_ track: String) {
        wanted = track
        guard musicOn, !muted else { return }
        let name = "music_\(track)"
        if playing == name, player?.isPlaying == true { return }
        let old = player
        old?.setVolume(0, fadeDuration: 0.6)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { old?.stop() }
        playing = name
        guard let u = url(name, "m4a") else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let p = try? AVAudioPlayer(contentsOf: u) else { return }
            p.numberOfLoops = -1; p.volume = 0; p.prepareToPlay()
            DispatchQueue.main.async {
                guard let self, self.playing == name, self.musicOn else { return }
                p.play(); p.setVolume(0.32, fadeDuration: 0.9)
                self.player = p
            }
        }
    }

    func stopMusic() {
        let m = player
        m?.setVolume(0, fadeDuration: 0.3)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { m?.stop() }
        player = nil; playing = nil
    }
}
