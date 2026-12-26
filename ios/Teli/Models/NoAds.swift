import Foundation
import Observation
import StoreKit

/// The one-time "Remove ads" purchase. Its price is set in App Store Connect, and the App Store keeps
/// track of who owns it, so it comes back on a new phone (or with Restore purchase).
@MainActor @Observable
final class NoAds {
    static let shared = NoAds()

    /// The in-app purchase's product ID in App Store Connect (a non-consumable).
    static let productID = "com.nicklitvin.teli.noads"
    private static let key = "teli.noads"

    /// Ads are gone. Remembered between launches, so none flash up before the App Store answers.
    private(set) var owned = UserDefaults.standard.bool(forKey: NoAds.key)
    private(set) var product: Product?
    /// The question is on screen.
    var asking = false

    @ObservationIgnored private var updates: Task<Void, Never>?

    func start() async {
        if updates == nil {
            // Purchases finished elsewhere: approved by a parent, made on another device, or refunded.
            updates = Task {
                for await result in Transaction.updates {
                    if case .verified(let t) = result { await t.finish() }
                    await self.check()
                }
            }
        }
        await check()
        await load()
    }

    /// Asks whether to remove ads, with the price if the App Store has it.
    func ask(from place: String) {
        Track.log("remove_ads_ask", ["from": place])
        Task {
            await load()
            asking = true
        }
    }

    /// Buys it. Returns what to tell you, if anything.
    func buy() async -> String? {
        guard let product else { return nil }
        do {
            switch try await product.purchase() {
            case .success(.verified(let t)):
                await t.finish()
                set(true)
                Track.log("remove_ads_result", ["value": "bought"])
                return "Ads removed. Thank you!"
            case .success(.unverified):
                Track.log("remove_ads_result", ["value": "unverified"])
                return "The App Store couldn’t confirm that purchase"
            case .pending:
                Track.log("remove_ads_result", ["value": "pending"])
                return "Ads go away once the purchase is approved"
            case .userCancelled:
                Track.log("remove_ads_result", ["value": "cancelled"])
                return nil
            @unknown default:
                return nil
            }
        } catch {
            Track.log("remove_ads_result", ["value": "failed"])
            return "The purchase didn’t go through"
        }
    }

    func restore() async -> String {
        try? await AppStore.sync()
        await check()
        Track.log("remove_ads_restore", ["found": owned])
        return owned ? "Ads removed. Welcome back!" : "No purchase found for this Apple account"
    }

    private func load() async {
        guard product == nil else { return }
        product = try? await Product.products(for: [Self.productID]).first
    }

    private func check() async {
        var has = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == Self.productID, t.revocationDate == nil { has = true }
        }
        set(has)
    }

    private func set(_ has: Bool) {
        guard has != owned else { return }
        owned = has
        UserDefaults.standard.set(has, forKey: Self.key)
    }
}
