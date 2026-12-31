import SwiftUI

/// Your galaxy as a picture to share: the map as it is in the app, only without the glow, with your
/// ratings on it. Below it, how you rated and a few highlights. Always drawn at `size`.
struct GalaxyPicture: View {
    let rated: [Rating]
    let insights: Insights

    static let size = CGSize(width: 360, height: 540)  // 1080 x 1620 once exported
    private static let top: CGFloat = 74, bottom: CGFloat = 148

    /// Draws it; nil if the map is missing.
    @MainActor static func render(_ rated: [Rating], _ insights: Insights) -> UIImage? {
        guard SkyData.shared.isReady else { return nil }
        let renderer = ImageRenderer(content: GalaxyPicture(rated: rated, insights: insights))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    var body: some View {
        ZStack(alignment: .top) {
            RadialGradient(colors: [Color(hex: 0x0B0D24), Color(hex: 0x04050E)], center: .center, startRadius: 0, endRadius: 340)
            map
            // The map fades out behind the words.
            VStack(spacing: 0) {
                LinearGradient(colors: [Color(hex: 0x04050E), Color(hex: 0x04050E, opacity: 0)], startPoint: .center, endPoint: .bottom)
                    .frame(height: Self.top + 14)
                Spacer(minLength: 0)
                LinearGradient(colors: [Color(hex: 0x04050E, opacity: 0), Color(hex: 0x04050E)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.16))
                    .frame(height: Self.bottom + 14)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("My galaxy").font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                    Spacer()
                    Text("Teli").font(.system(size: 20, weight: .heavy)).foregroundStyle(Theme.glow)
                }
                Text("\(rated.count) movies and shows rated").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text2)
                Spacer()
                verdicts
                if !facts.isEmpty { highlights.padding(.top, 14) }
            }
            .padding(20)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .environment(\.colorScheme, .dark)
    }

    /// One bar split by verdict, with how many of each under it.
    private var verdicts: some View {
        let counts = Verdict.allCases.map { v in (v: v, n: rated.filter { $0.verdict == v }.count) }.filter { $0.n > 0 }
        let gap: CGFloat = 2
        let room = Self.size.width - 40 - gap * CGFloat(max(0, counts.count - 1))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: gap) {
                ForEach(counts, id: \.v) { c in
                    Rectangle().fill(Theme.verdict(c.v)).frame(width: room * CGFloat(c.n) / CGFloat(max(1, rated.count)))
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())
            HStack(spacing: 14) {
                ForEach(counts, id: \.v) { c in
                    HStack(spacing: 5) {
                        Circle().fill(Theme.verdict(c.v)).frame(width: 7, height: 7)
                        Text("\(c.n)").foregroundStyle(.white).monospacedDigit()
                        Text(c.v.label).foregroundStyle(Theme.text2)
                    }
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
        }
    }

    private var facts: [(label: String, value: String)] {
        let all: [(label: String, value: String?)] = [
            ("Favorite genre", insights.favorite?.name),
            ("Best decade", insights.decade?.name),
            ("Favorite director", insights.director?.name),
            ("Least known favorite", insights.secret?.title),
        ]
        return all.compactMap { f in f.value.map { (label: f.label, value: $0) } }
    }

    /// Two columns of label and value, a thin line above each row.
    private var highlights: some View {
        let rows = stride(from: 0, to: facts.count, by: 2).map { Array(facts[$0..<min($0 + 2, facts.count)]) }
        return VStack(spacing: 7) {
            ForEach(rows.indices, id: \.self) { r in
                Rectangle().fill(Color.white.opacity(0.12)).frame(height: 0.5)
                HStack(alignment: .top, spacing: 16) {
                    ForEach(rows[r], id: \.label) { f in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(f.label).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.text2)
                            Text(f.value).font(.system(size: 13.5, weight: .bold)).foregroundStyle(.white).minimumScaleFactor(0.75)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private var map: some View {
        let sky = SkyData.shared
        let stars: [(i: Int, v: Verdict)] = rated.compactMap { r in
            Catalog.shared.order(of: r.id).flatMap { $0 < sky.count ? (i: $0, v: r.verdict) : nil }
        }
        let links = GalaxyView.constellations(stars.map(\.i), sky: sky)
        let shown = insights.regions.prefix(6)
        let many = stars.count > 60
        return Canvas { ctx, size in
            // Only the genres you've rated most are named: they count as already showing on a moving map.
            let targets = GalaxyView.Targets()
            for id in shown { targets.shownHoods[id] = .distantPast }
            let e = sky.extent
            let room = size.height - Self.top - Self.bottom
            let fit = min(size.width / e.width, room / e.height)
            let off = (Self.top - Self.bottom) / 2 / fit
            GalaxyView.draw(ctx: &ctx, size: size, cam: GalaxyView.Camera(x: e.midX, y: e.midY - off, s: fit, fit: fit), sky: sky,
                            byHood: GalaxyView.byHood(sky), rated: stars, watch: [], links: links, only: nil, highlight: nil,
                            picked: [], selected: nil, top: Self.top, bottom: Self.bottom, pins: [], hop: nil,
                            targets: targets, now: Date(), still: false, flat: true, starSize: many ? 0.85 : 1.15)
        }
    }
}

/// The picture on the stats page, with a button to send or save it.
struct GalaxyCard: View {
    let rated: [Rating]
    let insights: Insights
    @State private var picture: UIImage?

    var body: some View {
        VStack(spacing: 12) {
            Group {
                if let picture {
                    Image(uiImage: picture).resizable().scaledToFit()
                        .accessibilityLabel("Your galaxy, with \(rated.count) titles lit up")
                } else {
                    Color(hex: 0x04050E).aspectRatio(GalaxyPicture.size, contentMode: .fit)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.border))
            if let picture {
                let image = Image(uiImage: picture)
                ShareLink(item: image, preview: SharePreview("My galaxy", image: image)) {
                    Label("Export galaxy", systemImage: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.onGlow)
                        .frame(maxWidth: .infinity).frame(height: 50)
                        .background(Capsule().fill(Theme.glow))
                }
                .buttonStyle(.plain)
                .simultaneousGesture(TapGesture().onEnded { Track.log("galaxy_export") })
            }
        }
        .task { picture = GalaxyPicture.render(rated, insights) }
    }
}
