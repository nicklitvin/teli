import Foundation

/// A message someone writes to us in Contact support: the only typed text Teli ever sends.
enum Message {
    static let longest = 500
    /// Mixpanel cuts off longer values.
    private static let pieceBytes = 255

    static func clean(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(longest))
    }

    /// `message`, and `message_2`, `message_3`… for what doesn't fit in one value.
    static func properties(_ text: String) -> [String: String] {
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
