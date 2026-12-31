import SwiftUI

/// Your galaxy to export, and what stands out in your ratings.
struct StatsView: View {
    let rated: [Rating]

    var body: some View {
        let done = rated.filter { $0.review.pending != true }
        if done.isEmpty {
            EmptyState(icon: "chart.bar", title: "No stats yet", message: "Rate a few titles to see your stats.")
        } else {
            let insights = Insights(done)
            VStack(spacing: 10) {
                if SkyData.shared.isReady { GalaxyCard(rated: done, insights: insights) }
                HStack(spacing: 10) {
                    tile("\(done.count)", "rated")
                    tile("\(Int((Double(done.filter(\.review.again).count) / Double(done.count) * 100).rounded()))%", "would rewatch")
                    tile("\(insights.regions.count)/\(SkyData.shared.hoods.count)", "regions visited")
                }
                highlights(insights)
            }
        }
    }

    private struct Highlight: Identifiable {
        let icon: String, label: String, detail: String, share: Insights.Share
        var color: Color = Theme.verdict(.good)
        var id: String { label }
    }

    /// Two tiles to a row; with an odd number, the first gets a row of its own.
    @ViewBuilder private func highlights(_ x: Insights) -> some View {
        let all: [Highlight] = [
            x.favorite.map { Highlight(icon: "heart.fill", label: "Favorite genre", detail: "\($0.part) of \($0.all) good", share: $0) },
            x.toughest.map { Highlight(icon: "hand.thumbsdown.fill", label: "Hardest to please", detail: "\($0.part) of \($0.all) bad or unfinished", share: $0, color: Theme.verdict(.bad)) },
            x.decade.map { Highlight(icon: "clock.fill", label: "Best decade", detail: "\($0.part) of \($0.all) good", share: $0) },
            x.director.map { Highlight(icon: "video.fill", label: "Favorite director", detail: "\($0.part) of \($0.all) good", share: $0) },
            x.network.map { Highlight(icon: "tv.fill", label: "Favorite network", detail: "\($0.part) of \($0.all) good", share: $0) },
        ].compactMap { $0 }
        let first = all.count % 2
        VStack(spacing: 10) {
            if first == 1 { highlight(all[0], wide: true) }
            ForEach(Array(stride(from: first, to: all.count, by: 2)), id: \.self) { i in
                HStack(spacing: 10) {
                    highlight(all[i])
                    highlight(all[i + 1])
                }
                .fixedSize(horizontal: false, vertical: true)  // both as tall as the taller one
            }
        }
    }

    private func highlight(_ h: Highlight, wide: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: h.icon).font(.system(size: 11, weight: .bold)).foregroundStyle(h.color).accessibilityHidden(true)
                Text(h.label).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.text2).lineLimit(1).minimumScaleFactor(0.8)
            }
            Text(h.share.name)
                .font(.system(size: wide ? 30 : 20, weight: .bold))
                .lineLimit(2).minimumScaleFactor(0.8)
                .padding(.top, 6)
            Spacer(minLength: 14)
            // How much of it that was.
            Capsule().fill(Color.white.opacity(0.09))
                .overlay {
                    GeometryReader { g in
                        Capsule().fill(h.color).frame(width: g.size.width * CGFloat(h.share.part) / CGFloat(max(1, h.share.all)))
                    }
                }
                .frame(height: 5)
                .accessibilityHidden(true)
            Text(h.detail).font(.system(size: 12)).foregroundStyle(Theme.text2).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 7)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.border))
        .accessibilityElement(children: .combine)
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 24, weight: .bold))
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.border))
    }
}
