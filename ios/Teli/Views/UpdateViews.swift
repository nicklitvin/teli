import SwiftUI

/// What's new, shown once after an update. Keep in step with src/components/WhatsNew.tsx.
struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss
    let notes: [Version.Note]

    var body: some View {
        UpdatePage(title: "What’s new", subtitle: "Version \(notes.first?.version ?? Version.current)") {
            ForEach(notes) { note in
                VStack(alignment: .leading, spacing: 10) {
                    if notes.count > 1 { Text(note.version).font(.system(size: 16, weight: .semibold)) }
                    UpdateItems(items: note.items)
                }
            }
        } buttons: {
            Button { dismiss() } label: { UpdateButton(text: "Continue") }.buttonStyle(.plain)
        }
    }
}

/// There's a newer version on the App Store.
struct UpdateView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let update: Updates.Newer

    var body: some View {
        UpdatePage(title: "Update available", subtitle: "Version \(update.version) is ready. You have \(Version.current).") {
            UpdateItems(items: update.items)
        } buttons: {
            Button {
                Track.log("update_offer", ["choice": "update"])
                openURL(update.page)
                dismiss()
            } label: { UpdateButton(text: "Update in App Store") }
                .buttonStyle(.plain)
            HStack {
                Button("Skip this version") {
                    Track.log("update_offer", ["choice": "skip"])
                    Updates.skip(update.version)
                    dismiss()
                }
                Spacer()
                Button("Later") {
                    Track.log("update_offer", ["choice": "later"])
                    dismiss()
                }
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.text2)
            .buttonStyle(.plain)
            .padding(.horizontal, 8)
            .frame(height: 32)
        }
    }
}

/// The guide's layout: a heading, what there is to say, and buttons at the bottom.
private struct UpdatePage<Content: View, Buttons: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: () -> Content
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.system(size: 30, weight: .bold))
                    Text(subtitle).font(.system(size: 16)).foregroundStyle(Theme.text2)
                }
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 40)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) { buttons() }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(Theme.bg)
        }
    }
}

private struct UpdateItems: View {
    let items: [String]

    var body: some View {
        ForEach(items, id: \.self) { item in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Circle().fill(Theme.accentText).frame(width: 6, height: 6).offset(y: -3)
                Text(item).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct UpdateButton: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.onGlow)
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(Capsule().fill(Color.white))
            .contentShape(Capsule())
    }
}
