import Foundation
import GoogleMobileAds
import Observation
import UserMessagingPlatform

/// Google AdMob native ads, for the ads between cards. The app ID and ad unit ID are in project.yml
/// (GADApplicationIdentifier and TeliNativeAdUnitID). Debug and TestFlight builds show Google's test
/// ads instead: tapping your own live ads can get an AdMob account suspended.
@Observable
final class Ads: NSObject, NativeAdLoaderDelegate {
    static let shared = Ads()

    /// Titles between ads: two, then an ad.
    private static let every = 2

    /// Loaded ads, in the order they're shown. Nothing here (offline, say) means a row with no ads.
    private(set) var loaded: [NativeAd] = []
    var isReady: Bool { !loaded.isEmpty }

    @ObservationIgnored private var loader: AdLoader?
    @ObservationIgnored private var asked = Date.distantPast
    /// The consent form is up, or about to be.
    @ObservationIgnored private(set) var asking = false

    /// Where the law gives you a say over ads (the EU, UK and Switzerland), Settings has a row to change it.
    private(set) var hasChoices = false

    /// Google's public test unit for native ads.
    private static let testUnit = "ca-app-pub-3940256099942544/3986624511"

    /// True for debug builds and TestFlight installs (their App Store receipt is a sandbox one).
    static var isTestBuild: Bool {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }

    private static var unit: String {
        if isTestBuild { return testUnit }
        return Bundle.main.object(forInfoDictionaryKey: "TeliNativeAdUnitID") as? String ?? ""
    }

    /// Asks for consent where it's needed, with Google's own form (written in AdMob, under Privacy &
    /// messaging), then loads ads. Everywhere else no form comes up. No answer, no ads.
    @MainActor func start() {
        guard loader == nil, !asking, !Self.unit.isEmpty else { return }
        asking = true
        Task { @MainActor in
            defer { asking = false }
            let info = ConsentInformation.shared
            let parameters = RequestParameters()
            #if DEBUG
            // Pretends to be in the EU, to see the form: ScreenshotTests uses it.
            if ProcessInfo.processInfo.arguments.contains("-inEurope") {
                info.reset()
                let debug = DebugSettings()
                debug.geography = .EEA
                parameters.debugSettings = debug
            }
            #endif
            do {
                try await info.requestConsentInfoUpdate(with: parameters)
                try await ConsentForm.loadAndPresentIfRequired(from: nil)
            } catch {
                print("Ad consent: \(error.localizedDescription)")
            }
            hasChoices = info.privacyOptionsRequirementStatus == .required
            // With no connection this is still the last visit's answer.
            if info.canRequestAds { begin() }
        }
    }

    /// Google's form again, to change your answer.
    @MainActor func choose() async {
        try? await ConsentForm.presentPrivacyOptionsForm(from: nil)
        if ConsentInformation.shared.canRequestAds { begin() }
    }

    private func begin() {
        guard loader == nil else { return }
        // Ads are chosen by what's on screen, not by following you around: that's what the privacy
        // policy and the App Store privacy label say.
        MobileAds.shared.requestConfiguration.publisherPrivacyPersonalizationState = .disabled
        MobileAds.shared.start()
        load()
    }

    /// The nth ad in a row, going round again if there aren't that many.
    func ad(_ n: Int) -> NativeAd? { loaded.isEmpty ? nil : loaded[n % loaded.count] }

    /// The nth ad came up: gets more once you're near the last of them.
    func shown(_ n: Int) {
        if n >= loaded.count - 2 && loaded.count < 40 { load() }
    }

    private func load() {
        guard loader?.isLoading != true, Date().timeIntervalSince(asked) > 20 else { return }
        asked = Date()
        let several = MultipleAdsAdLoaderOptions()
        several.numberOfAds = 5
        let next = AdLoader(adUnitID: Self.unit, rootViewController: nil, adTypes: [.native], options: [several])
        next.delegate = self
        loader = next
        next.load(Request())
    }

    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) { loaded.append(nativeAd) }
    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: any Error) {}

    // MARK: Places in the row

    /// Which slot of the row a card is in, with an ad after every few.
    static func slot(of card: Int) -> Int { card + card / every }

    static func isAd(_ slot: Int) -> Bool { slot % (every + 1) == every }

    /// Which ad is in an ad's slot, counting from 0.
    static func number(_ slot: Int) -> Int { slot / (every + 1) }

    /// How far along the cards a place in the row is: it waits at the card before while an ad is up.
    static func card(at slot: Double) -> Double {
        let size = Double(every + 1)
        let group: Double = (slot / size).rounded(.down)
        let into: Double = slot - group * size
        return group * Double(every) + min(into, Double(every - 1)) + max(0, into - Double(every))
    }
}
