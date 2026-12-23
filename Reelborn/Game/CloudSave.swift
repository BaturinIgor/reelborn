import Foundation
import ReelbornCore

/// The profile's copy in iCloud (1.0.2): stars, heroes, codex, medals and records follow the player to a new phone
/// and survive a reinstall. Silent: no screen of its own, one line in Settings. The two copies are joined with
/// `Profile.merged(with:)`, which never loses anything, so there is no «which save do you keep» question.
/// The run in progress stays on the device.
enum CloudSave {
    private static let key = "rb.profile.v1"
    private static var started = false

    /// The player is signed in to iCloud on this device.
    static var available: Bool { FileManager.default.ubiquityIdentityToken != nil }

    static func start() {
        guard !started, Director.shared.shot == nil else { return }
        started = true
        let store = NSUbiquitousKeyValueStore.default
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: store, queue: .main) { _ in pull() }
        store.synchronize()
        pull()
    }

    /// Joins the cloud copy into the local one; sends the result back when the cloud is behind.
    private static func pull() {
        let store = NSUbiquitousKeyValueStore.default
        guard let data = store.data(forKey: key), let remote = try? JSONDecoder().decode(Profile.self, from: data) else {
            // Nothing readable in the cloud yet (or a newer format this version cannot read: never overwrite that).
            if store.data(forKey: key) == nil { push() }
            return
        }
        let local = Store.profile
        let joined = local.merged(with: remote)
        if joined != local { Store.profile = joined; Store.saveProfile() }
        else if joined != remote { push() }
    }


    /// Called after every local save.
    static func push() {
        guard started, let data = try? JSONEncoder().encode(Store.profile) else { return }
        let store = NSUbiquitousKeyValueStore.default
        // A cloud copy this version cannot read, or one written by a newer version, is left alone.
        if let there = store.data(forKey: key) {
            if SaveSchema.version(of: there) > SaveSchema.current || (try? JSONDecoder().decode(Profile.self, from: there)) == nil { return }
        } else if Store.profile == Profile() {
            // A fresh install has nothing to send: an empty copy must not race the real one from another device.
            return
        }
        store.set(data, forKey: key)
    }
}
