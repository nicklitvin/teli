import SwiftUI

/// Your galaxy as a picture to share: every title faint in the background, your ratings lit up as
/// constellations, and the names of the regions you've been to. Always drawn at `size`.
struct GalaxyPicture: View {
    let rated: [Rating]
    let insights: Insights

    static let size = CGSize(width: 360, height: 450)  // 1080 x 1350 once exported
    private static let top: CGFloat = 84, bottom: CGFloat = 78

    /// Draws it; nil if the map is missing.
    @MainActor static func render(_ rated: [Rating], _ insights: Insights) -> UIImage? {
        guard SkyData.shared.isReady else { return nil }
        let renderer = ImageRenderer(content: GalaxyPicture(rated: rated, insights: insights))
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(hex: 0x12153A), Color(hex: 0x04050E)], center: .center, startRadius: 0, endRadius: 300)
            map
            VStack(alignment: .leading, spacing: 2) {
                Text("My galaxy").font(.system(size: 28, weight: .bold)).foregroundStyle(.white)
                Text("\(rated.count) movies and shows rated").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text2)
                Spacer()
                HStack(alignment: .bottom, spacing: 18) {
                    ForEach(facts, id: \.0) { label, value in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text2)
                            Text(value).font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                        }
                        .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text("Teli").font(.system(size: 20, weight: .heavy)).foregroundStyle(Theme.glow)
                }
            }
            .padding(20)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .dark)
    }

    private var facts: [(String, String)] {
        [("Favorite genre", insights.favorite?.name), ("Best decade", insights.decade?.name)]
            .compactMap { label, value in value.map { (label, $0) } }
    }

    private var map: some View {
        let sky = SkyData.shared
        let stars: [(i: Int, v: Verdict)] = rated.compactMap { r in
            Catalog.shared.order(of: r.id).flatMap { $0 < sky.count ? (i: $0, v: r.verdict) : nil }
        }
        let links = GalaxyView.constellations(stars.map(\.i), sky: sky)
        // Only the regions you've been to are named: they count as already showing on a moving map.
        let targets = GalaxyView.Targets()
        for id in insights.regions { targets.shownHoods[id] = .distantPast }
        // Everything else steps back, so your stars are what you see.
        let yours = Set(stars.map(\.i))
        let names = Set(sky.hoods.filter { insights.regions.contains($0.id) }.map(\.label))
        return Canvas { ctx, size in
            let e = sky.extent
            let room = size.height - Self.top - Self.bottom
            let fit = min(size.width / e.width, room / e.height)
            let off = (Self.top - Self.bottom) / 2 / fit
            GalaxyView.draw(ctx: &ctx, size: size, cam: GalaxyView.Camera(x: e.midX, y: e.midY - off, s: fit, fit: fit), sky: sky,
                            byHood: GalaxyView.byHood(sky), rated: stars, watch: [], links: links, only: nil, highlight: yours,
                            picked: names, selected: nil, top: Self.top, bottom: Self.bottom, pins: [], hop: nil,
                            targets: targets, now: Date(), still: false, dimmed: 0.2, starSize: 1.7)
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
