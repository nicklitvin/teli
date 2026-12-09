import SwiftUI

/// Add a title Teli doesn't have: name, type, year, up to three genres, and a director or network.
/// If Teli already has it, offers that one instead.
struct AddTitleView: View {
    let initial: String
    let type: MediaType?
    let onDone: (_ id: String, _ added: Bool) -> Void
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind: MediaType = .movie
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var genres: [String] = []
    @State private var creator = ""

    private var existing: Title? {
        Catalog.shared.findShipped(type: kind, title: name, year: year)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $name)
                    Picker("Type", selection: $kind) {
                        Text("Movie").tag(MediaType.movie)
                        Text("Show").tag(MediaType.tv)
                    }
                    .pickerStyle(.segmented)
                    Stepper("Year: \(String(year))", value: $year, in: 1870...(Calendar.current.component(.year, from: Date()) + 1))
                    TextField(kind == .movie ? "Director (optional)" : "Network (optional)", text: $creator)
                }
                Section("Genres · up to 3") {
                    FlowLayout {
                        ForEach(Catalog.shared.genres, id: \.self) { g in
                            Chip(label: g, on: genres.contains(g), tint: Catalog.color(forGenre: g)) {
                                if let i = genres.firstIndex(of: g) { genres.remove(at: i) } else if genres.count < 3 { genres.append(g) }
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
                if let t = existing {
                    Section {
                        Button("Teli has \(t.title) (\(String(t.year))): open it") { onDone(t.id, false) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Add a title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let id = store.addTitle(type: kind, title: name, year: year, genres: genres, creator: creator)
                        onDone(id, id.hasPrefix("u-"))
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || genres.isEmpty)
                }
            }
            .onAppear {
                name = initial.trimmingCharacters(in: .whitespaces)
                if let type { kind = type }
            }
        }
    }
}
