import Foundation

/// When to ask "Enjoying Teli?": after you've rated a few titles, a while after the last of them, and
/// rarely. (`ReviewPrompt` also waits until you're not in the middle of something.) Skip Alarm has the
/// same rules, with tests: App/Review/ReviewTiming.swift there.
struct ReviewTiming: Codable, Equatable {
    /// How long to leave you alone after rating something.
    static let wait: TimeInterval = 30
    static let ratingsNeeded = 3
    /// Get to know Teli first.
    static let timeBeforeFirst: TimeInterval = 3 * 86_400
    static let timeBetween: TimeInterval = 120 * 86_400
    /// For as long as the app is installed.
    static let mostAsks = 3
    /// No quiet time came within a day: wait for the next rating instead.
    static let staysFresh: TimeInterval = 86_400

    private(set) var firstUse: Date
    /// Since the last time it asked.
    private(set) var ratings = 0
    private(set) var readyAt: Date?
    private(set) var asks = 0
    private(set) var lastAsked: Date?
    /// You said you like it: never asks again.
    private(set) var isDone = false

    /// `returning`: you used Teli before it kept track of this.
    init(now: Date = Date(), returning: Bool = false) {
        firstUse = returning ? now.addingTimeInterval(-Self.timeBeforeFirst) : now
    }

    mutating func rated(now: Date = Date()) {
        ratings += 1
        readyAt = now.addingTimeInterval(Self.wait)
    }

    func isDue(now: Date = Date()) -> Bool {
        guard !isDone, asks < Self.mostAsks, ratings >= Self.ratingsNeeded,
              now.timeIntervalSince(firstUse) >= Self.timeBeforeFirst,
              let readyAt, now >= readyAt, now.timeIntervalSince(readyAt) < Self.staysFresh else { return false }
        return lastAsked.map { now.timeIntervalSince($0) >= Self.timeBetween } ?? true
    }

    mutating func asked(now: Date = Date()) {
        asks += 1
        lastAsked = now
        ratings = 0
        readyAt = nil
    }

    mutating func likedIt() { isDone = true }
}

/// What someone wrote about what they don't like. The only typed text Teli ever sends, and only
/// when they tap Send.
enum FeedbackText {
    static let maxLength = 500
    /// Mixpanel cuts off longer values.
    static let pieceBytes = 255

    static func clean(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
    }

    /// `message`, and `message_2`, `message_3`… for what doesn't fit in one value.
    static func properties(_ text: String) -> [String: Any] {
        var pieces = [""]
        var bytes = 0
        for character in clean(text) {
            let size = String(character).utf8.count
            if bytes > 0, bytes + size > pieceBytes { pieces.append(""); bytes = 0 }
            pieces[pieces.count - 1].append(character)
            bytes += size
        }
        return Dictionary(uniqueKeysWithValues: pieces.enumerated().map { ($0 == 0 ? "message" : "message_\($0 + 1)", $1) })
    }
}
