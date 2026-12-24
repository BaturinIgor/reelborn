import GameKit
import ReelbornCore

/// Game Center as a data layer only (1.0.2). The game draws its own Hall of Glory and never opens Apple's dashboard;
/// the one system screen is Apple's sign-in sheet, shown once to a player who is not signed in on this device
/// (Igor's OK, Dec 23). Two recurring boards: the Weekly Trial and the daily run, both scored by
/// `RunSummary.rankScore` on an equal start. Achievements stay local in 1.0.2.
enum GameCenter {
    static let weeklyBoard = "rb.board.weekly"
    static let dailyBoard = "rb.board.daily"

    struct Row { let rank: Int; let name: String; let score: Int; let me: Bool }
    struct Table { var top: [Row] = []; var me: Row?; var total = 0 }

    static var signedIn: Bool { GKLocalPlayer.local.isAuthenticated }
    static var playerName: String? { signedIn ? GKLocalPlayer.local.displayName : nil }
    /// CI screenshots: a made-up table, so the screen can be checked without an account.
    static var demo: [String: Table] = [:]
    private static var started = false
    private static var signInSheet: UIViewController?
    private static weak var host: UIViewController?
    /// True when Apple offered its sign-in sheet and the player has not seen it yet.
    static var canSignIn: Bool { !signedIn && signInSheet != nil }
    static func signIn() {
        guard let sheet = signInSheet, let host, host.presentedViewController == nil else { return }
        signInSheet = nil
        host.present(sheet, animated: true)
    }
    /// Called on the main queue when the player's sign-in state changes (the Records tab reloads itself).
    static var onChange: (() -> Void)?

    /// Call once at launch. Apple's sheet (if any) is presented from `host`.
    static func start(host: UIViewController) {
        guard !started else { return }
        started = true
        GKAccessPoint.shared.isActive = false
        GKLocalPlayer.local.authenticateHandler = { [weak host] sheet, _ in
            // Apple's sign-in sheet is kept, not thrown at a newcomer on first launch: it opens when the player
            // asks for the shared tables (the Records tab of the hall).
            if let sheet { signInSheet = sheet; GameCenter.host = host; DispatchQueue.main.async { onChange?() }; return }
            signInSheet = nil
            if GKLocalPlayer.local.isAuthenticated { resend() }
            DispatchQueue.main.async { onChange?() }
        }
    }

    static func board(for dailyKey: String) -> String { dailyKey.contains("-W") ? weeklyBoard : dailyBoard }

    /// The best ranked score of each period is kept on the device (R14), so it survives a relaunch, a day offline
    /// and a sign-in made later. Its own keys: the profile's `dailyBest` of 1.0.1 holds scores on the old scale.
    private static func slot(_ key: String) -> String { "rb.rank2." + key }
    static func best(for key: String) -> Int? {
        let v = UserDefaults.standard.integer(forKey: slot(key))
        return v > 0 ? v : nil
    }
    /// Only the running day and week take scores: a run begun before the reset and finished after it was played
    /// on the old map and must not land on the new table.
    static func isCurrent(_ key: String) -> Bool { key == Director.today.key || key == Director.thisWeek.key }

    /// The one way a ranked score reaches a table. `key`: the run's own day or week.
    static func submit(_ score: Int, key: String) {
        guard score > 0, isCurrent(key) else { return }
        if score > (best(for: key) ?? 0) { UserDefaults.standard.set(score, forKey: slot(key)) }
        send(key)
    }
    /// Sends the kept scores of the running day and week again (after sign-in, and when the Records tab opens).
    static func resend() { send(Director.today.key); send(Director.thisWeek.key) }
    private static func send(_ key: String) {
        guard signedIn, isCurrent(key), let score = best(for: key) else { return }
        GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [board(for: key)]) { _ in }
    }

    /// The board's current period: the first `count` places and the player's own row.
    static func load(_ board: String, count: Int, done: @escaping (Table?) -> Void) {
        if let t = demo[board] { done(t); return }
        guard signedIn else { done(nil); return }
        GKLeaderboard.loadLeaderboards(IDs: [board]) { boards, _ in
            guard let lb = boards?.first else { DispatchQueue.main.async { done(nil) }; return }
            lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: max(1, count))) { mine, entries, total, err in
                // R15: a failed load used to read as an empty table («Be the first!»).
                if err != nil, (entries ?? []).isEmpty, mine == nil { DispatchQueue.main.async { done(nil) }; return }
                var t = Table()
                let myID = GKLocalPlayer.local.gamePlayerID
                t.top = (entries ?? []).map { Row(rank: $0.rank, name: $0.player.displayName, score: $0.score, me: $0.player.gamePlayerID == myID) }
                if let m = mine { t.me = Row(rank: m.rank, name: m.player.displayName, score: m.score, me: true) }
                t.total = total
                DispatchQueue.main.async { done(t) }
            }
        }
    }
}
