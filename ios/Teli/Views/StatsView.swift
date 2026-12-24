import SwiftUI
import Charts

/// Charts of what you've rated: counts, the verdict split, the last 30 days, top genres, and the watchlist.
struct StatsView: View {
    let rated: [Rating]
    /// When each title still on your watchlist was saved (0 if from before that was kept).
    let saved: [Double]
    let noun: String
    @Environment(Store.self) private var store

    var body: some View {
        let done = rated.filter { $0.review.pending != true }
        if done.isEmpty && saved.isEmpty {
            EmptyState(icon: "chart.bar", title: "No stats yet", message: "Rate a few \(noun) to see your stats.")
        } else {
            VStack(spacing: 14) {
                let month = Date().addingTimeInterval(-30 * 86400)
                HStack(spacing: 10) {
                    tile("\(done.count)", "rated")
                    tile("\(done.filter { $0.review.date > month }.count)", "last 30 days")
                    tile(done.isEmpty ? "–" : "\(Int((Double(done.filter(\.review.again).count) / Double(done.count) * 100).rounded()))%", "would rewatch")
                }
                if !done.isEmpty {
                    card("Verdicts") {
                        Chart(Verdict.allCases) { v in
                            SectorMark(angle: .value("Count", done.filter { $0.verdict == v }.count), innerRadius: .ratio(0.62), angularInset: 2)
                                .foregroundStyle(Theme.verdict(v))
                                .annotation(position: .overlay) {
                                    let n = done.filter { $0.verdict == v }.count
                                    if n > 0 { Text("\(n)").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.onGlow) }
                                }
                        }
                        .frame(height: 170)
                    }
                    card("Last 30 days") {
                        let cal = Calendar.current
                        let days = (0..<30).map { cal.startOfDay(for: Date().addingTimeInterval(-Double(29 - $0) * 86400)) }
                        Chart {
                            ForEach(days, id: \.self) { d in
                                ForEach(Verdict.allCases) { v in
                                    BarMark(x: .value("Day", d, unit: .day),
                                            y: .value("Rated", done.filter { cal.isDate($0.review.date, inSameDayAs: d) && $0.verdict == v }.count))
                                        .foregroundStyle(Theme.verdict(v))
                                }
                            }
                        }
                        .chartYAxis(.hidden)
                        .frame(height: 120)
                    }
                    bars("Genres", counts(done.flatMap { Catalog.shared[$0.id]?.genres ?? [] }))
                }
                watchlist(done: rated)
            }
        }
    }

    private func counts(_ keys: [String]) -> [(String, Int)] {
        Array(Dictionary(keys.map { ($0, 1) }, uniquingKeysWith: +).sorted { $0.value > $1.value }.prefix(6).map { ($0.key, $0.value) })
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 24, weight: .bold))
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
    }

    private func card<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.text2)
            content()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
    }

    private struct Row: Identifiable {
        let id: String
        let n: Int
    }

    private func bars(_ title: String, _ rows: [(String, Int)]) -> some View {
        card(title) {
            Chart(rows.map { Row(id: $0.0, n: $0.1) }) { row in
                BarMark(x: .value("Count", row.n), y: .value(title, row.id))
                    .foregroundStyle(Theme.accent.gradient)
                    .annotation(position: .trailing) { Text("\(row.n)").font(.system(size: 11)).foregroundStyle(Theme.text2) }
            }
            .chartXAxis(.hidden)
            .frame(height: CGFloat(rows.count) * 30)
        }
    }

    /// How much you save and go on to watch: rating something from your watchlist counts as watching it.
    private func watchlist(done: [Rating]) -> some View {
        let watched = done.filter { $0.review.fromList != nil }
        let total = watched.count + saved.count
        let month = Date().ms - 30 * 86400 * 1000
        let gaps = watched.compactMap { r -> Double? in
            guard let from = r.review.fromList, from > 0 else { return nil }
            return max(0, (r.review.at - from) / 86400000)
        }
        return card("Watchlist") {
            if total == 0 {
                Text("Save something to watch and see how much of it you get to.").font(.system(size: 13)).foregroundStyle(Theme.text2)
            } else {
                let share = Double(watched.count) / Double(total)
                VStack(alignment: .leading, spacing: 10) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule().fill(Theme.glow).frame(width: max(8, g.size.width * share))
                        }
                    }
                    .frame(height: 12)
                    Text("\(Int((share * 100).rounded()))% of what you saved, watched").font(.system(size: 13, weight: .semibold))
                    HStack {
                        mini("\(total)", "saved")
                        mini("\(watched.count)", "watched")
                        mini("\(saved.count)", "waiting")
                        mini(gaps.isEmpty ? "–" : "\(Int((gaps.reduce(0, +) / Double(gaps.count)).rounded()))d", "to watch")
                    }
                    Text("Last 30 days: +\(saved.filter { $0 > month }.count + watched.filter { ($0.review.fromList ?? 0) > month }.count) saved · \(watched.filter { $0.review.at > month }.count) watched")
                        .font(.system(size: 12)).foregroundStyle(Theme.text3)
                }
            }
        }
    }

    private func mini(_ v: String, _ l: String) -> some View {
        VStack(spacing: 1) {
            Text(v).font(.system(size: 16, weight: .bold))
            Text(l).font(.system(size: 11)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity)
    }
}
