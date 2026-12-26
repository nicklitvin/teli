import SwiftUI
import Charts

/// Charts of what you've rated: counts, the verdict split, the last 30 days and top genres.
struct StatsView: View {
    let rated: [Rating]

    var body: some View {
        let done = rated.filter { $0.review.pending != true }
        if done.isEmpty {
            EmptyState(icon: "chart.bar", title: "No stats yet", message: "Rate a few titles to see your stats.")
                .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))
        } else {
            VStack(spacing: 14) {
                let month = Date().addingTimeInterval(-30 * 86400)
                HStack(spacing: 10) {
                    tile("\(done.count)", "rated")
                    tile("\(done.filter { $0.review.date > month }.count)", "last 30 days")
                    tile("\(Int((Double(done.filter(\.review.again).count) / Double(done.count) * 100).rounded()))%", "would rewatch")
                }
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

    /// Plain bars, longest first, with nothing behind them.
    private func bars(_ title: String, _ rows: [(String, Int)]) -> some View {
        let most = Double(rows.map(\.1).max() ?? 1)
        return card(title) {
            VStack(spacing: 12) {
                ForEach(rows, id: \.0) { name, n in
                    HStack(spacing: 12) {
                        Text(name).font(.system(size: 14)).lineLimit(1).minimumScaleFactor(0.8)
                            .frame(width: 88, alignment: .leading)
                        GeometryReader { g in
                            Capsule().fill(Theme.accent.gradient)
                                .frame(width: max(8, g.size.width * Double(n) / most))
                        }
                        .frame(height: 8)
                        Text("\(n)").font(.system(size: 13, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(Theme.text2)
                            .frame(minWidth: 24, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
