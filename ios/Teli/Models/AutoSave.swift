import Foundation

/// Keeps one backup file up to date by itself, in Teli's folder in the Files app (On My iPhone > Teli),
/// each save replacing the one before. Also finds backups in that folder, so Teli can offer to import them.
enum AutoSave {
    static let fileName = "Teli auto-save.json"

    /// A backup in Teli's folder that isn't what you already have.
    struct Found: Identifiable {
        let name: String
        let saved: Date
        let data: AppData
        fileprivate let mark: String
        var id: String { mark }

        /// "28 ratings and 5 watchlist titles, saved Dec 27, 2026"
        var summary: String {
            let r = data.reviews.count, w = data.watchlist.count
            return "\(r) rating\(r == 1 ? "" : "s") and \(w) watchlist title\(w == 1 ? "" : "s"), saved \(saved.formatted(date: .abbreviated, time: .omitted))"
        }
    }

    private static let onKey = "teli.autosave"
    /// Which file Teli wrote last, and which one you've already been asked about: a name and when it was changed.
    private static let mineKey = "teli.autosave.mine"
    private static let answeredKey = "teli.autosave.answered"
    /// One save at a time, in order.
    private static let line = DispatchQueue(label: "teli.autosave", qos: .utility)

    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: onKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: onKey) }
    }

    private static var folder: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    private static var file: URL { folder.appendingPathComponent(fileName) }

    // MARK: Saving

    /// Replaces the last auto-save. Never with nothing: after a reset, or if your data went missing, the
    /// file is how you get it back.
    static func save(_ data: AppData) {
        guard isOn, !data.reviews.isEmpty || !data.watchlist.isEmpty else { return }
        line.async {
            guard !isSomeoneElses else { return }
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            guard let raw = try? enc.encode(data), (try? raw.write(to: file, options: .atomic)) != nil else { return }
            UserDefaults.standard.set(mark(file), forKey: mineKey)
        }
    }

    /// A backup put there from outside (from an old phone, say) that you haven't been asked about: not to be saved over yet.
    private static var isSomeoneElses: Bool {
        guard let now = mark(file), now != UserDefaults.standard.string(forKey: mineKey),
              now != UserDefaults.standard.string(forKey: answeredKey), let raw = try? Data(contentsOf: file) else { return false }
        return (try? JSONSerialization.jsonObject(with: raw) as? [String: Any])?["reviews"] != nil
    }

    // MARK: Finding

    /// The newest backup in the folder that differs from `current`.
    static func newest(besides current: AppData) -> Found? { backups(besides: current).first }

    /// One worth bringing up without being asked: put there from outside, or Teli's own when you have
    /// nothing. Each only comes up once.
    static func offer(current: AppData) -> Found? {
        let mine = UserDefaults.standard.string(forKey: mineKey), answered = UserDefaults.standard.string(forKey: answeredKey)
        let empty = current.reviews.isEmpty && current.watchlist.isEmpty
        return backups(besides: current).first { $0.mark != answered && (empty || $0.mark != mine) }
    }

    /// You were asked about it, whatever you said.
    static func answered(_ found: Found) { UserDefaults.standard.set(found.mark, forKey: answeredKey) }

    /// Everything was erased on purpose, so the auto-save shouldn't come up by itself. Import backup still offers it.
    static func wasReset() {
        line.sync { UserDefaults.standard.set(mark(file), forKey: answeredKey) }
    }

    private static func backups(besides current: AppData) -> [Found] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.filter { $0.pathExtension.lowercased() == "json" }.compactMap { url -> Found? in
            guard let mark = mark(url), let saved = changed(url), let raw = try? Data(contentsOf: url),
                  let data = try? Store.parseBackup(raw) else { return nil }
            if data == current {
                // Same as what you have (after moving to a new iPhone, its date may differ): fine to save over.
                if url.lastPathComponent == fileName { UserDefaults.standard.set(mark, forKey: mineKey) }
                return nil
            }
            return Found(name: url.lastPathComponent, saved: saved, data: data, mark: mark)
        }
        .sorted { $0.saved > $1.saved }
    }

    private static func changed(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private static func mark(_ url: URL) -> String? {
        changed(url).map { "\(url.lastPathComponent)|\($0.timeIntervalSince1970)" }
    }
}
