import Foundation

/// What stands out in your ratings, for the stats page and the picture of your galaxy.
struct Insights {
    struct Share { let name: String; let part: Int; let all: Int }

    /// Loved most often, of the genres you've rated a few from.
    private(set) var favorite: Share?
    /// Bad or unfinished most often.
    private(set) var toughest: Share?
    private(set) var decade: Share?
    /// The director of the most movies you rated good.
    private(set) var director: Share?
    /// The least known title you rated good.
    private(set) var secret: Title?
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
        let byDirector = Dictionary(grouping: films) { $0.t.creator }
        director = byDirector.map { name, xs in Share(name: name, part: xs.filter { good($0.v) }.count, all: xs.count) }
            .filter { $0.part >= 2 }
            .max { a, b in a.part != b.part ? a.part < b.part : a.name > b.name }

        // The catalog is in order of popularity; ones you added by hand come after it.
        var last = -1
        for (t, v) in known where good(v) && !t.isCustom {
            if let i = catalog.order(of: t.id), i > last { last = i; secret = t }
        }
        var visits: [Int: Int] = [:]
        for r in rated {
            if let i = catalog.order(of: r.id), i < sky.hoodOf.count { visits[sky.hoodOf[i], default: 0] += 1 }
        }
        regions = visits.sorted { a, b in a.value != b.value ? a.value > b.value : a.key < b.key }.map(\.key)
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
