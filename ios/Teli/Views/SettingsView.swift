import SwiftUI
import UniformTypeIdentifiers

/// Settings, opened by the gear: your stats and hidden titles (each on a page of
/// its own), backups (auto-save; import and reset ask first), the weekly reminder, removing ads, the guide, and the version with what's new.
struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var importing = false
    @State private var pendingImport: (data: AppData, name: String)?
    @State private var confirmReset = false
    @State private var note: String?
    @State private var exportURL: URL?
    @State private var noAds = NoAds.shared
    @State private var showEarlier = false
    @State private var reminders = false
    @State private var autoSave = AutoSave.isOn
    /// A backup in Teli's folder that differs from what's here.
    @State private var found: AutoSave.Found?
    @State private var choosing = false
    @State private var contacting = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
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

    private var options: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("Your data")
            group {
                VStack(spacing: 0) {
                    NavigationLink(value: Stats()) {
                        row("chart.bar", "Your stats", rated == 0 ? "Nothing rated yet" : "\(rated) title\(rated == 1 ? "" : "s") rated", chevron: true)
                    }
                    Divider().overlay(Theme.border)
                    if let next = store.pendingIds.first {
                        Button { router.rate(next) } label: {
                            row("arrow.clockwise", "\(store.pendingIds.count) to review", "Carried over from the old rankings", chevron: true)
                        }
                        Divider().overlay(Theme.border)
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) { row("square.and.arrow.up", "Export backup", "Download your ratings and watchlist") }
                            .simultaneousGesture(TapGesture().onEnded { Track.log("backup_export") })
                    } else {
                        Button { prepareExport() } label: { row("square.and.arrow.up", "Export backup", "Download your ratings and watchlist") }
                    }
                    Divider().overlay(Theme.border)
                    Button {
                        findBackup()
                        if found == nil { importing = true } else { choosing = true }
                    } label: {
                        row("square.and.arrow.down", "Import backup", found.map { "Found “\($0.name)”" } ?? "Replace everything here with a backup file")
                    }
                    .confirmationDialog(found.map { "“\($0.name)” has \($0.summary)." } ?? "", isPresented: $choosing, titleVisibility: .visible, presenting: found) { f in
                        Button("Import “\(f.name)”") { pendingImport = (f.data, f.name) }
                        Button("Choose another file") { importing = true }
                    }
                    Divider().overlay(Theme.border)
                    Toggle(isOn: Binding(get: { autoSave }, set: { setAutoSave($0) })) {
                        row("arrow.triangle.2.circlepath", "Auto-save", autoSave ? "“\(AutoSave.fileName)” in the Files app, under On My iPhone > Teli" : "Keep a backup file up to date by itself")
                    }
                    .tint(Theme.accent)
                    .padding(.trailing, 14)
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

            label("Notifications")
            group {
                Toggle(isOn: Binding(get: { reminders }, set: { setReminders($0) })) {
                    row("bell", "Weekly reminder", "Only if you haven’t opened Teli in a week")
                }
                .tint(Theme.accent)
                .padding(.trailing, 14)
            }

            label("Ads")
            group {
                VStack(spacing: 0) {
                    if noAds.owned {
                        row("checkmark.circle", "Ads removed", "Thank you for supporting Teli")
                    } else {
                        Button { Task { if let said = await noAds.buy(from: "settings") { router.notify(said) } } } label: {
                            row("nosign", "Remove ads", noAds.product.map { "\($0.displayPrice), one time" } ?? "One-time purchase", chevron: true)
                        }
                        Divider().overlay(Theme.border)
                        Button { Task { router.notify(await noAds.restore()) } } label: {
                            row("arrow.clockwise", "Restore purchase", "If you’ve already removed ads")
                        }
                        if Ads.shared.hasChoices {
                            Divider().overlay(Theme.border)
                            Button { Task { await Ads.shared.choose() } } label: {
                                row("slider.horizontal.3", "Ad privacy choices", "Change what you agreed to", chevron: true)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
            }

            label("About")
            group {
                VStack(alignment: .leading, spacing: 0) {
                    row("sparkles", "Teli \(Version.current)", "Updated \(Version.date(Version.notes[0].date))")
                    Divider().overlay(Theme.border)
                    Button {
                        router.guide = true
                        Track.log("guide_open", ["from": "settings"])
                    } label: { row("questionmark.circle", "How Teli works", "The one-page guide", chevron: true) }
                        .buttonStyle(.plain)
                    Divider().overlay(Theme.border)
                    Link(destination: URL(string: "https://teli-beta.vercel.app/privacy.html")!) {
                        row("hand.raised", "Privacy policy", "Your ratings stay on this device", chevron: true)
                    }
                    Divider().overlay(Theme.border)
                    Button {
                        contacting = true
                        Track.log("support_open")
                    } label: { row("envelope", "Contact support", "Report a problem or share an idea", chevron: true) }
                        .buttonStyle(.plain)
                    Divider().overlay(Theme.border)
                    PatchNote(note: Version.notes[0], latest: true)
                    Divider().overlay(Theme.border)
                    earlier
                }
            }
        }
        .onAppear { prepareExport() }
        .sheet(isPresented: $contacting) {
            SupportView()
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.bg)
        }
        // Again after a visit to iOS Settings, where it can be allowed or refused.
        .task(id: phase) {
            findBackup()
            reminders = await Nudge.isOn()
        }
        .onChange(of: store.data) {
            prepareExport()
            findBackup()
        }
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
                    Track.log("backup_import", ["from": "settings"])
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
                Track.log("reset_everything")
                note = "Everything was erased."
            }
        } message: {
            Text("This erases \(resetSummary) from this device. It can’t be undone. Export a backup first if you might want them back.\(autoSave ? " The last auto-save stays in the Files app until you rate or save something new." : "")")
        }
    }

    /// Every release before this one, folded away until you ask.
    private var earlier: some View {
        DisclosureGroup(isExpanded: $showEarlier) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Version.notes.dropFirst()) { n in PatchNote(note: n, latest: false) }
            }
            .padding(.top, 6)
        } label: {
            Text("Earlier updates").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
        }
        .padding(14)
        .onChange(of: showEarlier) { _, open in if open { Track.log("earlier_updates_open") } }
    }

    private var resetSummary: String {
        var parts: [String] = []
        if store.ratedCount > 0 { parts.append("\(store.ratedCount) rating\(store.ratedCount == 1 ? "" : "s")") }
        if !store.data.watchlist.isEmpty { parts.append("\(store.data.watchlist.count) watchlist title\(store.data.watchlist.count == 1 ? "" : "s")") }
        if !store.data.dismissed.isEmpty { parts.append("\(store.data.dismissed.count) hidden title\(store.data.dismissed.count == 1 ? "" : "s")") }
        if parts.isEmpty { return "nothing" }
        return parts.count == 1 ? parts[0] : parts.dropLast().joined(separator: ", ") + " and " + parts.last!
    }

    /// How many the stats page counts: everything but titles still to review.
    private var rated: Int { store.ratings.values.filter { $0.review.pending != true }.count }

    private func findBackup() { found = AutoSave.newest(besides: store.data) }

    private func setAutoSave(_ on: Bool) {
        autoSave = on
        AutoSave.isOn = on
        Track.log("auto_save", ["on": on])
        AutoSave.save(store.data)
    }

    private func setReminders(_ on: Bool) {
        reminders = on
        Track.log("weekly_reminder", ["on": on])
        Task {
            await Nudge.set(on)
            reminders = await Nudge.isOn()
        }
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

/// Route to your stats.
struct Stats: Hashable {}

/// Your stats, on a page of their own.
struct StatsPage: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            StatsView(rated: Array(store.ratings.values))
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity)
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Your stats")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.bg, for: .navigationBar)
        .onAppear { Track.log("stats_open") }
    }
}

/// Route to the list of titles you marked not interested.
struct HiddenTitles: Hashable {}

/// Titles you marked not interested, newest first, on cards like the ones in the row.
struct HiddenTitlesView: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let hidden: [Title] = store.data.dismissed.reversed().compactMap { Catalog.shared[$0] }
        ScrollView {
            if hidden.isEmpty {
                EmptyState(icon: "eye.slash", title: "Nothing hidden", message: "Titles you mark Not interested land here.")
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(hidden) { t in card(t) }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .frame(maxWidth: .infinity)
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Not interested")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.bg, for: .navigationBar)
        .onAppear { Track.log("hidden_titles_open") }
    }

    private func card(_ t: Title) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        return HStack(spacing: 14) {
            PosterView(title: t, px: 250, showTitle: false)
                .frame(width: 74, height: 110).clipShape(RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.system(size: 16, weight: .bold)).lineLimit(2)
                Text(t.metaLine).font(.system(size: 12.5)).foregroundStyle(Theme.text2).lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    withAnimation(.snappy) { store.toggleDismissed(t.id) }
                    Track.log("hide", ["on": false, "from": "settings"])
                } label: {
                    Text("Show again").font(.system(size: 14, weight: .bold))
                        .padding(.horizontal, 18).frame(height: 38)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(height: 134)
        .background(shape.fill(Theme.surface))
        .overlay(shape.strokeBorder(Theme.border))
        .contentShape(shape)
        .onTapGesture { router.open(t.id) }
    }
}
