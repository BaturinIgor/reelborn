import Foundation
import StoreKit
import ReelbornCore

/// Free download: act 1 is the trial; one non-consumable unlocks acts 2–3 for good.
/// StoreKit 2; the entitlement is cached so the game opens offline.
final class Purchase {
    static let shared = Purchase()
    static let productID = "com.dawnwell.reelborn.fullgame"
    /// Last day of the launch price set in App Store Connect (tools/ci asc.py `iaps 2027-01-08`).
    static let launchUntil = ISO8601DateFormatter().date(from: "2027-01-08T00:00:00Z") ?? .distantPast
    private let key = "rb.fullGame"
    private(set) var product: Product?
    private var updates: Task<Void, Never>?

    var unlocked: Bool {
        #if DEBUG
        if let s = Director.shared.shot, !s.hasSuffix("_locked") { return true }   // CI screenshots (Debug only) play every act
        #endif
        return UserDefaults.standard.bool(forKey: key)
    }
    /// The free trial plays two heroes and lights the first stars of each constellation; the rest is the full game.
    static let trialHeroes: Set<HeroID> = [.knight, .witch]
    static let trialStars = 3
    func heroOpen(_ h: HeroID) -> Bool { unlocked || Self.trialHeroes.contains(h) }
    func starOpen(_ index: Int) -> Bool { unlocked || index < Self.trialStars }
    /// Opens the purchase screen; "Later" goes back to `back`.
    static func offer(back: @escaping () -> Void) {
        let pw = UnlockScene { back() }; pw.laterReturns = true; Director.shared.present(pw)
    }
    /// Price in the player's currency (e.g. «2,99 €»); nil until the App Store answers.
    var price: String? { product?.displayPrice }
    /// The price after the launch discount ($2.99 → $4.99 tier, same ratio in every currency, same cents ending).
    var fullPrice: String? {
        guard let p = product else { return nil }
        let now = NSDecimalNumber(decimal: p.price).doubleValue
        guard now > 0 else { return nil }
        let frac = now - now.rounded(.down)
        var full = (now * 499 / 299).rounded()
        if frac > 0.001 { full -= (1 - frac) }
        return Decimal(full).formatted(p.priceFormatStyle)
    }

    func start() {
        updates = Task { [weak self] in
            for await r in Transaction.updates {
                switch r {
                case .verified(let t): self?.apply(t); await t.finish()
                case .unverified(let t, _): await t.finish()   // never grant it, but don't leave it pending forever
                }
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        // A refund made while the app was closed drops the item from current entitlements: clear the cache then.
        var entitled = false
        for await r in Transaction.currentEntitlements {
            if case .verified(let t) = r, t.productID == Self.productID { apply(t); entitled = entitled || t.revocationDate == nil }
        }
        if !entitled, let latest = await Transaction.latest(for: Self.productID), case .verified(let t) = latest, t.revocationDate != nil {
            UserDefaults.standard.set(false, forKey: key)
        }
        if product == nil, let p = try? await Product.products(for: [Self.productID]).first {
            await MainActor.run { self.product = p }   // read from scenes on the main thread
        }
    }

    static let unlockedNote = Notification.Name("rb.unlocked")

    private func apply(_ t: Transaction) {
        guard t.productID == Self.productID else { return }
        let was = UserDefaults.standard.bool(forKey: key)
        UserDefaults.standard.set(t.revocationDate == nil, forKey: key)
        if !was && t.revocationDate == nil { NotificationCenter.default.post(name: Self.unlockedNote, object: nil) }
    }

    enum Outcome { case bought, cancelled, pending, failed }

    func buy() async -> Outcome {
        if product == nil { await refresh() }
        guard let p = product else { return .failed }
        do {
            switch try await p.purchase() {
            case .success(let r):
                guard case .verified(let t) = r else { return .failed }
                apply(t); await t.finish()
                return .bought
            case .userCancelled: return .cancelled
            case .pending: return .pending
            @unknown default: return .failed
            }
        } catch { return .failed }
    }

    /// Restore Purchases: syncs with the App Store, then re-reads the entitlement.
    func restore() async -> Bool {
        try? await AppStore.sync()
        await refresh()
        return unlocked
    }
}
