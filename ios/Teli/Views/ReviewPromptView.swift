import StoreKit
import SwiftUI

extension View {
    /// Goes on the root: asks how you like Teli when `ReviewPrompt` finds a good time.
    func reviewPrompt() -> some View { modifier(ReviewPromptModifier()) }
}

private struct ReviewPromptModifier: ViewModifier {
    @Environment(Router.self) private var router
    @Environment(\.scenePhase) private var phase
    @Environment(\.requestReview) private var requestReview
    @State private var prompt = ReviewPrompt.shared
    @State private var answer: ReviewPromptView.Answer?

    func body(content: Content) -> some View {
        content
            .task(id: phase) {
                if phase == .active { await prompt.watch(router) }
                if phase == .background { prompt.wentToBackground() }
            }
            .sheet(isPresented: $prompt.isShowing, onDismiss: closed) {
                ReviewPromptView(answer: $answer)
                    .presentationDragIndicator(.visible)
                    .presentationBackground(Theme.bg)
            }
    }

    private func closed() {
        Track.log("review_answer", ["answer": answer?.rawValue ?? "closed"])
        let likesIt = answer == .yes
        answer = nil
        guard likesIt else { return }
        Task {
            // Apple's own star rating, once the sheet is out of the way. (It never shows in TestFlight.)
            try? await Task.sleep(for: .seconds(0.6))
            requestReview()
        }
    }
}

/// "Enjoying Teli?" Yes leads to Apple's rating pop-up, no to a box for what's wrong.
struct ReviewPromptView: View {
    enum Answer: String { case yes, no }

    @Binding var answer: Answer?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var text = ""
    @State private var sent = false
    @State private var height: CGFloat = 220
    @FocusState private var writing: Bool

    var body: some View {
        ScrollView {
            Group {
                if sent { thanks } else if answer == .no { feedback } else { question }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, 36)
            .padding(.bottom, 16)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
    }

    private var question: some View {
        VStack(spacing: 24) {
            heading("Enjoying Teli?", "Tell us either way. It takes a second.")
            HStack(spacing: 12) {
                Button {
                    withAnimation(.snappy) { answer = .no }
                    writing = true
                } label: { label("Not really", main: false) }
                Button {
                    ReviewPrompt.shared.likesIt()
                    answer = .yes
                    dismiss()
                } label: { label("Yes, I like it") }
            }
            .buttonStyle(.plain)
        }
    }

    private var feedback: some View {
        VStack(spacing: 16) {
            heading("What could be better?", "Tell us what you didn’t like.")
            TextField("What didn’t you like?", text: $text, axis: .vertical)
                .lineLimit(4...8)
                .focused($writing)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(writing ? Theme.accent : Theme.border))
                .onChange(of: text) {
                    if text.count > FeedbackText.maxLength { text = String(text.prefix(FeedbackText.maxLength)) }
                }
            Text("Sent without your name. Please leave out anything private.")
                .font(.system(size: 13)).foregroundStyle(Theme.text2)
                .multilineTextAlignment(.center)
            Button {
                Track.log("feedback", FeedbackText.properties(text))
                writing = false
                withAnimation(.snappy) { sent = true }
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    dismiss()
                }
            } label: { label("Send", main: canSend) }
                .buttonStyle(.plain)
                .disabled(!canSend)
            // Apple doesn't allow steering unhappy people away from the App Store: it's here too.
            Button("Write an App Store review") {
                Track.log("review_link")
                openURL(ReviewPrompt.appStorePage)
                dismiss()
            }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.accentText)
        }
    }

    private var canSend: Bool { !FeedbackText.clean(text).isEmpty }

    private var thanks: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(Theme.verdict(.good))
                .accessibilityHidden(true)
            heading("Thank you", "Your message helps make Teli better.")
        }
    }

    private func heading(_ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 22, weight: .bold))
            Text(subtitle).font(.system(size: 15)).foregroundStyle(Theme.text2)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func label(_ text: String, main: Bool = true) -> some View {
        Text(text)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(main ? Theme.onGlow : Theme.text2)
            .frame(maxWidth: .infinity).frame(height: 50)
            .background(Capsule().fill(main ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color.white.opacity(0.1))))
            .contentShape(Capsule())
    }
}
