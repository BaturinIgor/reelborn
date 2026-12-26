import Foundation
import ReelbornCore

/// Saves the profile (meta progress) and the run in progress. Local for now; iCloud later.
enum Store {
    private static let d = UserDefaults.standard
    private static let profileKey = "reelborn.profile.v1"
    private static let runKey = "reelborn.run.v1"

    static var profile: Profile = {
        guard Director.shared.shot == nil, let data = d.data(forKey: profileKey) else { return Profile() }
        if let p = try? JSONDecoder().decode(Profile.self, from: data) { return p }
        // Never silently wipe progress: keep the unreadable save aside before starting fresh.
        d.set(data, forKey: profileKey + ".backup.\(Int(Date().timeIntervalSince1970))")
        return Profile()
    }()

    static func saveProfile() {
        guard Director.shared.shot == nil, let data = try? JSONEncoder().encode(profile) else { return }
        d.set(data, forKey: profileKey)
        CloudSave.push()
    }

    /// Saves the run in progress (nil clears it). Only a run the player actually started or resumed is
    /// written: the placeholder run made at launch never becomes a "Continue".
    static func saveRun(_ r: RunState?) {
        guard Director.shared.shot == nil else { return }
        if r != nil && !Director.shared.runStarted { return }
        if let r, let data = try? JSONEncoder().encode(r) {
            d.set(data, forKey: runKey)
        } else {
            d.removeObject(forKey: runKey)
        }
    }

    static func loadRun() -> RunState? {
        guard Director.shared.shot == nil, let data = d.data(forKey: runKey) else { return nil }
        if var r = try? JSONDecoder().decode(RunState.self, from: data) {
            // R16: a fight settled at the strike (saved there since 1.0.2) but never reopened is closed here, so its
            // kills, its boss and a lethal blow are counted whichever button the player presses next.
            if let b = r.battle, b.phase != .player { r.finishBattle() }
            // A run that ended (e.g. death in an event) but was never recorded because the app was closed
            // before Continue: record it now so its stardust, run count and daily attempt are not lost.
            if r.screen == .victory || r.screen == .defeat {
                let s = RunSummary(run: r, daily: Director.shared.dailyKey(for: r))
                Director.shared.submitRanked(s, run: r)   // R15: a ranked run closed on its result text kept its record but lost its place
                _ = profile.record(s, arcanaSeen: r.arcana)
                saveProfile()
                d.removeObject(forKey: runKey)
                return nil
            }
            return r
        }
        // Like the profile: keep the unreadable save aside (for support) instead of dropping it silently.
        d.set(data, forKey: runKey + ".backup.\(Int(Date().timeIntervalSince1970))")
        d.removeObject(forKey: runKey)
        return nil
    }
}
