import SwiftUI
import Observation

@main
struct TeliApp: App {
    @State private var store = Store()
    @State private var router = Router()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

/// App-wide navigation: pages opened over the Galaxy, and the title being rated or looked at.
@Observable
final class Router {
    enum Page: Hashable { case settings }

    struct Item: Identifiable, Hashable { let id: String }

    /// Pages pushed over the Galaxy: settings, and what they lead to.
    var path = NavigationPath()
    /// The title whose rating sheet is open.
    var rating: Item?
    /// The title whose detail sheet is open.
    var detail: Item?
    /// The page on how Teli works is open.
    var guide = false
    /// What's new since the version you opened last.
    var news: [Version.Note] = []
    /// A newer version on the App Store.
    var update: Updates.Newer?
    /// One of the pages that greet you is up, so nothing else should come up by itself.
    var greeting: Bool { guide || !news.isEmpty || update != nil }
    /// A short message at the top of the screen ("Rated Dune good").
    var toast: String?

    func rate(_ id: String) { rating = Item(id: id) }
    func open(_ id: String) { detail = Item(id: id) }

    func notify(_ message: String) {
        toast = message
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            if toast == message { toast = nil }
        }
    }
}

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    @State private var noAds = NoAds.shared
    @AppStorage("teli.sky.names") private var names = true
    @AppStorage("teli.sky.posters") private var posters = false
    /// You've seen the guide.
    @AppStorage("teli.guided") private var guided = false

    var body: some View {
        @Bindable var router = router
        GalaxyView()
        .background(Theme.bg.ignoresSafeArea())
        .sheet(item: $router.rating) { item in
            RateView(id: item.id)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.bg)
        }
        .sheet(item: $router.detail) { item in
            NavigationStack { DetailView(id: item.id) }
                .presentationBackground(Theme.bg)
        }
        .sheet(isPresented: $router.guide, onDismiss: { guided = true }) {
            GuideView()
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.bg)
        }
        .sheet(isPresented: Binding(get: { !router.news.isEmpty }, set: { if !$0 { router.news = [] } })) {
            WhatsNewView(notes: router.news)
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.bg)
        }
        .sheet(item: $router.update) { update in
            UpdateView(update: update)
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.bg)
        }
        .onAppear {
            let news = Updates.unseen(returning: guided || store.data != AppData())
            // First time here. Anyone with ratings or a watchlist from before the guide knows their way around.
            if !guided && store.data == AppData() {
                router.guide = true
                Track.log("guide_open", ["from": "first visit"])
            } else {
                router.news = news
            }
        }
        .task { await noAds.start() }
        .onChange(of: phase, initial: true) { _, now in
            // How things stand each visit, so settings nobody changes show up too.
            if now == .active {
                Task { await offerUpdate() }
                Track.open(["names": names, "posters": posters, "ads_removed": noAds.owned, "rated": store.ratedCount,
                            "saved": store.data.watchlist.count, "hidden": store.data.dismissed.count])
            } else if now == .background {
                Track.close()
            }
        }
        .overlay(alignment: .top) {
            if let toast = router.toast {
                Text(toast)
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(.ultraThinMaterial))
                    .padding(.top, 56)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: router.toast)
    }

    /// Only over the map: never on top of something you're doing.
    private func offerUpdate() async {
        guard let update = await Updates.check(), !router.greeting, !Ads.shared.asking,
              router.rating == nil, router.detail == nil, router.path.isEmpty else { return }
        router.update = update
    }
}
