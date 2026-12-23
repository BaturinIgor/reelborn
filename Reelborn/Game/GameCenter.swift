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
    /// Scores made before sign-in finished (or offline) wait here and go out when the player is known.
    private static var pending: [(Int, String)] = []

    /// Call once at launch. Apple's sheet (if any) is presented from `host`.
    static func start(host: UIViewController) {
        guard !started else { return }
        started = true
        GKAccessPoint.shared.isActive = false
        GKLocalPlayer.local.authenticateHandler = { [weak host] sheet, _ in
            // Apple's sign-in sheet is kept, not thrown at a newcomer on first launch: it opens when the player
            // asks for the shared tables (the Records tab of the hall).
            if let sheet { signInSheet = sheet; GameCenter.host = host; return }
            signInSheet = nil
            guard GKLocalPlayer.local.isAuthenticated else { return }
            let wait = pending; pending = []
            for (score, board) in wait { submit(score, board: board) }
        }
    }

    static func board(for dailyKey: String) -> String { dailyKey.contains("-W") ? weeklyBoard : dailyBoard }

    static func submit(_ score: Int, board: String) {
        guard score > 0 else { return }
        guard signedIn else { pending.append((score, board)); return }
        GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [board]) { _ in }
    }

    /// The board's current period: the first `count` places and the player's own row.
    static func load(_ board: String, count: Int, done: @escaping (Table?) -> Void) {
        if let t = demo[board] { done(t); return }
        guard signedIn else { done(nil); return }
        GKLeaderboard.loadLeaderboards(IDs: [board]) { boards, _ in
            guard let lb = boards?.first else { DispatchQueue.main.async { done(nil) }; return }
            lb.loadEntries(for: .global, timeScope: .allTime, range: NSRange(location: 1, length: max(1, count))) { mine, entries, total, _ in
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
