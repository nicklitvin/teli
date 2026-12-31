import Foundation

/// What stands out in your ratings, for the stats page and the picture of your galaxy.
struct Insights {
    struct Share { let name: String; let part: Int; let all: Int }

    /// A short label for how you rate ("Easy to please", "Sci-Fi loyalist"), and what earned it.
    private(set) var type = Share(name: "All-rounder", part: 0, all: 1)
    private(set) var typeReason = "A bit of everything"

    /// Loved most often, of the genres you've rated a few from.
    private(set) var favorite: Share?
    /// Bad or unfinished most often.
    private(set) var toughest: Share?
    private(set) var decade: Share?
    /// The director of the most movies you rated good.
    private(set) var director: Share?
    /// Regions of the map holding something you've rated, the ones with the most first.
    private(set) var regions: [Int] = []

    init(_ rated: [Rating], catalog: Catalog = .shared, sky: SkyData = .shared) {
        let known: [(t: Title, v: Verdict)] = rated.compactMap { r in catalog[r.id].map { (t: $0, v: r.verdict) } }
        let good = { (v: Verdict) -> Bool in v == .good }
        let poor = { (v: Verdict) -> Bool in v == .bad || v == .dnf }

        favorite = Self.standout(known, by: { $0.genres }, where: good, atLeast: 2)
        let loved = favorite?.name
        toughest = Self.standout(known, by: { $0.genres.filter { $0 != loved } }, where: poor, atLeast: 2)
        decade = Self.standout(known, by: { [$0.decade] }, where: good, atLeast: 2)

        let films = known.filter { $0.t.type == .movie && !$0.t.creator.isEmpty }
        director = Dictionary(grouping: films) { $0.t.creator }
            .map { name, xs in Share(name: name, part: xs.filter { good($0.v) }.count, all: xs.count) }
            .filter { $0.part >= 2 }
            .max { a, b in a.part != b.part ? a.part < b.part : a.name > b.name }

        var visits: [Int: Int] = [:]
        for r in rated {
            if let i = catalog.order(of: r.id), i < sky.hoodOf.count { visits[sky.hoodOf[i], default: 0] += 1 }
        }
        regions = visits.sorted { a, b in a.value != b.value ? a.value > b.value : a.key < b.key }.map(\.key)
        setType(rated, known, regionCount: sky.hoods.count)
    }

    /// The trait that stands out most: the one furthest past what counts as a lot of it.
    private mutating func setType(_ rated: [Rating], _ known: [(t: Title, v: Verdict)], regionCount: Int) {
        let n = rated.count
        type = Share(name: "All-rounder", part: regions.count, all: max(1, regionCount))
        guard n >= 5 else {
            type = Share(name: "Just starting out", part: n, all: 5)
            typeReason = "\(5 - n) more to find your type"
            return
        }
        func count(_ match: (Rating) -> Bool) -> Int { rated.filter(match).count }
        let good = count { $0.verdict == .good }, unfinished = count { $0.verdict == .dnf }
        let poor = count { $0.verdict == .bad } + unfinished
        let again = count { $0.review.again }
        let shows = count { $0.type != .movie }
        let old = known.filter { $0.t.year < 1990 }.count
        var traits: [(name: String, part: Int, all: Int, lot: Double, reason: String)] = [
            ("Easy to please", good, n, 0.8, "\(good) of \(n) good"),
            ("Tough critic", poor, n, 0.35, "\(poor) of \(n) bad or unfinished"),
            ("Quick to quit", unfinished, n, 0.2, "\(unfinished) of \(n) unfinished"),
            ("Rewatcher", again, n, 0.55, "Would rewatch \(again) of \(n)"),
            ("Old soul", old, n, 0.35, "\(old) of \(n) from before 1990"),
            ("Binge watcher", shows, n, 0.7, "\(shows) of \(n) are shows"),
            ("Movie buff", n - shows, n, 0.9, "\(n - shows) of \(n) are movies"),
            ("Explorer", regions.count, max(1, regionCount), 0.65, "\(regions.count) of \(regionCount) regions visited"),
        ]
        let genres = Dictionary(grouping: known.flatMap { Set($0.t.genres) }, by: { $0 }).mapValues(\.count)
        if let g = genres.max(by: { a, b in a.value != b.value ? a.value < b.value : a.key > b.key }) {
            traits.append(("\(g.key) loyalist", g.value, n, 0.5, "\(g.value) of \(n) are \(g.key)"))
        }
        func score(_ t: (name: String, part: Int, all: Int, lot: Double, reason: String)) -> Double {
            Double(t.part) / Double(t.all) / t.lot
        }
        if let top = traits.max(by: { score($0) < score($1) }), score(top) >= 1 {
            type = Share(name: top.name, part: top.part, all: top.all)
            typeReason = top.reason
        }
    }

    /// The group with the highest share of matching ratings. Small groups count for less, so three
    /// out of three doesn't beat thirty out of thirty-one.
    private static func standout(_ known: [(t: Title, v: Verdict)], by keys: (Title) -> [String],
                                 where match: (Verdict) -> Bool, atLeast least: Int) -> Share? {
        var all: [String: Int] = [:]
        var part: [String: Int] = [:]
        for (t, v) in known {
            for k in Set(keys(t)) {
                all[k, default: 0] += 1
                if match(v) { part[k, default: 0] += 1 }
            }
        }
        func score(_ s: Share) -> Double { Double(s.part) / Double(s.all + 3) }
        return part.map { Share(name: $0.key, part: $0.value, all: all[$0.key] ?? $0.value) }
            .filter { $0.part >= least && $0.all >= 3 }
            .max { a, b in
                let (x, y) = (score(a), score(b))
                return x != y ? x < y : a.name > b.name
            }
    }
}
