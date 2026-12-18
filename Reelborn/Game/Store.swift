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
    }

    static func saveRun(_ r: RunState?) {
        guard Director.shared.shot == nil else { return }
        if let r, r.screen != .victory, r.screen != .defeat, let data = try? JSONEncoder().encode(r) {
            d.set(data, forKey: runKey)
        } else {
            d.removeObject(forKey: runKey)
        }
    }

    static func loadRun() -> RunState? {
        guard Director.shared.shot == nil, let data = d.data(forKey: runKey) else { return nil }
        return try? JSONDecoder().decode(RunState.self, from: data)
    }
}
