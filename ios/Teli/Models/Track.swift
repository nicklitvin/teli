import UIKit

/// Which parts of Teli get used, sent to Mixpanel: events and their properties are listed in the main
/// README, and src/lib/track.ts sends the same ones from the web. An event says which control was
/// used, never which title, or what you typed or wrote. The one exception is `feedback`: a message you
/// write to us about Teli and send yourself. Events wait on the device until there's a connection.
enum Track {
    /// Teli's Mixpanel project token (public: it can only add events).
    private static let token = "a3a8f1d82006ab2963170308b2621e85"
    private static let url = URL(string: "https://api.mixpanel.com/track?ip=0")!  // ip=0: no location from the IP address
    private static let most = 400
    private static let oldest = 4.5 * 86400.0  // Mixpanel turns away events older than 5 days

    // Everything below is only touched on this queue.
    private static let line = DispatchQueue(label: "teli.track", qos: .utility)
    private static var waiting: [[String: Any]] = load()
    private static var sending = false
    private static var flushSoon = false

    /// A random ID for this install, tied to nothing else.
    private static let person: String = {
        let key = "teli.track.id"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }()

    static func log(_ event: String, _ properties: [String: Any] = [:]) {
        let now = Date()
        line.async {
            var p = properties
            p["token"] = token
            p["distinct_id"] = person
            p["time"] = Int(now.timeIntervalSince1970 * 1000)
            p["$insert_id"] = UUID().uuidString
            p["platform"] = "ios"
            p["app_version"] = Version.current
            p["test_build"] = Ads.isTestBuild
            waiting.append(["event": event, "properties": p])
            if waiting.count > most { waiting.removeFirst(waiting.count - most) }
            guard !flushSoon else { return }
            flushSoon = true
            line.asyncAfter(deadline: .now() + 5) { flushSoon = false; flush() }
        }
    }

    /// A choice in the filters (or a genre's name on the map) was turned on or off.
    static func filter(_ section: String, _ value: String, on: Bool = true, from: String = "filters") {
        log("filter", ["section": section, "value": value, "on": on, "from": from])
    }

    // MARK: Visits

    /// Small things that happen a lot, counted and sent as one event when you leave.
    enum Count: String, CaseIterable { case cards_swiped, ads_seen, map_drags, map_pinches }
    private static var counts: [Count: Int] = [:]
    private static var opened: Date?

    static func count(_ c: Count) { line.async { counts[c, default: 0] += 1 } }

    /// The app came to the front.
    static func open(_ properties: [String: Any]) {
        line.async {
            guard opened == nil else { return }
            opened = Date()
            log("app_open", properties)
        }
    }

    @MainActor private static var extraTime = UIBackgroundTaskIdentifier.invalid

    @MainActor private static func endExtraTime() {
        guard extraTime != .invalid else { return }
        UIApplication.shared.endBackgroundTask(extraTime)
        extraTime = .invalid
    }

    /// The app went to the background: sends what's waiting, with a little extra time to do it.
    @MainActor static func close() {
        endExtraTime()
        extraTime = UIApplication.shared.beginBackgroundTask { Task { @MainActor in endExtraTime() } }
        line.async {
            guard let since = opened else { return }
            var p: [String: Any] = ["seconds": Int(Date().timeIntervalSince(since))]
            for c in Count.allCases { p[c.rawValue] = counts[c] ?? 0 }
            opened = nil
            counts = [:]
            log("app_close", p)
            line.async { save(); flush() }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(8))
            endExtraTime()
        }
    }

    // MARK: Sending

    private static func flush() {
        let cutoff = Int((Date().timeIntervalSince1970 - oldest) * 1000)
        waiting.removeAll { stamp($0) < cutoff }
        guard !sending, !waiting.isEmpty else { return }
        let batch = Array(waiting.prefix(50))
        guard let body = try? JSONSerialization.data(withJSONObject: batch) else { waiting = []; return }
        sending = true
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        URLSession.shared.dataTask(with: request) { _, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            line.async {
                sending = false
                guard ok else { return save() }
                let sent = Set(batch.map(id))
                waiting.removeAll { sent.contains(id($0)) }
                save()
                if !waiting.isEmpty { flush() }
            }
        }.resume()
    }

    private static func id(_ e: [String: Any]) -> String { (e["properties"] as? [String: Any])?["$insert_id"] as? String ?? "" }
    private static func stamp(_ e: [String: Any]) -> Int { (e["properties"] as? [String: Any])?["time"] as? Int ?? 0 }

    private static var file: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("teli-events.json")
    }

    private static func load() -> [[String: Any]] {
        guard let raw = try? Data(contentsOf: file) else { return [] }
        return (try? JSONSerialization.jsonObject(with: raw)) as? [[String: Any]] ?? []
    }

    private static func save() {
        guard let raw = try? JSONSerialization.data(withJSONObject: waiting) else { return }
        try? raw.write(to: file, options: .atomic)
    }
}
