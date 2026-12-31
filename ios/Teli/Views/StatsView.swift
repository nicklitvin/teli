import SwiftUI
import Charts

/// Your galaxy to export, what stands out in your ratings, and charts: the verdict split, the last
/// 30 days and top genres.
struct StatsView: View {
    let rated: [Rating]

    var body: some View {
        let done = rated.filter { $0.review.pending != true }
        if done.isEmpty {
            EmptyState(icon: "chart.bar", title: "No stats yet", message: "Rate a few titles to see your stats.")
        } else {
            let insights = Insights(done)
            VStack(spacing: 14) {
                if SkyData.shared.isReady { GalaxyCard(rated: done, insights: insights) }
                HStack(spacing: 10) {
                    tile("\(done.count)", "rated")
                    tile("\(Int((Double(done.filter(\.review.again).count) / Double(done.count) * 100).rounded()))%", "would rewatch")
                    tile("\(insights.regions.count)/\(SkyData.shared.hoods.count)", "regions visited")
                }
                highlights(insights)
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
                bars("Genres", genres(done))
            }
        }
    }

    private struct GenreRow: Identifiable {
        let name: String
        var counts: [Verdict: Int] = [:]
        var total: Int { counts.values.reduce(0, +) }
        var id: String { name }
    }

    /// The genres you've rated most, split by verdict.
    private func genres(_ done: [Rating]) -> [GenreRow] {
        var rows: [String: GenreRow] = [:]
        for r in done {
            for g in Catalog.shared[r.id]?.genres ?? [] {
                rows[g, default: GenreRow(name: g)].counts[r.verdict, default: 0] += 1
            }
        }
        return Array(rows.values.sorted { a, b in a.total != b.total ? a.total > b.total : a.name < b.name }.prefix(6))
    }

    private struct Highlight: Identifiable {
        let icon: String, label: String, value: String, detail: String
        var id: String { label }
    }

    @ViewBuilder private func highlights(_ x: Insights) -> some View {
        let rows: [Highlight] = [
            x.favorite.map { Highlight(icon: "heart.fill", label: "Favorite genre", value: $0.name, detail: "\($0.part) of \($0.all) good") },
            x.toughest.map { Highlight(icon: "hand.thumbsdown.fill", label: "Hardest to please", value: $0.name, detail: "\($0.part) of \($0.all) bad or unfinished") },
            x.decade.map { Highlight(icon: "clock.fill", label: "Best decade", value: $0.name, detail: "\($0.part) of \($0.all) good") },
            x.director.map { Highlight(icon: "video.fill", label: "Favorite director", value: $0.name, detail: "\($0.part) movies rated good") },
            x.secret.map { Highlight(icon: "sparkles", label: "Least known favorite", value: $0.title, detail: String($0.year)) },
        ].compactMap { $0 }
        if !rows.isEmpty {
            card("Highlights") {
                VStack(spacing: 14) {
                    ForEach(rows) { row in
                        HStack(spacing: 12) {
                            Image(systemName: row.icon)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.accentText)
                                .frame(width: 26)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(row.label).font(.system(size: 12)).foregroundStyle(Theme.text2)
                                Text(row.value).font(.system(size: 16, weight: .bold)).lineLimit(2)
                            }
                            Spacer(minLength: 8)
                            Text(row.detail).font(.system(size: 12)).foregroundStyle(Theme.text2).multilineTextAlignment(.trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 24, weight: .bold))
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))
    }

    private func card<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.text2)
            content()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))
    }

    /// Longest first, each split by verdict in the same colors as above.
    private func bars(_ title: String, _ rows: [GenreRow]) -> some View {
        let most = Double(rows.map(\.total).max() ?? 1)
        return card(title) {
            VStack(spacing: 12) {
                ForEach(rows) { row in
                    HStack(spacing: 12) {
                        Text(row.name).font(.system(size: 14)).lineLimit(1).minimumScaleFactor(0.8)
                            .frame(width: 88, alignment: .leading)
                        GeometryReader { g in
                            HStack(spacing: 0) {
                                ForEach(Verdict.allCases) { v in
                                    Rectangle().fill(Theme.verdict(v))
                                        .frame(width: g.size.width * Double(row.counts[v] ?? 0) / most)
                                }
                            }
                            .clipShape(Capsule())
                        }
                        .frame(height: 8)
                        Text("\(row.total)").font(.system(size: 13, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(Theme.text2)
                            .frame(minWidth: 24, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
