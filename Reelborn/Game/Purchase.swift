import Foundation
import StoreKit

/// Free download: act 1 is the trial; one non-consumable unlocks acts 2–3 for good.
/// StoreKit 2; the entitlement is cached so the game opens offline.
final class Purchase {
    static let shared = Purchase()
    static let productID = "com.dawnwell.reelborn.fullgame"
    private let key = "rb.fullGame"
    private(set) var product: Product?
    private var updates: Task<Void, Never>?

    var unlocked: Bool {
        if Director.shared.shot != nil { return true }   // CI screenshots play every act
        return UserDefaults.standard.bool(forKey: key)
    }
    /// Price in the player's currency (e.g. «2,99 €»); nil until the App Store answers.
    var price: String? { product?.displayPrice }

    func start() {
        updates = Task { [weak self] in
            for await r in Transaction.updates {
                if case .verified(let t) = r { self?.apply(t); await t.finish() }
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        for await r in Transaction.currentEntitlements {
            if case .verified(let t) = r, t.productID == Self.productID { apply(t) }
        }
        if product == nil { product = try? await Product.products(for: [Self.productID]).first }
    }

    private func apply(_ t: Transaction) {
        guard t.productID == Self.productID else { return }
        UserDefaults.standard.set(t.revocationDate == nil, forKey: key)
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
