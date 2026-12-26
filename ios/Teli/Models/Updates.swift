import Foundation

/// What to say about versions when you open Teli: what's new, once after each update, and that there's
/// a newer version on the App Store.
enum Updates {
    /// A version on the App Store that's newer than this one.
    struct Newer: Identifiable {
        let version: String
        let items: [String]
        let page: URL
        var id: String { version }
    }

    private static let seenKey = "teli.version.seen"
    private static let skippedKey = "teli.version.skipped"
    private static let checkedKey = "teli.version.checked"
    @MainActor private static var offered = false

    static func isNewer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }

    /// The notes since the version you opened last. Nothing on a first visit, or if you've seen them.
    /// `returning`: you used Teli before it kept track of this, so you get the latest notes only.
    static func unseen(returning: Bool) -> [Version.Note] {
        let defaults = UserDefaults.standard
        let last = defaults.string(forKey: seenKey)
        defaults.set(Version.current, forKey: seenKey)
        guard let last else { return returning ? [Version.notes[0]] : [] }
        return Version.notes.filter { isNewer($0.version, than: last) }
    }

    static func skip(_ version: String) { UserDefaults.standard.set(version, forKey: skippedKey) }

    /// Asks the App Store, at most every 6 hours, and offers an update once per launch.
    @MainActor static func check() async -> Newer? {
        let defaults = UserDefaults.standard
        guard !offered, Date().timeIntervalSince1970 - defaults.double(forKey: checkedKey) > 6 * 3600,
              var link = URLComponents(string: "https://itunes.apple.com/lookup") else { return nil }
        link.queryItems = [URLQueryItem(name: "bundleId", value: Bundle.main.bundleIdentifier),
                           // Apple keeps old answers for a while; this asks for a fresh one.
                           URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970 / 300)))]
        // Without a country it looks in the US store.
        if let country = Locale.current.region?.identifier { link.queryItems?.append(URLQueryItem(name: "country", value: country.lowercased())) }
        guard let url = link.url,
              let (data, _) = try? await URLSession.shared.data(for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)),
              let found = try? JSONDecoder().decode(Lookup.self, from: data) else { return nil }
        defaults.set(Date().timeIntervalSince1970, forKey: checkedKey)
        guard let app = found.results.first, let page = URL(string: app.trackViewUrl),
              isNewer(app.version, than: Version.current), app.version != defaults.string(forKey: skippedKey) else { return nil }
        offered = true
        let items = (app.releaseNotes ?? "").split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "•-* ")) }.filter { !$0.isEmpty }
        return Newer(version: app.version, items: items.isEmpty ? ["Fixes and improvements"] : items, page: page)
    }

    private struct Lookup: Decodable {
        struct App: Decodable {
            let version: String
            let trackViewUrl: String
            let releaseNotes: String?
        }
        let results: [App]
    }
}
