import Observation
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Decides when "Enjoying Teli?" comes up. `ReviewTiming` says whether it's time at all; this adds "not
/// now": it waits until the map has been left alone for a few seconds with nothing open and nothing
/// being typed.
@MainActor @Observable
final class ReviewPrompt {
    static let shared = ReviewPrompt()

    static let appStorePage = URL(string: "https://apps.apple.com/app/id6836695436?action=write-review")!
    private static let key = "teli.review"
    /// No touches for this long.
    private static let quietTime: TimeInterval = 8

    var isShowing = false

    @ObservationIgnored private var timing: ReviewTiming?
    @ObservationIgnored private var busyUntilNow = Date()
    /// The guide, what's new or an update already came up since Teli was opened: that's enough for one visit.
    @ObservationIgnored private var visitIsTaken = false
    @ObservationIgnored private weak var watchedWindow: UIWindow?

    /// Call once at launch. `returning`: you've used Teli before.
    func start(returning: Bool) {
        guard timing == nil else { return }
        if let saved = UserDefaults.standard.string(forKey: Self.key),
           let old = try? JSONDecoder().decode(ReviewTiming.self, from: Data(saved.utf8)) {
            timing = old
        } else {
            timing = ReviewTiming(returning: returning)
            save()
        }
    }

    func rated() {
        timing?.rated()
        save()
    }

    /// Runs while Teli is in front.
    func watch(_ router: Router) async {
        busyUntilNow = Date()  // never right as Teli opens
        while !Task.isCancelled {
            watchTouches()
            askIfQuiet(router)
            try? await Task.sleep(for: .seconds(1))
        }
    }

    func wentToBackground() { visitIsTaken = false }

    private func askIfQuiet(_ router: Router) {
        if router.greeting { visitIsTaken = true }
        guard !isShowing, !visitIsTaken, timing?.isDue() == true else { return }
        if isBusy(router) { busyUntilNow = Date() }
        guard Date().timeIntervalSince(busyUntilNow) >= Self.quietTime else { return }
        timing?.asked()
        save()
        isShowing = true
        Track.log("review_ask")
    }

    private func isBusy(_ router: Router) -> Bool {
        guard UIApplication.shared.applicationState == .active, let root = watchedWindow?.rootViewController else { return true }
        return root.isPresentingSomething || UIResponder.isTyping || !router.path.isEmpty || Ads.shared.asking
    }

    private func watchTouches() {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?.keyWindow
        guard let window, window !== watchedWindow else { return }
        watchedWindow = window
        window.addGestureRecognizer(TouchWatcher { [weak self] in self?.busyUntilNow = Date() })
    }

    func likesIt() {
        timing?.likedIt()
        save()
    }

    private func save() {
        guard let timing, let data = try? JSONEncoder().encode(timing) else { return }
        UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: Self.key)
    }
}

/// Notices every touch without getting in its way.
private final class TouchWatcher: UIGestureRecognizer {
    private let onTouch: () -> Void

    init(onTouch: @escaping () -> Void) {
        self.onTouch = onTouch
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        onTouch()
        state = .failed
    }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
}

private extension UIViewController {
    /// A sheet, an alert or a menu is up, here or further in.
    var isPresentingSomething: Bool {
        presentedViewController != nil || children.contains(where: \.isPresentingSomething)
    }
}

private extension UIResponder {
    private weak static var first: UIResponder?

    /// The cursor is in a text field, with or without the keyboard on screen.
    static var isTyping: Bool {
        first = nil
        UIApplication.shared.sendAction(#selector(noteAsFirst), to: nil, from: nil, for: nil)
        return first is any UITextInput
    }

    @objc private func noteAsFirst() { UIResponder.first = self }
}
