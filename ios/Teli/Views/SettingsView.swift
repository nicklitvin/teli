import SwiftUI
import UniformTypeIdentifiers

/// Settings, opened by the gear: your stats, backups (import and reset ask
/// first), hidden titles, and the version with what's new.
struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    /// Which of your ratings the stats cover; nil is all of them.
    @State private var type: MediaType?
    @State private var importing = false
    @State private var pendingImport: (data: AppData, name: String)?
    @State private var confirmReset = false
    @State private var note: String?
    @State private var exportURL: URL?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PillPicker(options: [nil, .movie, .tv], selection: $type) { (m: MediaType?) in m?.plural ?? "All" }
                    .padding(.top, 8).padding(.bottom, 14)
                stats
                options
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.bg, for: .navigationBar)
    }

    private func counts(_ m: MediaType?) -> Bool { type == nil || m == type }

    private var stats: some View {
        let rated: [Rating] = store.ratings.values.filter { counts($0.type) }
        let waiting: [String] = store.data.watchlist.filter { counts(Catalog.shared[$0]?.type) }
        return StatsView(rated: rated, saved: waiting.map { store.data.saved[$0] ?? 0 }, noun: type?.noun ?? "titles")
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("Your data")
            group {
                VStack(spacing: 0) {
                    if let next = store.pendingIds.first {
                        Button { router.rate(next) } label: {
                            row("arrow.clockwise", "\(store.pendingIds.count) to review", "Carried over from the old rankings", chevron: true)
                        }
                        Divider().overlay(Theme.border)
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) { row("square.and.arrow.up", "Export backup", "Download your ratings and watchlist") }
                    } else {
                        Button { prepareExport() } label: { row("square.and.arrow.up", "Export backup", "Download your ratings and watchlist") }
                    }
                    Divider().overlay(Theme.border)
                    Button { importing = true } label: { row("square.and.arrow.down", "Import backup", "Replace everything here with a backup file") }
                    Divider().overlay(Theme.border)
                    NavigationLink(value: HiddenTitles()) {
                        row("eye.slash", "Not interested", store.data.dismissed.isEmpty ? "Nothing hidden" : "\(store.data.dismissed.count) hidden", chevron: true)
                    }
                    Divider().overlay(Theme.border)
                    Button { confirmReset = true } label: { row("trash", "Reset everything", "Erase all ratings, notes, watchlist and hidden titles", danger: true) }
                }
                .buttonStyle(.plain)
            }
            if let note {
                Label(note, systemImage: "checkmark").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.verdict(.good)).padding(.horizontal, 4)
            }

            label("About")
            group {
                VStack(alignment: .leading, spacing: 0) {
                    row("sparkles", "Teli \(Version.current)", "Updated \(Version.date(Version.notes[0].date))")
                    ForEach(Array(Version.notes.enumerated()), id: \.element.id) { i, n in
                        Divider().overlay(Theme.border)
                        PatchNote(note: n, latest: i == 0)
                    }
                    Divider().overlay(Theme.border)
                    Link(destination: URL(string: "https://teli-beta.vercel.app/privacy.html")!) {
                        row("hand.raised", "Privacy policy", "Nothing you save leaves this device", chevron: true)
                    }
                    Divider().overlay(Theme.border)
                    Link(destination: URL(string: "https://teli-beta.vercel.app/support.html")!) {
                        row("questionmark.circle", "Support", "Help, or report a problem", chevron: true)
                    }
                }
            }
        }
        .onAppear { prepareExport() }
        .onChange(of: store.data) { prepareExport() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let parsed = try Store.parseBackup(Data(contentsOf: url))
                pendingImport = (parsed, url.lastPathComponent)
                note = nil
            } catch {
                note = "“\(url.lastPathComponent)” isn’t a Teli backup. Use a file saved with Export backup."
            }
        }
        .alert("Import this backup?", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } })) {
            Button("Cancel", role: .cancel) { pendingImport = nil }
            Button("Import") {
                if let p = pendingImport {
                    store.replace(with: p.data)
                    note = "Imported \(p.data.reviews.count) ratings and \(p.data.watchlist.count) watchlist titles."
                }
                pendingImport = nil
            }
        } message: {
            if let p = pendingImport {
                Text("Your \(store.ratedCount) ratings here will be replaced with \(p.data.reviews.count) ratings and \(p.data.watchlist.count) watchlist titles from \(p.name).")
            }
        }
        .alert("Reset everything?", isPresented: $confirmReset) {
            Button("Cancel", role: .cancel) {}
            Button("Erase all", role: .destructive) {
                store.reset()
                note = "Everything was erased."
            }
        } message: {
            Text("This erases \(resetSummary) from this device. It can’t be undone. Export a backup first if you might want them back.")
        }
    }

    private var resetSummary: String {
        var parts: [String] = []
        if store.ratedCount > 0 { parts.append("\(store.ratedCount) rating\(store.ratedCount == 1 ? "" : "s")") }
        if !store.data.watchlist.isEmpty { parts.append("\(store.data.watchlist.count) watchlist title\(store.data.watchlist.count == 1 ? "" : "s")") }
        if !store.data.dismissed.isEmpty { parts.append("\(store.data.dismissed.count) hidden title\(store.data.dismissed.count == 1 ? "" : "s")") }
        if parts.isEmpty { return "nothing" }
        return parts.count == 1 ? parts[0] : parts.dropLast().joined(separator: ", ") + " and " + parts.last!
    }

    private func prepareExport() { exportURL = try? store.exportFile() }

    private func label(_ s: String) -> some View {
        Text(s.uppercased()).font(.system(size: 11.5, weight: .bold)).tracking(0.7).foregroundStyle(Theme.text2)
            .padding(.top, 18).padding(.horizontal, 4)
    }

    private func group<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .background(RoundedRectangle(cornerRadius: 16).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.border))
    }

    private func row(_ icon: String, _ title: String, _ sub: String, danger: Bool = false, chevron: Bool = false) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(danger ? Theme.verdict(.bad) : Theme.accentText).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(danger ? Theme.verdict(.bad) : .white)
                Text(sub).font(.system(size: 12)).foregroundStyle(Theme.text2).multilineTextAlignment(.leading)
            }
            Spacer()
            if chevron { Image(systemName: "chevron.right").foregroundStyle(Theme.text3) }
        }
        .padding(14)
        .contentShape(Rectangle())
    }
}

private struct PatchNote: View {
    let note: Version.Note
    let latest: Bool
    @State private var open = false

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(note.items, id: \.self) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(Theme.text3)
                        Text(item).font(.system(size: 13)).foregroundStyle(Theme.text2)
                    }
                }
            }
            .padding(.top, 6)
        } label: {
            HStack {
                Text(latest ? "What’s new" : note.version).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Spacer()
                Text(latest ? note.version : Version.date(note.date, style: .dateTime.month(.abbreviated).day()))
                    .font(.system(size: 12)).foregroundStyle(Theme.text3)
            }
        }
        .padding(14)
        .onAppear { open = latest }
    }
}

/// Route to the list of titles you marked not interested.
struct HiddenTitles: Hashable {}

struct HiddenTitlesView: View {
    @Environment(Store.self) private var store

    var body: some View {
        List {
            if store.data.dismissed.isEmpty {
                Text("Nothing hidden. Titles you mark Not interested show up here.").foregroundStyle(Theme.text2)
            }
            ForEach(store.data.dismissed, id: \.self) { id in
                if let t = Catalog.shared[id] {
                    HStack {
                        PosterView(title: t, px: 120, showTitle: false).frame(width: 40, height: 60).clipShape(RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading) {
                            Text(t.title).font(.system(size: 15, weight: .semibold))
                            Text(t.metaLine).font(.system(size: 12)).foregroundStyle(Theme.text2)
                        }
                        Spacer()
                        Button("Show again") { store.toggleDismissed(id) }.font(.system(size: 13, weight: .semibold))
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("Not interested")
    }
}
