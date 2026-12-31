import SwiftUI
import UIKit

/// Small posters for names on the map, loaded as they're first needed. `version` changes as each
/// arrives, so the map (which reads it) draws again.
@Observable
final class Thumbs {
    static let shared = Thumbs()
    private(set) var version = 0
    @ObservationIgnored private var images: [String: UIImage] = [:]
    @ObservationIgnored private var asked = Set<String>()

    func image(for t: Title) -> UIImage? {
        if let img = images[t.id] { return img }
        guard let ref = t.image, !asked.contains(t.id), let url = Catalog.imageURL(ref, px: 120) else { return nil }
        asked.insert(t.id)
        Task {
            guard let loaded = try? await URLSession.shared.data(from: url), let img = UIImage(data: loaded.0) else { return }
            await MainActor.run {
                self.images[t.id] = img
                self.version += 1
            }
        }
        return nil
    }
}

/// The galaxy, Teli's home: every title on one map, similar ones together, your ratings lit up as
/// constellations. Your picks sit in a row of cards at the bottom; swipe them and the map flies from
/// one to the next. Under them, one row: search (whose results take the picks' place), filters and
/// zoom. The filters narrow the cards and light up what matches on the map; they also choose between
/// For you, Discover, Watched and Saved. Drag to pan, pinch to
/// zoom. Only things with a name showing can be tapped: a title's name (or its dot) opens it, a
/// genre's name picks it in the filters. Names hold their place while the map moves and new ones fade
/// in once it settles.
struct GalaxyView: View {
    /// What the row of cards holds. One at a time: your picks, picks from new ground, what you've
    /// rated or what you've saved.
    enum Source: String, CaseIterable, Identifiable {
        case forYou = "For you", discover = "Discover", watched = "Watched", saved = "Saved"
        var id: String { rawValue }
        var hint: String {
            switch self {
            case .forYou: "From your ratings"
            case .discover: "New ground"
            case .watched: "What you’ve rated"
            case .saved: "Your watchlist"
            }
        }
        var icon: String {
            switch self {
            case .forYou: "sparkles"
            case .discover: "star.fill"
            case .watched: "checkmark"
            case .saved: "bookmark.fill"
            }
        }
        /// Your own list, rather than picks.
        var own: Bool { self == .watched || self == .saved }
    }
    /// The order of what you've watched or saved.
    enum Sort: String, CaseIterable {
        case new = "Recent", old = "Oldest", best = "Best"
        var icon: String {
            switch self {
            case .new: "clock"
            case .old: "hourglass"
            case .best: "trophy"
            }
        }
    }
    enum Dimension: String, CaseIterable, Identifiable {
        case genres = "Genres", decades = "Decades", themes = "Themes", creators = "Creators"
        var id: String { rawValue }
    }

    /// What the last frame drew a name for, in screen points: all a tap can land on. A class, so the
    /// Canvas can fill it in as it draws without making the view draw again.
    final class Targets {
        var titles: [(i: Int, dot: CGPoint, box: CGRect)] = []
        var hoods: [(id: Int, box: CGRect)] = []
        /// Names showing on the last frame and when each appeared: they keep their place as the map
        /// moves (instead of reshuffling every frame), and new ones fade in.
        var shownTitles: [Int: Date] = [:]
        var shownHoods: [Int: Date] = [:]
    }

    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    /// Dragging or pinching: only names already showing are drawn until the map settles.
    @State private var moving = false
    /// Just settled: keep drawing a moment so new names fade in.
    @State private var settledAt: Date?
    @State private var picks: [Dimension: Set<String>] = [:]
    @State private var lit: Set<Int>?
    @State private var source: Source = .forYou
    @State private var sort: Sort = .new
    /// Among what you've watched: only these verdicts (any if empty), and only ones you'd watch again.
    @State private var verdicts: Set<Verdict> = []
    @State private var again = false
    /// Which kind of picks were last dealt: they wait while you look at what you've watched or saved.
    @State private var dealt: Source = .forYou
    /// A title you tapped on the map that isn't in the row, in a card of its own.
    @State private var focus: Int?
    @State private var showFilters = false
    @State private var cam = Camera()
    @State private var flight: Flight?
    @State private var dragLast: CGSize = .zero
    @State private var pinchLast: CGFloat = 1
    /// How far the zoom control has been dragged so far, while it's being dragged.
    @State private var zoomDrag: CGFloat?
    @State private var zoomTapped = Date.distantPast
    @State private var mapSize: CGSize = .zero
    @State private var targets = Targets()
    /// How much of the bottom of the map the search bar and cards cover.
    @State private var cover: CGFloat = 68
    @State private var query = ""
    @State private var type: MediaType?
    @State private var seed = UInt32.random(in: 0...UInt32.max)
    /// Your recommendations in the order they were dealt, or titles to rate if you haven't rated any.
    @State private var feed: [Rec] = []
    /// The row: your picks, your ratings or search results, whatever the filters leave of them.
    @State private var cards: [Rec] = []
    /// Where each card's title sits on the map.
    @State private var places: [Int?] = []
    /// The card in the middle.
    @State private var at = 0
    /// The cards you've swiped to in this set. They stay where they are, even once you've rated,
    /// saved or hidden them; only the ones you haven't reached yet change.
    @State private var kept: [Rec] = []
    /// The same for your picks, and which card you were on, to come back to after a search.
    @State private var browsed: [Rec] = []
    @State private var browsedTo = 0
    @State private var browsedKey: CardsKey?
    /// The title the map last flew to.
    @State private var landed: Int?
    /// Titles you've swiped past lately, so the next deal leads with something else.
    @AppStorage("teli.seen") private var seenRaw = ""
    /// How far the row of cards is scrolled, in cards.
    @State private var deckAt = 0.0
    @State private var deckID: Int?
    /// The row has an ad after every few cards, so its slots (which `deckID` counts) aren't its cards.
    @State private var withAds = false
    /// The slot in the middle: `at`'s, or the ad's after it.
    @State private var slotAt = 0
    /// Changes with each new set of cards, so the row starts over from its first card.
    @State private var deckKey = 0
    /// The flight to a new set's first card, waiting for a pause in typing.
    @State private var takeoff: Task<Void, Never>?
    /// The hop being swiped through.
    @State private var hop: Hop?
    /// How far the view is off the hop's path, easing to nothing (`s` is in log scale).
    @State private var drift = FlightPath.Stop(x: 0, y: 0, s: 0)
    /// How quickly it eases, in seconds: slower when a swipe starts with the view somewhere else.
    @State private var easing = 0.07
    @State private var swipedAt = Date.distantPast
    /// Until then the row is scrolling by itself, so its movement isn't a swipe.
    @State private var steppingUntil = Date.distantPast
    @State private var adding = false
    @FocusState private var searchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let sky = SkyData.shared
    private let catalog = Catalog.shared
    private let ads = Ads.shared
    @State private var noAds = NoAds.shared

    struct Camera: Equatable { var x = 0.5, y = 0.5, s = 0.0, fit = 0.0 }
    /// Travelling between two titles, `k` of the way: drawn as a trail.
    struct Hop: Equatable { var a: Int; var b: Int; var k: Double }
    struct Flight: Equatable {
        var path: FlightPath
        var fit: Double
        var start: Date
        var duration: Double
        var hop: Hop?

        /// How far along it is, easing off at both ends.
        func progress(_ now: Date) -> Double {
            let k = min(1, max(0, now.timeIntervalSince(start) / duration))
            return k < 0.5 ? 2 * k * k : 1 - pow(-2 * k + 2, 2) / 2
        }
    }

    var body: some View {
        @Bindable var router = router
        return NavigationStack(path: $router.path) {
            stage
                .background(RadialGradient(colors: [Color(hex: 0x0B0D24), Color(hex: 0x04050E)], center: .center, startRadius: 0, endRadius: 600).ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Router.Page.self) { _ in SettingsView() }
                .navigationDestination(for: Stats.self) { _ in StatsPage() }
                .navigationDestination(for: HiddenTitles.self) { _ in HiddenTitlesView() }
                .sheet(isPresented: $showFilters) {
                    filters
                        .presentationDetents([.fraction(0.8), .large])
                        .presentationDragIndicator(.visible)
                        .presentationCornerRadius(32)
                        .presentationBackground { Theme.bg.opacity(0.7).background(.ultraThinMaterial) }
                }
                .sheet(isPresented: $adding) {
                    AddTitleView(initial: query, type: type) { id, added in
                        adding = false
                        Track.log("add_title", ["added": added])
                        if added {
                            router.notify("Added to Teli")
                            refill()
                        }
                        router.open(id)
                    }
                    .presentationBackground(Theme.bg)
                }
        }
    }

    /// The map with the row of cards and the search bar over it, and what keeps the cards current.
    private var stage: some View {
        layers
            .onChange(of: cardsKey) { old, new in
                lit = Self.highlight(picks, type: type, sky: sky, catalog: catalog)
                if old.seed != new.seed { deal() }
                // Clearing a search goes back to the pick you'd got to.
                let back = new == browsedKey
                kept = back ? browsed : []
                startOver(from: back ? browsedTo : 0)
            }
            .task(id: router.greeting) {
                // Not over the guide or what's new: the ad consent form waits until they're closed.
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, !router.greeting, !noAds.owned else { return }
                ads.start()
            }
            .onChange(of: noAds.owned) { _, owned in
                if owned { dropAds() } else { ads.start(); bringInAds() }
            }
            .task(id: typed) {
                // A search counts once you pause: how many titles it found, not what you typed.
                guard !typed.isEmpty else { return }
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
                Track.log("search", ["results": cards.count, "within": source.rawValue, "filters_on": narrowing])
            }
            .onChange(of: showFilters) { _, open in
                Track.log(open ? "filters_open" : "filters_close", ["filters_on": filterCount])
            }
            .onChange(of: ads.isReady) { bringInAds() }
            .onChange(of: store.data.watchlist) { refill() }
            .onChange(of: store.data.dismissed) { deal(); refill() }
            .onChange(of: store.ratedCount) { deal(); refill() }
    }

    /// The map fills the whole screen, under the status bar and home indicator; the cards and the row
    /// under them stay inside the safe area.
    private var layers: some View {
        GeometryReader { geo in
            let inset: EdgeInsets = geo.safeAreaInsets
            let full = CGSize(width: geo.size.width, height: geo.size.height + inset.top + inset.bottom)
            ZStack(alignment: .bottom) {
                if sky.isReady {
                    map(size: full, top: inset.top)
                        .frame(width: full.width, height: full.height)
                        .position(x: full.width / 2, y: full.height / 2 - inset.top)
                } else {
                    Text("The map needs rebuilding: run npm run map.").foregroundStyle(Theme.text2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                dock(size: full, under: inset.bottom)
            }
            .overlay(alignment: .topLeading) { modeTag }
            .onAppear {
                resize(full)
                settle()
                if feed.isEmpty {
                    // The whole galaxy for a moment, then off to your first pick.
                    deal()
                    startOver(from: 0, after: 1000)
                }
            }
            .onChange(of: full) { resize(full) }
        }
    }

    private func resize(_ size: CGSize) {
        mapSize = size
        fitIfNeeded(size)
    }

    /// The cards and the row under them. `under` is what's below: the home indicator or keyboard.
    private func dock(size: CGSize, under: CGFloat) -> some View {
        VStack(spacing: 10) {
            card
            if focus == nil { deck(size: size) }
            searchBar(size: size)
        }
        .padding(.bottom, 6)
        .background(
            GeometryReader { g in
                Color.clear.onChange(of: g.size.height + under, initial: true) { _, h in cover = h }
            }
        )
    }

    /// What the cards and map are showing, top left. A tap opens the filters, where you change it.
    private var modeTag: some View {
        Button {
            searchFocused = false
            showFilters = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: source.icon).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.accentText)
                Text(source.rawValue).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(.regularMaterial))
            .overlay(Capsule().strokeBorder(Theme.border))
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, 16)
        .animation(.snappy, value: source)
        .accessibilityLabel("Mode: \(source.rawValue)")
        .accessibilityHint("Opens the filters")
    }

    private var settingsButton: some View {
        Button {
            searchFocused = false
            router.path.append(Router.Page.settings)
            Track.log("settings_open")
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(Circle().fill(.regularMaterial))
                .overlay(Circle().strokeBorder(Theme.border))
                .contentShape(Circle())
        }
        .accessibilityLabel("Settings")
    }

    // MARK: Data for drawing

    private var ratedIdx: [(i: Int, v: Verdict)] {
        let all: [(i: Int, v: Verdict)] = store.ratings.values.compactMap { r in catalog.order(of: r.id).map { (i: $0, v: r.verdict) } }
        return all.filter { $0.i < sky.count }
    }
    private var watchIdx: [Int] { store.data.watchlist.compactMap { catalog.order(of: $0) }.filter { $0 < sky.count } }

    static func keys(_ dim: Dimension, _ t: Title) -> [String] {
        switch dim {
        case .genres: t.genres
        case .themes: t.tags
        case .decades: [t.decade]
        case .creators: t.creator.isEmpty ? [] : [t.creator]
        }
    }
    private func universe(_ dim: Dimension) -> [String] {
        switch dim {
        case .genres: catalog.genres
        case .themes: catalog.themes
        case .decades: catalog.decades
        case .creators: catalog.creators
        }
    }

    /// Titles matching the filters: any of a section's picks, and every section that has one.
    static func matches(_ t: Title, _ picks: [Dimension: Set<String>], _ type: MediaType?) -> Bool {
        if let type, t.type != type { return false }
        return picks.allSatisfy { entry in entry.value.isEmpty || keys(entry.key, t).contains { entry.value.contains($0) } }
    }
    static func highlight(_ picks: [Dimension: Set<String>], type: MediaType?, sky: SkyData, catalog: Catalog) -> Set<Int>? {
        guard type != nil || picks.contains(where: { !$0.value.isEmpty }) else { return nil }
        return Set((0..<sky.count).filter { matches(catalog.titles[$0], picks, type) })
    }

    private var pickCount: Int { picks.values.reduce(0) { $0 + $1.count } }
    /// What narrows the cards; clearing it leaves what they are (picks, Discover, Watched or Saved) alone.
    private var narrowing: Int { pickCount + (type == nil ? 0 : 1) + verdicts.count + (again ? 1 : 0) }
    private var filterCount: Int { narrowing + (source == .forYou ? 0 : 1) }
    private var filtered: Bool { filterCount > 0 }
    private var watchedOnly: Bool { source == .watched }

    // MARK: Map

    private func currentCam(_ now: Date) -> Camera {
        guard let f = flight else { return cam }
        let v = f.path.at(f.progress(now))
        return Camera(x: v.x, y: v.y, s: v.s, fit: f.fit)
    }

    /// `top` is how much of it the status bar covers.
    private func map(size: CGSize, top: CGFloat) -> some View {
        let all = ratedIdx
        let savedOnly = source == .saved
        let shown = verdicts.isEmpty && !again ? all : all.filter { r in store.data.reviews[catalog.titles[r.i].id].map(passes) ?? true }
        let rated: [(i: Int, v: Verdict)] = savedOnly ? [] : shown
        let watch = watchedOnly ? [] : watchIdx
        // With Watched or Saved, the map holds only those titles.
        let mine: Set<Int>? = watchedOnly ? Set(all.map(\.i)) : savedOnly ? Set(watch) : nil
        let lit = self.lit
        let links = Self.constellations(rated.map(\.i), sky: sky)
        let byHood = Self.byHood(sky)
        let picked = picks[.genres] ?? []
        let selected = selectedTitle
        let bottom = cover
        let pins = Array(places.compactMap { $0 }.prefix(Self.maxResults))
        let swiping = hop
        let targets = self.targets
        let still = !moving && flight == nil
        _ = Thumbs.shared.version  // draw again as posters arrive

        return TimelineView(.animation(paused: flight == nil && settledAt == nil)) { tl in
            let c = currentCam(tl.date)
            // A flight between two results trails like a swipe does.
            let hop: Hop? = flight.map { f in f.hop.map { Hop(a: $0.a, b: $0.b, k: f.progress(tl.date)) } } ?? swiping
            Canvas { ctx, sz in
                Self.draw(ctx: &ctx, size: sz, cam: c, sky: sky, byHood: byHood, rated: rated, watch: watch, links: links, only: mine,
                          highlight: lit, picked: picked, selected: selected,
                          top: top, bottom: bottom, tag: CGRect(x: 0, y: top, width: 140, height: 44),
                          pins: pins, hop: hop, targets: targets, now: tl.date, still: still)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { v in
                    takeoff?.cancel()
                    grab()
                    hop = nil
                    if !moving {
                        moving = true
                        searchFocused = false
                    }
                    let d = CGSize(width: v.translation.width - dragLast.width, height: v.translation.height - dragLast.height)
                    dragLast = v.translation
                    cam.x = clamp01(cam.x - d.width / cam.s)
                    cam.y = clamp01(cam.y - d.height / cam.s)
                }
                .onEnded { _ in
                    dragLast = .zero
                    settle()
                    Track.count(.map_drags)
                }
                .simultaneously(with: MagnifyGesture()
                    .onChanged { v in
                        takeoff?.cancel()
                        grab()
                        hop = nil
                        if !moving { moving = true }
                        let f = v.magnification / pinchLast
                        pinchLast = v.magnification
                        let anchor = CGPoint(x: v.startAnchor.x * size.width, y: v.startAnchor.y * size.height)
                        zoom(at: anchor, by: f, size: size)
                    }
                    .onEnded { _ in
                        pinchLast = 1
                        settle()
                        Track.count(.map_pinches)
                    })
        )
        .simultaneousGesture(SpatialTapGesture().onEnded { v in tap(v.location) })
        .accessibilityLabel("Map of every title, with your ratings as constellations")
    }

    private func clamp01(_ v: Double) -> Double { min(1, max(0, v)) }

    /// The map has stopped: new names may appear, and keep drawing long enough for them to fade in.
    private func settle() {
        moving = false
        let at = Date()
        settledAt = at
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            if settledAt == at { settledAt = nil }
        }
    }

    private var selectedTitle: Int? {
        focus ?? place(at)
    }

    private func zoom(at p: CGPoint, by f: Double, size: CGSize) {
        let wx = cam.x + (p.x - size.width / 2) / cam.s
        let wy = cam.y + (p.y - size.height / 2) / cam.s
        cam.s = min(cam.fit * 140, max(cam.fit * 0.8, cam.s * f))
        cam.x = clamp01(wx - (p.x - size.width / 2) / cam.s)
        cam.y = clamp01(wy - (p.y - size.height / 2) / cam.s)
    }

    /// The middle of the part of the map you can see, above any card.
    private func middle(_ size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2, y: (size.height - cover) / 2)
    }

    /// Zooms by `f` about the middle, gliding there.
    private func stepZoom(_ f: Double, size: CGSize) {
        guard cam.s > 0 else { return }
        let from = currentCam(Date())
        cam = from
        zoom(at: middle(size), by: f, size: size)
        let to = cam
        launch(from: from, to: to, time: 0.32)
    }

    /// Glides back out to the whole map.
    private func flyHome(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let from = currentCam(Date())
        fitAll(size)
        let to = cam
        launch(from: from, to: to)
    }

    /// Zoom without pinching: tap to zoom in (all the way in, a tap goes back out to the whole map),
    /// or slide on it: up or right to zoom in, down or left to zoom out. A double tap
    /// goes straight back out to the whole map.
    private func zoomControl(size: CGSize) -> some View {
        // The sign says what a tap does.
        let out = cam.fit > 0 && cam.s >= cam.fit * 100
        return Image(systemName: out ? "minus.magnifyingglass" : "plus.magnifyingglass")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 48, height: 48)
            .background(Circle().fill(.regularMaterial))
            .overlay(Circle().strokeBorder(zoomDrag == nil ? Theme.border : Theme.accent, lineWidth: zoomDrag == nil ? 1 : 1.5))
            .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if zoomDrag == nil && hypot(v.translation.width, v.translation.height) < 5 { return }
                    grab()
                    hop = nil
                    if !moving { moving = true }
                    // Up and right both zoom in.
                    let slid: CGFloat = v.translation.width - v.translation.height
                    let step: CGFloat = slid - (zoomDrag ?? 0)
                    zoomDrag = slid
                    zoom(at: middle(size), by: exp(Double(step) / 110), size: size)
                }
                .onEnded { _ in
                    if zoomDrag == nil {
                        tapZoom(size)
                    } else {
                        zoomDrag = nil
                        settle()
                        Track.log("zoom", ["how": "slide"])
                    }
                }
        )
        .accessibilityElement()
        .accessibilityLabel("Zoom")
        .accessibilityHint("Swipe up or down to zoom in or out")
        .accessibilityAdjustableAction { d in
            switch d {
            case .increment: stepZoom(1.8, size: size)
            case .decrement: stepZoom(1 / 1.8, size: size)
            @unknown default: break
            }
        }
    }

    /// Zooms in, or back out to everything on a double tap or once there's no further in to go.
    private func tapZoom(_ size: CGSize) {
        let now = Date()
        let twice = now.timeIntervalSince(zoomTapped) < 0.3
        zoomTapped = now
        let out = twice || cam.s >= cam.fit * 100
        Track.log("zoom", ["how": twice ? "double tap" : out ? "tap out" : "tap in"])
        if out { focus = nil; flyHome(size) } else { stepZoom(2, size: size) }
    }

    /// The first layout can come with no size yet; fit the map once it has one, or it stays blank.
    private func fitIfNeeded(_ size: CGSize) {
        if !(cam.s > 0 && cam.fit > 0) { fitAll(size) }
    }

    private func fitAll(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let e = sky.extent
        let fit = min(size.width / (e.width * 1.08), size.height / (e.height * 1.08))
        cam = Camera(x: e.midX, y: e.midY, s: fit, fit: fit)
    }

    /// Starts a flight, taking longer the farther it is.
    private func launch(from: Camera, to: Camera, time: Double? = nil, hop: Hop? = nil) {
        self.hop = nil
        cam = to
        guard !reduceMotion, mapSize.width > 0 else {
            flight = nil
            return settle()
        }
        let path = FlightPath(from: FlightPath.Stop(x: from.x, y: from.y, s: from.s), to: FlightPath.Stop(x: to.x, y: to.y, s: to.s), width: mapSize.width)
        let duration = time ?? min(1.3, max(0.42, path.length * 0.26))
        let f = Flight(path: path, fit: to.fit, start: Date(), duration: duration, hop: hop)
        flight = f
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration + 0.02))
            if flight == f {
                flight = nil
                settle()
            }
        }
    }

    /// Takes hold of the view where it is right now, even mid-flight.
    private func grab() {
        guard flight != nil else { return }
        cam = currentCam(Date())
        flight = nil
    }

    /// The view of a spot, zoomed so `span` of the map fills most of the part above `bottom`.
    private func view(of p: CGPoint, span: Double, size: CGSize, bottom: CGFloat) -> Camera {
        var to = cam
        let room: CGFloat = max(80, size.height - bottom)
        let fill: Double = Double(min(size.width, room)) / span * 0.7
        to.s = min(cam.fit * 40, max(cam.fit * 1.5, fill))
        to.x = p.x
        to.y = p.y + bottom / 2 / to.s
        return to
    }

    /// Flies the view to a spot.
    private func fly(to p: CGPoint, span: Double, size: CGSize, bottom: CGFloat, hop: Hop? = nil) {
        fitIfNeeded(size)
        guard cam.s > 0 else { return }
        launch(from: currentCam(Date()), to: view(of: p, span: span, size: size, bottom: bottom), hop: hop)
    }

    /// The middle and size of a set of titles (ignoring the farthest tenth), for flying to them.
    private func frameOf(_ ids: [Int]) -> (center: CGPoint, span: Double)? {
        guard !ids.isEmpty else { return nil }
        let xs = ids.map { sky.xs[$0] }.sorted()
        let ys = ids.map { sky.ys[$0] }.sorted()
        let lo = Int(Double(ids.count) * 0.05)
        let hi = max(lo, Int((Double(ids.count) * 0.95).rounded(.up)) - 1)
        return (CGPoint(x: xs[ids.count / 2], y: ys[ids.count / 2]), max(xs[hi] - xs[lo], ys[hi] - ys[lo], 0.004))
    }

    /// A tap only lands on something with a name showing: the title whose dot is within reach (the
    /// nearest, if several) or whose name it's on, else the neighbourhood whose name it's on.
    private func tap(_ p: CGPoint) {
        searchFocused = false
        func on(_ r: CGRect) -> Bool { !r.isEmpty && r.insetBy(dx: -6, dy: -6).contains(p) }
        var pick: Int?
        var best = Double.infinity
        for t in targets.titles {
            let d = Double(hypot(t.dot.x - p.x, t.dot.y - p.y))
            let score = d <= 18 ? d : on(t.box) ? 19 : .infinity
            if score < best { best = score; pick = t.i }
        }
        if let pick {
            Track.log("map_tap", ["in_row": places.contains(pick)])
            // A title in the row comes up there; anything else gets its own card.
            if let k = places.firstIndex(of: pick) { return go(to: k) }
            return focus = pick
        }
        if let h = targets.hoods.first(where: { on($0.box) }) { return pickGenre(sky.hoods[h.id].label) }
        focus = nil
    }

    /// Picks just that genre in the filters, or drops it if it's already the one.
    private func pickGenre(_ g: String) {
        let only: Set<String> = [g]
        let on = picks[.genres] != only
        picks[.genres] = on ? only : Set<String>()
        Track.filter("Genres", g, on: on, from: "map")
        query = ""
        focus = nil
    }

    /// Adds or removes a pick.
    private func togglePick(_ d: Dimension, _ k: String) {
        var set = picks[d] ?? []
        if set.contains(k) { set.remove(k) } else { set.insert(k) }
        picks[d] = set
        Track.filter(d.rawValue, k, on: set.contains(k))
    }

    private func clearFilters() {
        picks = [:]
        type = nil
        verdicts = []
        again = false
    }

    /// Your place in your picks is kept while you look at what you've watched or saved.
    private func select(_ s: Source) {
        source = s
        if s != .watched { verdicts = []; again = false }
        if s == .saved && sort == .best { sort = .new }
        guard !s.own, s != dealt else { return }
        dealt = s
        newDeal()
    }

    // MARK: Drawing

    private static var hoodCache: [[Int]]?
    static func byHood(_ sky: SkyData) -> [[Int]] {
        if let c = hoodCache { return c }
        var m = Array(repeating: [Int](), count: sky.hoods.count)
        for i in 0..<sky.count where sky.hoodOf[i] < m.count { m[sky.hoodOf[i]].append(i) }
        hoodCache = m
        return m
    }

    /// Your ratings joined into constellations: a minimum spanning tree, keeping only short links.
    static func constellations(_ ids: [Int], sky: SkyData) -> [(Int, Int)] {
        let n = ids.count
        guard n > 1 else { return [] }
        var inTree = [Bool](repeating: false, count: n)
        var best = [Double](repeating: .infinity, count: n)
        var from = [Int](repeating: -1, count: n)
        var edges: [(Int, Int)] = []
        best[0] = 0
        for _ in 0..<n {
            var u = -1
            for i in 0..<n where !inTree[i] && (u < 0 || best[i] < best[u]) { u = i }
            inTree[u] = true
            if from[u] >= 0 && best[u] <= 0.045 { edges.append((ids[from[u]], ids[u])) }
            for i in 0..<n where !inTree[i] {
                let d = hypot(sky.xs[ids[i]] - sky.xs[ids[u]], sky.ys[ids[i]] - sky.ys[ids[u]])
                if d < best[i] { best[i] = d; from[i] = u }
            }
        }
        return edges
    }

    static func draw(ctx: inout GraphicsContext, size: CGSize, cam c: Camera, sky: SkyData, byHood: [[Int]], rated: [(i: Int, v: Verdict)],
                     watch: [Int], links: [(Int, Int)], only: Set<Int>?, highlight: Set<Int>?,
                     picked: Set<String>, selected: Int?, top: CGFloat, bottom: CGFloat, tag: CGRect = .null, pins: [Int], hop: Hop?, targets: Targets, now: Date, still: Bool,
                     flat: Bool = false, starSize: Double = 1) {
        targets.titles = []
        targets.hoods = []
        let was = (titles: targets.shownTitles, hoods: targets.shownHoods)
        var nowTitles: [Int: Date] = [:]
        var nowHoods: [Int: Date] = [:]
        defer {
            targets.shownTitles = nowTitles
            targets.shownHoods = nowHoods
        }
        /// How far a name has faded in; nil when it's new and the map is still moving.
        func appear(_ memo: [Int: Date], _ id: Int) -> Double? {
            guard let since = memo[id] ?? (still ? now : nil) else { return nil }
            return min(1, now.timeIntervalSince(since) / 0.26)
        }
        guard c.s > 0 else { return }
        func sx(_ x: Double) -> CGFloat { (x - c.x) * c.s + size.width / 2 }
        func sy(_ y: Double) -> CGFloat { (y - c.y) * c.s + size.height / 2 }
        let zoom = c.s / max(c.fit, 1e-9)
        let grow = min(2.2, pow(zoom, 0.35))
        let n = Double(Catalog.shared.titles.count)
        let onScreen = { (x: CGFloat, y: CGFloat, m: CGFloat) in x > -m && y > -m && x < size.width + m && y < size.height + m }
        let faded = { (i: Int) in highlight.map { !$0.contains(i) } ?? false }

        // Nebulae: a soft glow of each neighbourhood's colour, so the sky reads as regions.
        // (`flat`, for the picture to export: no glow anywhere.)
        for h in sky.hoods where !flat {
            for p in h.parts {
                let r = sqrt(Double(p.n)) * 0.0042 * c.s
                let center = CGPoint(x: sx(p.x), y: sy(p.y))
                ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                         with: .radialGradient(Gradient(colors: [h.color.opacity(0.15), h.color.opacity(0)]), center: center, startRadius: 0, endRadius: r))
            }
        }
        // Dots: well-known titles a little bigger, everything a bit bigger as you zoom in. Showing only
        // what you've seen or saved leaves them out (your stars and rings are drawn below).
        if only == nil {
            for (hid, ids) in byHood.enumerated() {
                var dim = Path()
                var bright = Path()
                for i in ids {
                    let x = sx(sky.xs[i]), y = sy(sky.ys[i])
                    guard onScreen(x, y, 4) else { continue }
                    let pop = 1 - Double(i) / n
                    let isLit = highlight?.contains(i) ?? true
                    let r = (0.45 + 1.3 * pop * pop * pop) * grow * (highlight != nil && isLit ? 1.25 : 1)
                    let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                    if !isLit {
                        dim.addRect(rect)
                    } else if r < 1.1 {
                        bright.addRect(rect)
                    } else {
                        bright.addEllipse(in: rect)
                    }
                }
                let color = sky.hoods[hid].color
                if highlight != nil { ctx.fill(dim, with: .color(color.opacity(0.08))) }
                ctx.fill(bright, with: .color(color.opacity(highlight != nil ? 0.95 : 0.55)))
            }
        }

        // Constellations, watchlist rings, then your stars; ones outside the highlight fade back.
        var lines = Path()
        for (a, b) in links {
            lines.move(to: CGPoint(x: sx(sky.xs[a]), y: sy(sky.ys[a])))
            lines.addLine(to: CGPoint(x: sx(sky.xs[b]), y: sy(sky.ys[b])))
        }
        ctx.stroke(lines, with: .color(Color(red: 0.86, green: 0.88, blue: 1).opacity(0.32)), lineWidth: 1)
        for i in watch {
            let x = sx(sky.xs[i]), y = sy(sky.ys[i])
            guard onScreen(x, y, 10) else { continue }
            let r = 3.6 + grow * 0.6
            ctx.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                       with: .color(Color(hex: 0xA79BFF).opacity(faded(i) ? 0.22 : 0.85)), lineWidth: 1.3)
        }
        for (i, v) in rated {
            let x = sx(sky.xs[i]), y = sy(sky.ys[i])
            guard onScreen(x, y, 12) else { continue }
            let big = (v == .good ? 1.25 : v == .ok ? 1 : 0.8) * starSize
            let halo = (5 + grow) * big, core = (1.8 + grow * 0.45) * big
            let color = Theme.verdict(v)
            ctx.opacity = faded(i) ? 0.22 : 1
            if flat {
                // A thin dark edge instead, so it reads over the dots.
                let edge = core + 1.1
                ctx.fill(Path(ellipseIn: CGRect(x: x - edge, y: y - edge, width: edge * 2, height: edge * 2)), with: .color(Color(hex: 0x050610)))
            } else {
                ctx.fill(Path(ellipseIn: CGRect(x: x - halo, y: y - halo, width: halo * 2, height: halo * 2)), with: .color(color.opacity(0.25)))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: x - core, y: y - core, width: core * 2, height: core * 2)), with: .color(color))
            if v == .good {
                let w = 1.1 * big
                ctx.fill(Path(ellipseIn: CGRect(x: x - w, y: y - w, width: w * 2, height: w * 2)), with: .color(.white))
            }
        }
        ctx.opacity = 1
        // Titles in the row of cards, and the trail of the hop between two of them.
        for i in pins {
            let x = sx(sky.xs[i]), y = sy(sky.ys[i])
            guard onScreen(x, y, 12) else { continue }
            let halo = 6 + grow, core = 1.8 + grow * 0.4
            ctx.fill(Path(ellipseIn: CGRect(x: x - halo, y: y - halo, width: halo * 2, height: halo * 2)), with: .color(Theme.accent2.opacity(0.22)))
            ctx.fill(Path(ellipseIn: CGRect(x: x - core, y: y - core, width: core * 2, height: core * 2)), with: .color(Color(hex: 0xD9FFFA)))
        }
        if let hop, hop.a != hop.b {
            let a = CGPoint(x: sx(sky.xs[hop.a]), y: sy(sky.ys[hop.a]))
            let b = CGPoint(x: sx(sky.xs[hop.b]), y: sy(sky.ys[hop.b]))
            // Split up so the Release compiler can type-check it in time.
            let across: CGFloat = b.x - a.x
            let down: CGFloat = b.y - a.y
            let bend = CGPoint(x: a.x + across / 2 + down * 0.14, y: a.y + down / 2 - across * 0.14)
            var trail = Path()
            trail.move(to: a)
            trail.addQuadCurve(to: b, control: bend)
            ctx.opacity = sin(Double.pi * hop.k) * 0.9
            ctx.stroke(trail, with: .linearGradient(Gradient(colors: [Theme.accent, Theme.accent2]), startPoint: a, endPoint: b), lineWidth: 2)
            ctx.opacity = 1
        }
        if let s = selected, s < sky.count {
            let x = sx(sky.xs[s]), y = sy(sky.ys[s]), r = 9 + grow
            ctx.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white), lineWidth: 2)
        }

        // Labels, skipping any that would overlap one already placed, each on a dark pill so it reads
        // over bright patches.
        var boxes: [CGRect] = tag.isNull ? [] : [tag]  // none under the mode tag
        func fits(_ r: CGRect) -> Bool {
            guard r.minX > 4, r.minY > top + 4, r.maxX < size.width - 4, r.maxY < size.height - 4 - bottom,
                  !boxes.contains(where: { $0.intersects(r) }) else { return false }
            boxes.append(r)
            return true
        }
        // The tapped title's name goes first, so nothing covers it; it's drawn last, on top.
        var selectedLabel: (text: GraphicsContext.ResolvedText, rect: CGRect)?
        if let s = selected, s < sky.count {
            let text = ctx.resolve(Text(Catalog.shared.titles[s].title).font(.system(size: 13.5, weight: .semibold)).foregroundColor(.white))
            let ts = text.measure(in: CGSize(width: 400, height: 40))
            let dot = CGPoint(x: sx(sky.xs[s]), y: sy(sky.ys[s]))
            let rect = CGRect(x: dot.x - ts.width / 2 - 9, y: dot.y - 34, width: ts.width + 18, height: 24)
            boxes.append(rect)
            targets.titles.append((i: s, dot: dot, box: rect))
            selectedLabel = (text, rect)
        }
        let hoodAlpha = max(0, min(1, (5 - zoom) / 2.5))
        if hoodAlpha > 0 {
            // Names already showing keep their spot; then the biggest neighbourhoods.
            let order = sky.hoods.sorted { a, b in
                let (sa, sb) = (was.hoods[a.id] != nil, was.hoods[b.id] != nil)
                return sa != sb ? sa : a.n > b.n
            }
            for h in order {
                if !still && was.hoods[h.id] == nil { continue }
                let text = ctx.resolve(Text(h.label).font(.system(size: 12, weight: .semibold)).foregroundColor(.white))
                let ts = text.measure(in: CGSize(width: 400, height: 40))
                let w = ts.width + 30
                let rect = CGRect(x: sx(h.x) - w / 2, y: sy(h.y) - 12, width: w, height: 24)
                guard fits(rect), let k = appear(was.hoods, h.id) else { continue }
                nowHoods[h.id] = was.hoods[h.id] ?? now
                if hoodAlpha * k > 0.4 { targets.hoods.append((id: h.id, box: rect)) }
                ctx.opacity = hoodAlpha * k * (highlight != nil && !picked.contains(h.label) ? 0.6 : 1)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 12), with: .color(Color(hex: 0x050610).opacity(picked.contains(h.label) ? 0.95 : 0.78)))
                if picked.contains(h.label) { ctx.stroke(Path(roundedRect: rect, cornerRadius: 12), with: .color(h.color), lineWidth: 1.5) }
                ctx.fill(Path(ellipseIn: CGRect(x: rect.minX + 8.5, y: rect.midY - 3.5, width: 7, height: 7)), with: .color(h.color))
                ctx.draw(text, at: CGPoint(x: rect.minX + 21, y: rect.midY), anchor: .leading)
                ctx.opacity = 1
            }
        }
        // Zoomed in: titles, your stars first (highlighted ones before the rest), then the best known.
        // Showing only what you've seen or saved, those are named at any zoom.
        let onlyMine = only != nil
        let ringed: [Int] = onlyMine ? watch : []
        if zoom > 3 || (onlyMine && !(rated.isEmpty && ringed.isEmpty)) {
            let titleAlpha = onlyMine ? 1 : min(1, (zoom - 3) / 2)
            let mine = Set(rated.map(\.i) + ringed)
            // Your highlighted stars, your other stars, names already showing, then the best known.
            // Titles in the row of cards come before all of them.
            let results = Set(pins)
            var picks = pins
            picks += rated.map(\.i).filter { !faded($0) && !results.contains($0) }
            picks += rated.map(\.i).filter { faded($0) && !results.contains($0) }
            picks += ringed.filter { !faded($0) && !results.contains($0) }
            picks += ringed.filter { faded($0) && !results.contains($0) }
            var queued = Set(picks)
            for i in was.titles.keys.sorted() where i < sky.count && !queued.contains(i) && !faded(i)
                && only?.contains(i) ?? true {
                picks.append(i)
                queued.insert(i)
            }
            if !onlyMine {
                // Visible dots, best known first (catalog order is popularity order).
                let x0 = c.x - size.width / 2 / c.s, x1 = c.x + size.width / 2 / c.s
                let y0 = c.y - size.height / 2 / c.s, y1 = c.y + size.height / 2 / c.s
                var i = 0
                while i < sky.count && picks.count < 600 {
                    if sky.xs[i] >= x0 && sky.xs[i] <= x1 && sky.ys[i] >= y0 && sky.ys[i] <= y1 && !faded(i) && !queued.contains(i) {
                        picks.append(i)
                    }
                    i += 1
                }
            }
            // Each name has a small poster between it and its dot.
            let thumb = CGSize(width: 22, height: 33)
            let pw = thumb.width + 6
            var placed = 0
            for i in picks where i != selected {
                if placed >= 18 { break }
                if !still && was.titles[i] == nil { continue }
                let t = Catalog.shared.titles[i]
                let label = t.title.count > 26 ? String(t.title.prefix(25)) + "…" : t.title
                let text = ctx.resolve(Text(label).font(.system(size: 12, weight: mine.contains(i) ? .semibold : .medium))
                    .foregroundColor(mine.contains(i) ? .white : Color(hex: 0xD6D4F2)))
                let ts = text.measure(in: CGSize(width: 400, height: 40))
                let x = sx(sky.xs[i]) + 8, y = sy(sky.ys[i])
                let rect = CGRect(x: x - 3, y: y - thumb.height / 2, width: pw + ts.width + 6, height: thumb.height)
                guard fits(rect), let k = appear(was.titles, i) else { continue }
                nowTitles[i] = was.titles[i] ?? now
                if titleAlpha * k > 0.4 { targets.titles.append((i: i, dot: CGPoint(x: x - 8, y: y), box: rect)) }
                ctx.opacity = titleAlpha * k * (mine.contains(i) ? 1 : 0.85) * (faded(i) ? 0.5 : 1)
                let slot = CGRect(x: x, y: y - thumb.height / 2, width: thumb.width, height: thumb.height)
                let shape = Path(roundedRect: slot, cornerRadius: 4)
                // Teli's own art for the title until the poster is here, as on the cards.
                ctx.fill(shape, with: .linearGradient(Gradient(colors: PosterArt.colors(for: t)),
                                                      startPoint: slot.origin, endPoint: CGPoint(x: slot.maxX, y: slot.maxY)))
                if let img = Thumbs.shared.image(for: t), img.size.width > 0, img.size.height > 0 {
                    // Cover the slot: scale the poster to fill it, cropped from the middle.
                    let scale = max(slot.width / img.size.width, slot.height / img.size.height)
                    let drawn = CGSize(width: img.size.width * scale, height: img.size.height * scale)
                    var inner = ctx
                    inner.clip(to: shape)
                    inner.draw(Image(uiImage: img), in: CGRect(x: slot.midX - drawn.width / 2, y: slot.midY - drawn.height / 2,
                                                              width: drawn.width, height: drawn.height))
                }
                ctx.stroke(shape, with: .color(.white.opacity(mine.contains(i) ? 0.85 : 0.22)), lineWidth: 1)
                ctx.draw(text, at: CGPoint(x: x + pw, y: y), anchor: .leading)
                ctx.opacity = 1
                placed += 1
            }
        }
        if let label = selectedLabel {
            ctx.fill(Path(roundedRect: label.rect, cornerRadius: 12), with: .color(Color(hex: 0x050610).opacity(0.88)))
            ctx.draw(label.text, at: CGPoint(x: label.rect.midX, y: label.rect.midY), anchor: .center)
        }
    }

    // MARK: Cards

    /// Everything that decides which cards are in the row, other than your ratings and lists.
    private struct CardsKey: Equatable {
        var query: String
        var type: MediaType?
        var picks: [Dimension: Set<String>]
        var source: Source
        var sort: Sort
        var verdicts: Set<Verdict>
        var again: Bool
        var seed: UInt32
    }
    private var typed: String { query.trimmingCharacters(in: .whitespaces) }
    private var cardsKey: CardsKey {
        CardsKey(query: typed, type: type, picks: picks.filter { !$0.value.isEmpty }, source: source,
                 sort: source.own && typed.isEmpty ? sort : .new, verdicts: verdicts, again: again, seed: seed)
    }
    private static let maxResults = 80
    private static let maxPicks = 300  // far more than anyone swipes through in one go

    /// Where a card's title sits on the map; nil for titles added by hand, which aren't on it.
    private func place(_ k: Int) -> Int? { places.indices.contains(k) ? places[k] : nil }

    /// Deals your picks. The cards you've been through stay as they are; what's ahead steers clear of
    /// titles like ones you've hidden. With nothing rated yet, well-known titles to rate first.
    private func deal() {
        let dismissed = Set(store.data.dismissed)
        guard !store.ratings.isEmpty else {
            var ids = Set<String>()
            let known = catalog.starters + Array(catalog.titles.prefix(60))
            feed = known.filter { !dismissed.contains($0.id) && ids.insert($0.id).inserted }.prefix(40).map { Rec(title: $0, score: 0) }
            return
        }
        let recs = store.recommendations
        let seen = Set(seenRaw.split(separator: "|").map(String.init))
        if dealt == .discover {
            feed = Recommender.shared.discover(ratings: store.ratings, dismissed: dismissed, recs: recs, seed: seed, seen: seen)
        } else {
            let byID = Dictionary(recs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            feed = Recommender.shared.shuffle(recs, seed: seed, seen: seen, avoid: Array(store.data.dismissed.reversed()),
                                              start: browsed.compactMap { byID[$0.id] })
        }
    }

    /// Picks in a new order.
    private func newDeal() {
        browsed = []
        seed = UInt32.random(in: 0...UInt32.max)
    }

    /// Whether a rating gets through the verdict and watch again filters.
    private func passes(_ r: Review) -> Bool {
        (verdicts.isEmpty || verdicts.contains(r.verdict)) && (!again || r.again)
    }

    /// Whether a search result is in the list you're looking at.
    private func belongs(_ t: Title) -> Bool {
        switch source {
        case .watched: store.data.reviews[t.id].map(passes) ?? false
        case .saved: store.isSaved(t.id)
        case .forYou, .discover: true
        }
    }

    private func notesMatching(_ text: String) -> [Title] {
        let q = SearchIndex.normalize(text)
        guard !q.isEmpty else { return [] }
        return store.data.reviews.compactMap { id, r in
            guard let note = r.note, SearchIndex.normalize(note).contains(q) else { return nil }
            return catalog[id]
        }
    }

    /// Good, then ok, then bad, then didn't finish; within each, ones you'd watch again first.
    private static func tier(_ r: Review) -> Int {
        (Verdict.allCases.firstIndex(of: r.verdict) ?? 0) * 2 + (r.again ? 0 : 1)
    }

    private func watchedOrder(_ a: Rating, _ b: Rating) -> Bool {
        if sort == .old { return a.review.at < b.review.at }
        if sort == .best {
            let x = Self.tier(a.review)
            let y = Self.tier(b.review)
            if x != y { return x < y }
        }
        return a.review.at > b.review.at
    }

    /// The row of cards: what you searched for; what you've watched or saved; or your
    /// picks. The filters narrow all of them, and the best known that match follow your picks.
    private func makeCards() -> [Rec] {
        let picks = self.picks
        let type = self.type
        let ratings = store.ratings
        let fits = { (t: Title) -> Bool in Self.matches(t, picks, type) }
        if !typed.isEmpty {
            let found = SearchIndex.shared.search(typed, type: type, limit: narrowing > 0 || source.own ? catalog.titles.count : Self.maxResults)
            // Words in your own notes count too, among what you've watched.
            var have = Set(found.map(\.id))
            let noted: [Title] = watchedOnly ? notesMatching(typed).filter { have.insert($0.id).inserted } : []
            let kept = (found + noted).filter { t in fits(t) && belongs(t) }
            return kept.prefix(Self.maxResults).map { Rec(title: $0, score: 0) }
        }
        if watchedOnly {
            let mine: [Rating] = ratings.values.filter { passes($0.review) }
            return mine.sorted(by: watchedOrder).compactMap { catalog[$0.id] }.filter(fits).map { Rec(title: $0, score: 0) }
        }
        if source == .saved {
            let at = store.data.saved
            let old = sort == .old
            let ids = store.data.watchlist.sorted { a, b in
                let x: Double = at[a] ?? 0
                let y: Double = at[b] ?? 0
                return old ? x < y : x > y
            }
            return ids.compactMap { catalog[$0] }.filter(fits).map { Rec(title: $0, score: 0) }
        }
        let fresh = { (t: Title) -> Bool in ratings[t.id] == nil && !store.isDismissed(t.id) && !store.isSaved(t.id) }
        var out = Array(feed.filter { fresh($0.title) && fits($0.title) }.prefix(Self.maxPicks))
        // Discover stays new ground, however few match.
        if narrowing > 0 && source == .forYou {
            var have = Set(out.map(\.id))
            for t in catalog.titles where out.count < Self.maxPicks {
                if fits(t) && fresh(t) && have.insert(t.id).inserted { out.append(Rec(title: t, score: 0)) }
            }
        }
        return out
    }

    private func setCards() {
        let have = Set(kept.map(\.id))
        cards = kept + makeCards().filter { !have.contains($0.id) }
        places = cards.map { r in catalog.order(of: r.id).flatMap { $0 < sky.count ? $0 : nil } }
    }

    /// A different set of cards: puts one in the middle and, once typing pauses, flies to it.
    private func startOver(from k: Int, after wait: Int = 260) {
        setCards()
        withAds = ads.isReady && !noAds.owned && typed.isEmpty
        deckKey += 1
        focus = nil
        center(k, after: wait)
        deckID = slotAt
    }

    private func slot(_ card: Int) -> Int { withAds ? Ads.slot(of: card) : card }

    /// The first ads loaded: puts them in the row, once it's still, without moving you off your card.
    private func bringInAds() {
        guard ads.isReady, !noAds.owned, !withAds, typed.isEmpty else { return }
        guard !moving else {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                bringInAds()
            }
            return
        }
        withAds = true
        slotAt = slot(at)
        deckKey += 1
        deckID = slotAt
    }

    /// You've removed ads: takes them out of the row, leaving you on your card.
    private func dropAds() {
        guard withAds else { return }
        withAds = false
        slotAt = slot(at)
        deckKey += 1
        deckID = slotAt
    }

    /// The same set, changed by something you rated, saved or hid. You stay on the card you're on.
    private func refill() {
        setCards()
        center(at, after: 0)
    }

    private func center(_ k: Int, after wait: Int) {
        takeoff?.cancel()
        hop = nil
        at = max(0, min(k, cards.count - 1))
        deckAt = Double(at)
        slotAt = slot(at)
        reached()
        guard let i = place(at), i != landed else { return }
        takeoff = Task { @MainActor in
            if wait > 0 { try? await Task.sleep(for: .milliseconds(wait)) }
            guard !Task.isCancelled, focus == nil else { return }
            landed = i
            flyToTitle(i)
        }
    }

    /// Notes how far you've got through the cards.
    private func reached() {
        guard cards.indices.contains(at) else { return }
        kept = Array(cards.prefix(max(kept.count, at + 1)))
        guard typed.isEmpty, !source.own else { return }
        browsed = kept
        browsedTo = at
        browsedKey = cardsKey
        let id = cards[at].id
        var past = seenRaw.split(separator: "|").map(String.init).filter { $0 != id }
        past.append(id)
        seenRaw = past.suffix(60).joined(separator: "|")
    }

    /// The view of a title, in the clear part of the map above the cards.
    private func stop(at i: Int) -> FlightPath.Stop {
        let to = view(of: CGPoint(x: sky.xs[i], y: sky.ys[i]), span: 0.03, size: mapSize, bottom: cover)
        return FlightPath.Stop(x: to.x, y: to.y, s: to.s)
    }

    private func flyToTitle(_ i: Int, from: Int? = nil) {
        guard mapSize != .zero else { return }
        fly(to: CGPoint(x: sky.xs[i], y: sky.ys[i]), span: 0.03, size: mapSize, bottom: cover, hop: from.map { Hop(a: $0, b: i, k: 0) })
    }

    /// Brings a card to the middle and flies to it.
    private func go(to k: Int) {
        guard cards.indices.contains(k) else { return }
        takeoff?.cancel()
        let from = place(at)
        focus = nil
        at = k
        deckAt = Double(k)
        slotAt = slot(k)
        landed = place(k)
        reached()
        // The row scrolls by itself here; the map has its own flight, so it ignores the row.
        steppingUntil = Date().addingTimeInterval(0.7)
        withAnimation(.smooth(duration: 0.45)) { deckID = slotAt }
        if let i = place(k) { flyToTitle(i, from: from) }
    }

    /// The row was swiped to `s` (in slots): put the map as far along the flight between the two
    /// titles as the finger is between their cards.
    private func swiped(to s: Double) {
        guard !cards.isEmpty, focus == nil, Date() > steppingUntil else { return }
        let inRow = min(Double(slot(cards.count)), max(0, s))
        let here = Int(inRow.rounded())
        if here != slotAt {
            slotAt = here
            if withAds && Ads.isAd(here) { Track.count(.ads_seen) }
        }
        // Ads and the last slot aren't titles: the view waits at the one before.
        let p = min(Double(cards.count - 1), withAds ? Ads.card(at: inRow) : inRow)
        guard abs(p - deckAt) > 0.004 else { return }
        deckAt = p
        takeoff?.cancel()
        let k = Int(p)
        let middle = Int(p.rounded())
        if middle != at {
            Track.count(.cards_swiped)
            at = middle
            landed = place(middle)
            reached()
        }
        guard cam.s > 0, mapSize != .zero, let a = place(k) ?? place(k + 1) else { return }
        let b = place(min(k + 1, cards.count - 1)) ?? a
        if reduceMotion {
            if let i = place(at) {
                let to = stop(at: i)
                flight = nil
                cam = Camera(x: to.x, y: to.y, s: to.s, fit: cam.fit)
            }
            return settle()
        }
        let path = FlightPath(from: stop(at: a), to: stop(at: b), width: mapSize.width)
        let to = path.at(p - Double(k))
        let now = Date()
        if hop == nil || flight != nil {
            // Starting from somewhere else (the map was moved, or was mid-flight): ease onto the path.
            grab()
            drift = FlightPath.Stop(x: cam.x - to.x, y: cam.y - to.y, s: log(cam.s / to.s))
            let off: Double = hypot(drift.x, drift.y) * cam.s + abs(drift.s) * 200
            easing = off > 60 ? 0.24 : 0.07
        } else {
            let fade = exp(-now.timeIntervalSince(swipedAt) / easing)
            drift = FlightPath.Stop(x: drift.x * fade, y: drift.y * fade, s: drift.s * fade)
        }
        swipedAt = now
        hop = Hop(a: a, b: b, k: p - Double(k))
        moving = true
        cam = Camera(x: to.x + drift.x, y: to.y + drift.y, s: to.s * exp(drift.s), fit: cam.fit)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(140))
            guard swipedAt == now, flight == nil, hop != nil else { return }
            hop = nil
            let off: Double = hypot(drift.x, drift.y) * cam.s + abs(drift.s) * 200
            if off > 1 {
                // Stopped before it had eased all the way there: finish the trip.
                launch(from: cam, to: Camera(x: to.x, y: to.y, s: to.s, fit: cam.fit), time: 0.35)
            } else {
                settle()
            }
        }
    }

    private func deck(size: CGSize) -> some View {
        let margin: CGFloat = 26
        let width = max(200, size.width - margin * 2)
        let pitch = width + 10
        return ScrollView(.horizontal) {
            LazyHStack(spacing: 10) {
                ForEach(0..<slot(cards.count), id: \.self) { s in
                    slotCard(s)
                        .frame(width: width, height: Self.cardHeight)
                        .opacity(s == slotAt ? 1 : 0.6)
                        .overlay {
                            // The edge of the next card: a tap steps to it.
                            if s != slotAt { Color.clear.contentShape(Rectangle()).onTapGesture { step(to: s) } }
                        }
                }
                endCard
                    .frame(width: width, height: Self.cardHeight)
                    .id(slot(cards.count))
            }
            .scrollTargetLayout()
            .background(
                GeometryReader { g in
                    Color.clear.onChange(of: g.frame(in: .named("deck")).minX) { _, x in
                        swiped(to: Double((margin - x) / pitch))
                    }
                }
            )
        }
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $deckID)
        .scrollIndicators(.hidden)
        .coordinateSpace(.named("deck"))
        .frame(height: Self.cardHeight)
        .id(deckKey)
    }

    /// What's in a slot of the row: a title, or an ad.
    @ViewBuilder private func slotCard(_ s: Int) -> some View {
        if withAds && Ads.isAd(s) {
            let n = Ads.number(s)
            if let ad = ads.ad(n) {
                AdCard(ad: ad)
                    .background(RoundedRectangle(cornerRadius: 18).fill(.regularMaterial))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.border).allowsHitTesting(false))
                    .overlay(alignment: .topLeading) { removeAds }
                    .onAppear { ads.shown(n) }
            }
        } else if let k = card(in: s) {
            titleCard(cards[k])
        }
    }

    /// Beside the ad's "Ad" label, over nothing of Google's: a tap here isn't a tap on the ad.
    private var removeAds: some View {
        Button { Task { if let said = await noAds.buy(from: "ad") { router.notify(said) } } } label: {
            HStack(spacing: 4) {
                Text("Remove ads")
                Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.85))
            .padding(.horizontal, 8).frame(height: 18)
            .background(Capsule().fill(Color.white.opacity(0.14)))
            .frame(height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.leading, 170).padding(.top, 4)
    }

    private func card(in s: Int) -> Int? {
        let k = withAds ? Int(Ads.card(at: Double(s))) : s
        return cards.indices.contains(k) ? k : nil
    }

    private func step(to s: Int) {
        if withAds && Ads.isAd(s) {
            withAnimation(.smooth(duration: 0.45)) { deckID = s }
        } else if let k = card(in: s) {
            go(to: k)
        }
    }

    private static let cardHeight: CGFloat = 134

    /// After the last card: add what you searched for, clear the filters, or deal again.
    @ViewBuilder private var endCard: some View {
        if !typed.isEmpty {
            endButton("\(cards.isEmpty ? "No matches." : "Can’t find it?") Add “\(typed)”", icon: "plus") {
                adding = true
                Track.log("add_title_open")
            }
        } else if cards.isEmpty && narrowing > 0 {
            endButton("Nothing matches. Clear filters", icon: "xmark") {
                clearFilters()
                Track.log("filters_reset", ["from": "last card"])
            }
        } else if source.own {
            endButton("\(cards.isEmpty ? "Nothing \(source.rawValue.lowercased()) yet." : "That’s everything.") Back to For you", icon: "sparkles") {
                select(.forYou)
                Track.filter("Show me", Source.forYou.rawValue, from: "last card")
            }
        } else {
            Text("That’s all for now. Rate a few more to get new picks.")
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
    }

    private func endButton(_ label: String, icon: String, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        return Button(action: action) {
            Label(label, systemImage: icon)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(2)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(shape.fill(.ultraThinMaterial))
                .overlay(shape.strokeBorder(Theme.border, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        }
        .buttonStyle(.plain)
    }

    /// One row, in thumb's reach: search, filters, zoom, settings.
    private func searchBar(size: CGSize) -> some View {
        HStack(spacing: 8) {
            searchField
            filterButton
            // These step aside while you search, to leave room for what you type.
            if query.isEmpty {
                if sky.isReady { zoomControl(size: size) }
                settingsButton
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.text2)
            TextField(source.own ? "Search \(source.rawValue.lowercased())" : "Search", text: $query)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !typed.isEmpty && !cards.isEmpty {
                Text("\(at + 1)/\(cards.count)")
                    .font(.system(size: 12.5, weight: .semibold)).monospacedDigit()
                    .foregroundStyle(Theme.text2)
                    .accessibilityLabel("Result \(at + 1) of \(cards.count)")
            }
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.text2)
                        .frame(width: 30, height: 48).contentShape(Rectangle())
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 16).padding(.trailing, 10)
        .frame(height: 48)
        .background(Capsule().fill(.regularMaterial))
        .overlay(Capsule().strokeBorder(searchFocused ? Theme.accent.opacity(0.7) : Theme.border))
    }

    private var filterButton: some View {
        Button {
            searchFocused = false
            showFilters = true
        } label: {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(filtered ? Theme.accentText : Color.white)
                .frame(width: 48, height: 48)
                .background(Circle().fill(.regularMaterial))
                .overlay(Circle().strokeBorder(filtered ? Theme.accent : Theme.border))
                .overlay(alignment: .topTrailing) {
                    if filtered { countBadge(filterCount).offset(x: 4, y: -4) }
                }
        }
        .accessibilityLabel(filtered ? "Filters, \(filterCount) on" : "Filters")
    }

    private func countBadge(_ n: Int) -> some View {
        Text("\(n)").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.onGlow)
            .padding(.horizontal, 6).frame(minWidth: 20, minHeight: 20)
            .background(Capsule().fill(Theme.glow))
    }

    // MARK: Filters

    /// The filters: a glass sheet with the title and Reset on top, and a button underneath that says
    /// how many titles match as you pick.
    private var filters: some View {
        VStack(spacing: 0) {
            filtersHead
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    sourceSection
                    if source.own { sortSection }
                    if watchedOnly { ratingSection }
                    VStack(alignment: .leading, spacing: 12) {
                        heading("Type")
                        tileRow {
                            tile("All", icon: "square.grid.2x2", on: type == nil) { type = nil; Track.filter("Type", "All") }
                            tile("Movies", icon: "film", on: type == .movie) { type = .movie; Track.filter("Type", "Movies") }
                            tile("Shows", icon: "tv", on: type == .tv) { type = .tv; Track.filter("Type", "Shows") }
                        }
                        .padding(.horizontal, 20)
                    }
                    pillSection(.genres, rows: 2)
                    pillSection(.decades, rows: 1)
                    pillSection(.themes, rows: 2)
                    pillSection(.creators, rows: 2)
                }
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            filtersFoot
        }
        .sensoryFeedback(.selection, trigger: filterCount)
    }

    private var filtersHead: some View {
        HStack(spacing: 14) {
            Text("Filters").font(.system(size: 28, weight: .bold))
            Spacer()
            if filtered {
                Button("Reset") {
                    withAnimation(.snappy) { clearFilters(); sort = .new; select(.forYou) }
                    Track.log("filters_reset", ["from": "filters"])
                }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Theme.text2)
            }
            Button { showFilters = false } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.8))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.1)))
            }
            .accessibilityLabel("Close filters")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.top, 28)
        .padding(.bottom, 12)
    }

    /// "Show 23 picks": what you'll find in the row.
    private func footLabel(_ n: Int) -> String {
        if n == 0 { return "No matches" }
        let count = n.formatted()
        if typed.isEmpty && source.own { return "Show \(count) \(source.rawValue.lowercased())" }
        let more = n >= (typed.isEmpty ? Self.maxPicks : Self.maxResults) ? "+" : ""
        let kind = typed.isEmpty ? "pick" : "result"
        return "Show \(count)\(more) \(kind)\(n == 1 ? "" : "s")"
    }

    private var filtersFoot: some View {
        let n = cards.count
        return Button { showFilters = false } label: {
            Text(footLabel(n))
                .font(.system(size: 17, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: n)
                .foregroundStyle(Theme.onGlow)
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(Capsule().fill(Color.white))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func heading(_ text: String, count: Int = 0) -> some View {
        HStack(spacing: 8) {
            Text(text).font(.system(size: 20, weight: .bold))
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.onGlow)
                    .frame(minWidth: 20, minHeight: 20)
                    .background(Circle().fill(Color.white))
            }
        }
        .padding(.horizontal, 20)
    }

    /// Deals a list out over `n` rows, so its first entries all start on the left.
    private static func rows(_ xs: [String], _ n: Int) -> [[String]] {
        (0..<n).map { r in xs.enumerated().filter { $0.offset % n == r }.map(\.element) }
    }

    /// Rows that scroll sideways together, off the edge of the sheet.
    private func sideways<Item: View>(_ keys: [String], rows n: Int, item: @escaping (String) -> Item) -> some View {
        let lines = Self.rows(keys, n)
        return ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(lines.indices, id: \.self) { r in
                    HStack(spacing: 8) {
                        ForEach(lines[r], id: \.self) { k in item(k) }
                    }
                }
            }
        }
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .scrollIndicators(.hidden)
    }

    private func pillSection(_ d: Dimension, rows n: Int) -> some View {
        // Newest decade first.
        let keys: [String] = d == .decades ? Array(universe(d).reversed()) : universe(d)
        return VStack(alignment: .leading, spacing: 12) {
            heading(d.rawValue, count: picks[d]?.count ?? 0)
            sideways(keys, rows: n) { k in pill(d, k) }
        }
    }

    private func pill(_ d: Dimension, _ k: String) -> some View {
        let on = picks[d]?.contains(k) ?? false
        let label: String = d == .themes ? k.prefix(1).uppercased() + k.dropFirst().replacingOccurrences(of: "-", with: " ") : k
        return choice(label, on: on) { togglePick(d, k) }
    }

    /// One of a long list.
    private func choice(_ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { action() }
        } label: {
            Text(label)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .modifier(Glass(on: on, radius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// What every choice in the filters sits on: dim glass, outlined in white while it's on.
    private struct Glass: ViewModifier {
        let on: Bool
        let radius: CGFloat

        func body(content: Content) -> some View {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            return content
                .background(shape.fill(Color.white.opacity(on ? 0.13 : 0.06)))
                .overlay(shape.strokeBorder(Color.white, lineWidth: on ? 2 : 0))
                .contentShape(shape)
        }
    }

    /// A choice in the filters: an icon, its name and maybe a hint.
    private func tile(_ label: String, icon: String, hint: String? = nil, tint: Color = Theme.accentText,
                      on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { action() }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Icon(name: icon, size: 18, weight: .semibold).foregroundStyle(tint)
                    .frame(height: 22).padding(.bottom, 6)
                Text(label).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                if let hint { Text(hint).font(.system(size: 12.5)).foregroundStyle(Theme.text2) }
            }
            .multilineTextAlignment(.leading)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .modifier(Glass(on: on, radius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Tiles side by side, as tall as the tallest.
    private func tileRow<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 8) { content() }
            .fixedSize(horizontal: false, vertical: true)
    }

    /// What the cards are.
    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Show me")
            VStack(spacing: 8) {
                sourceRow([.forYou, .discover])
                sourceRow([.watched, .saved])
            }
            .padding(.horizontal, 20)
        }
    }

    private func sourceRow(_ pair: [Source]) -> some View {
        tileRow {
            ForEach(pair) { s in
                tile(s.rawValue, icon: s.icon, hint: s.hint, on: source == s) { select(s); Track.filter("Show me", s.rawValue) }
            }
        }
    }

    private var sortSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Sort")
            tileRow {
                ForEach(watchedOnly ? Sort.allCases : [Sort.new, Sort.old], id: \.self) { s in
                    tile(s.rawValue, icon: s.icon, on: sort == s) { sort = s; Track.filter("Sort", s.rawValue) }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private var ratingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Rating", count: verdicts.count + (again ? 1 : 0))
            VStack(spacing: 8) {
                tileRow {
                    verdictTile(.good, icon: "hand.thumbsup")
                    verdictTile(.ok, icon: Icon.neutralOutline)
                    verdictTile(.bad, icon: "hand.thumbsdown")
                }
                tileRow {
                    verdictTile(.dnf, icon: "pause.circle")
                    tile("Would rewatch", icon: "arrow.clockwise", on: again) { again.toggle(); Track.filter("Rating", "Would rewatch", on: again) }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func verdictTile(_ v: Verdict, icon: String) -> some View {
        tile(v.label, icon: icon, tint: Theme.verdict(v), on: verdicts.contains(v)) {
            if verdicts.contains(v) { verdicts.remove(v) } else { verdicts.insert(v) }
            Track.filter("Rating", v.rawValue, on: verdicts.contains(v))
        }
    }

    /// Why a card is in your picks, if there's something to say.
    private func reason(_ r: Rec, inPicks: Bool) -> String? {
        if store.isDismissed(r.id) { return "Not interested" }
        if !r.frontier.isEmpty { return "New to you: " + r.frontier.joined(separator: ", ") }
        if let b = r.because { return "Because you liked \(b.title)" }
        guard inPicks else { return nil }
        switch source {
        case .watched:
            guard let mine = store.data.reviews[r.id] else { return "Not rated" }
            if mine.pending == true { return "Needs a quick review" }
            let day = mine.date.formatted(.dateTime.month(.abbreviated).day())
            guard let note = mine.note else { return day }
            return "\(day) · “\(note)”"
        case .saved:
            if store.data.reviews[r.id] != nil { return "Watched" }
            guard store.isSaved(r.id) else { return "Removed" }
            guard let at = store.data.saved[r.id], at > 0 else { return "Saved" }
            return "Saved " + Date(timeIntervalSince1970: at / 1000).formatted(.dateTime.month(.abbreviated).day())
        case .forYou, .discover: break
        }
        return store.ratings.isEmpty ? "Seen it? Rate it to get your first picks" : "Matches your filters"
    }

    /// A title's card: in the row, or (with a way to close it) from a tap on the map.
    private func titleCard(_ r: Rec, onClose: (() -> Void)? = nil) -> some View {
        let t = r.title
        let inPicks = typed.isEmpty && onClose == nil
        return HStack(spacing: 14) {
            PosterView(title: t, px: 250, showTitle: false)
                .frame(width: 74, height: 110).clipShape(RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 0) {
                cardText(t, reason: reason(r, inPicks: inPicks), icon: inPicks && !store.isDismissed(t.id) ? source.icon : nil)
                    .padding(.trailing, onClose == nil ? 0 : 30)
                Spacer(minLength: 4)
                if let review = store.data.reviews[t.id] { VerdictBadge(review: review) } else { cardButtons(t) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(height: Self.cardHeight)
        .background(RoundedRectangle(cornerRadius: 18).fill(.regularMaterial))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.border))
        .contentShape(RoundedRectangle(cornerRadius: 18))
        .onTapGesture {
            router.open(t.id)
            Track.log("title_open", ["from": onClose != nil ? "map" : typed.isEmpty ? source.rawValue : "Search"])
        }
        .overlay(alignment: .topTrailing) {
            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark").foregroundStyle(Theme.text2).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
        }
    }

    private func cardText(_ t: Title, reason: String?, icon: String?) -> some View {
        let hood = catalog.order(of: t.id).flatMap { $0 < sky.count ? sky.hood(at: $0) : nil }
        return VStack(alignment: .leading, spacing: 2) {
            Text(t.title).font(.system(size: 16, weight: .bold)).lineLimit(2).minimumScaleFactor(0.85)
            Text(t.metaLine).font(.system(size: 12.5)).foregroundStyle(Theme.text2).lineLimit(1)
            if let reason {
                // The same icon as in the filters, so each card says which of them you're looking at.
                HStack(spacing: 5) {
                    if let icon { Image(systemName: icon).font(.system(size: 10.5, weight: .bold)) }
                    Text(reason).lineLimit(1)
                }
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Theme.accentText)
            } else if let hood {
                Label { Text(hood.label) } icon: { Circle().fill(hood.color).frame(width: 7, height: 7) }
                    .font(.system(size: 12)).foregroundStyle(Theme.text2)
            }
        }
    }

    private func cardButtons(_ t: Title) -> some View {
        let saved = store.isSaved(t.id)
        let hidden = store.isDismissed(t.id)
        return HStack(spacing: 8) {
            Button { router.rate(t.id) } label: {
                Text("Rate").font(.system(size: 14, weight: .bold))
                    .padding(.horizontal, 18).frame(height: 38)
                    .background(Capsule().fill(Theme.glow))
                    .foregroundStyle(Theme.onGlow)
            }
            Button {
                store.toggleWatchlist(t.id)
                Track.log("save", ["on": store.isSaved(t.id), "from": "card"])
            } label: {
                cardIcon(saved ? "bookmark.fill" : "bookmark", on: saved)
            }
            .accessibilityLabel(saved ? "Remove from watchlist" : "Save to watchlist")
            Button {
                store.toggleDismissed(t.id)
                Track.log("hide", ["on": store.isDismissed(t.id), "from": "card"])
            } label: { cardIcon("eye.slash", on: hidden) }
                .accessibilityLabel("Not interested")
                .accessibilityAddTraits(hidden ? .isSelected : [])
        }
        .buttonStyle(.plain)
    }

    private func cardIcon(_ name: String, on: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(on ? Theme.onGlow : Color.white)
            .frame(width: 38, height: 38)
            .background(Circle().fill(on ? Theme.accent : Color.white.opacity(0.08)))
    }

    @ViewBuilder private var card: some View {
        if let i = focus {
            titleCard(Rec(title: catalog.titles[i], score: 0), onClose: { focus = nil }).padding(.horizontal, 12)
        }
    }
}
