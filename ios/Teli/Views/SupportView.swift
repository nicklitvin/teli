import SwiftUI

/// Settings, then Contact support: a message to us, written and sent right here (to Mixpanel, like the
/// usage events, but only when Send is tapped).
struct SupportView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var sent = false
    @FocusState private var writing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(sent ? "Thank you" : "Contact support").font(.system(size: 26, weight: .bold))
                    Text(sent ? "Your message helps make Teli better." : "Report a problem, or tell us what would make Teli better.")
                        .font(.system(size: 16)).foregroundStyle(Theme.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !sent { form }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 36)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(sent ? 180 : 400)])
        .onAppear { writing = true }
    }

    @ViewBuilder private var form: some View {
        TextField("Your message", text: $text, axis: .vertical)
            .lineLimit(4...8)
            .focused($writing)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(writing ? Theme.accent : Theme.border))
            .onChange(of: text) {
                if text.count > Message.longest { text = String(text.prefix(Message.longest)) }
            }
        Text("Sent without your name. Want a reply? Add your email address to the message.")
            .font(.system(size: 13)).foregroundStyle(Theme.text2)
            .fixedSize(horizontal: false, vertical: true)
        Button(action: send) {
            Text("Send")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.onGlow)
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(Capsule().fill(Color.white))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(Message.clean(text).isEmpty)
        .opacity(Message.clean(text).isEmpty ? 0.4 : 1)
    }

    private func send() {
        Track.log("support_message", Message.properties(text))
        writing = false
        withAnimation(.snappy) { sent = true }
        Task {
            try? await Task.sleep(for: .seconds(2))
            dismiss()
        }
    }
}
