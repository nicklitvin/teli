import SwiftUI

/// How Teli works, on one page: shown the first time you open the app, and from Settings.
struct GuideView: View {
    @Environment(\.dismiss) private var dismiss

    private struct Step: Identifiable {
        let icon: String
        let title: String
        let text: String
        var id: String { title }
    }

    // Keep in step with src/components/Guide.tsx.
    private static let steps: [Step] = [
        Step(icon: "sparkles", title: "Swipe your picks", text: "Each card is something to watch. The map flies to it as you swipe."),
        Step(icon: "star", title: "Rate what you’ve seen", text: "Good, ok, bad or didn’t finish. Every rating makes your picks better."),
        Step(icon: "bookmark", title: "Save or hide", text: "Bookmark a title for later, or tap the crossed-out eye to see less like it."),
        Step(icon: "hand.draw", title: "Explore the map", text: "Every dot is a title, near others like it. Drag to look around and tap a name to open it."),
        Step(icon: "plus.magnifyingglass", title: "Zoom with one thumb", text: "Tap the zoom button to go in, slide on it to go either way, or double-tap for the whole map."),
        Step(icon: "line.3.horizontal.decrease", title: "Search and filter", text: "Find any title, or narrow things by genre, decade and more. What you’ve watched and saved is there too."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("How Teli works").font(.system(size: 30, weight: .bold))
                    Text("Find your next movie or show on a map of them all.")
                        .font(.system(size: 16)).foregroundStyle(Theme.text2)
                }
                ForEach(Self.steps) { s in row(s) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 40)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button { dismiss() } label: {
                Text("Got it")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.onGlow)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(Theme.bg)
        }
    }

    private func row(_ s: Step) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: s.icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.accentText)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.white.opacity(0.07)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(s.title).font(.system(size: 16, weight: .semibold))
                Text(s.text).font(.system(size: 14)).foregroundStyle(Theme.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
