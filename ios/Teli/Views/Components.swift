import SwiftUI

// MARK: Theme

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// The space look from the web app: deep navy, violet-to-teal accent.
enum Theme {
    static let bg = Color(hex: 0x0B0D1F)
    static let bg2 = Color(hex: 0x161936)
    static let surface = Color(hex: 0x13163A, opacity: 0.85)
    static let border = Color(hex: 0x96A0FF, opacity: 0.14)
    static let text2 = Color(hex: 0x9EA3D6)
    static let text3 = Color(hex: 0x626796)
    static let accent = Color(hex: 0x8B7BFF)
    static let accent2 = Color(hex: 0x3EE6D4)
    static let accentText = Color(hex: 0xBDB4FF)
    static let glow = LinearGradient(colors: [Color(hex: 0xA08FFF), accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let onGlow = Color(hex: 0x07091A)

    static func verdict(_ v: Verdict) -> Color {
        switch v {
        case .good: Color(hex: 0x2FD393)
        case .ok: Color(hex: 0xF8B940)
        case .bad: Color(hex: 0xFB6B8A)
        case .dnf: Color(hex: 0x9AA0C8)
        }
    }
}

// MARK: Icons

/// 😐 for "ok", in one color like the icons beside it: SF Symbols only has a smiling face.
struct NeutralFace: Shape {
    /// Solid with the features cut out, like a filled symbol, or an outline.
    var filled = true

    /// Fill it with `eoFill: true`, so what's inside the circle is cut out.
    func path(in rect: CGRect) -> Path {
        let d = min(rect.width, rect.height)
        let x = rect.midX - d / 2, y = rect.midY - d / 2
        func box(_ bx: Double, _ by: Double, _ w: Double, _ h: Double) -> CGRect {
            CGRect(x: x + d * bx, y: y + d * by, width: d * w, height: d * h)
        }
        var p = Path()
        p.addEllipse(in: box(0, 0, 1, 1))
        if !filled { p.addEllipse(in: box(0.09, 0.09, 0.82, 0.82)) }
        p.addEllipse(in: box(0.28, 0.31, 0.12, 0.16))
        p.addEllipse(in: box(0.6, 0.31, 0.12, 0.16))
        let mouth = box(0.28, 0.63, 0.44, 0.09)
        p.addRoundedRect(in: mouth, cornerSize: CGSize(width: mouth.height / 2, height: mouth.height / 2))
        return p
    }
}

/// An icon by its SF Symbol name, or one of the neutral faces below.
struct Icon: View {
    static let neutral = "neutral", neutralOutline = "neutral.outline"
    let name: String
    let size: CGFloat
    var weight: Font.Weight = .regular

    var body: some View {
        if name == Self.neutral || name == Self.neutralOutline {
            NeutralFace(filled: name == Self.neutral).fill(style: FillStyle(eoFill: true)).frame(width: size, height: size)
        } else {
            Image(systemName: name).font(.system(size: size, weight: weight))
        }
    }
}

// MARK: Posters

/// A poster: the image when it loads, over generated art (a gradient and the title) that doubles as placeholder and fallback.
struct PosterView: View {
    let title: Title
    var px = 330
    var showTitle = true

    /// The art sets the size (whatever it's offered) and the image fills it as an overlay, cropped.
    /// In a ZStack, a filled image would report its own, wider size and stretch whatever holds it
    /// past the screen edges.
    var body: some View {
        PosterArt(title: title, showTitle: showTitle)
            .overlay {
                if let ref = title.image, let url = Catalog.imageURL(ref, px: px) {
                    RetryingImage(url: url, wide: ref.aspect > 0.85)
                }
            }
            .clipped()
    }
}

/// Loads an image, retrying twice (further apart each time) since a failure is usually the host asking for a pause.
private struct RetryingImage: View {
    let url: URL
    let wide: Bool
    @State private var attempt = 0

    var body: some View {
        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
            switch phase {
            case .success(let image):
                if wide {
                    // Title cards and logos are landscape: whole, over a blurred copy, instead of cropped.
                    ZStack {
                        image.resizable().scaledToFill().blur(radius: 14).brightness(-0.25)
                        image.resizable().scaledToFit()
                    }
                } else {
                    image.resizable().scaledToFill()
                }
            case .failure:
                Color.clear.task(id: attempt) {
                    guard attempt < 2 else { return }
                    try? await Task.sleep(for: .seconds(2 * pow(3, Double(attempt))))
                    attempt += 1
                }
            default:
                Color.clear
            }
        }
        .id(attempt)
    }
}

/// Generated key art: a gradient fixed for the title, with its name in a type style that suits its genre.
struct PosterArt: View {
    let title: Title
    var showTitle = true

    /// The title's own two colours, top left to bottom right.
    static func colors(for title: Title) -> [Color] {
        var h: UInt32 = 2166136261
        for u in title.id.utf16 { h = (h ^ UInt32(u)) &* 16777619 }
        let hue = Double(h % 360) / 360
        let hue2 = Double((h % 360 + 25 + (h >> 9) % 80) % 360) / 360
        return [Color(hue: hue, saturation: 0.65, brightness: 0.62), Color(hue: hue2, saturation: 0.75, brightness: 0.22)]
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: Self.colors(for: title),
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if showTitle {
                Text(title.title)
                    .font(.system(size: 15, weight: .bold, design: ["Drama", "Romance", "History", "War", "Western"].contains(title.genres.first ?? "") ? .serif : .rounded))
                    .foregroundStyle(.white.opacity(0.92))
                    .minimumScaleFactor(0.6)
                    .lineLimit(4)
                    .padding(10)
            }
        }
    }
}

// MARK: Bits

struct VerdictBadge: View {
    let review: Review
    var large = false

    var body: some View {
        Text(review.verdict.label)
            .font(.system(size: large ? 15 : 12.5, weight: .bold))
            .padding(.horizontal, large ? 14 : 10)
            .padding(.vertical, large ? 7 : 4)
            .foregroundStyle(review.pending == true ? Theme.verdict(review.verdict) : Theme.onGlow)
            .background {
                if review.pending == true {
                    Capsule().strokeBorder(Theme.verdict(review.verdict), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                } else {
                    Capsule().fill(Theme.verdict(review.verdict))
                }
            }
            .accessibilityLabel("\(review.verdict.label)\(review.again ? ", would watch again" : "")")
    }
}

/// A toggle chip, optionally tinted (genres use their colour).
struct Chip: View {
    let label: String
    var on = false
    var tint: Color = Theme.accent
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13.5, weight: .semibold))
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .foregroundStyle(on ? .white : Color.white.opacity(0.85))
                .background(Capsule().fill(on ? tint.opacity(0.35) : Color.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(on ? tint : Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Lays children out left to right, wrapping onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                y += line + spacing
                x = 0
                line = 0
            }
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += line + spacing
                x = bounds.minX
                line = 0
            }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }
}

struct EmptyState: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 30)).foregroundStyle(Theme.accentText)
            Text(title).font(.system(size: 19, weight: .bold))
            Text(message).font(.system(size: 14)).foregroundStyle(Theme.text2).multilineTextAlignment(.center).frame(maxWidth: 300)
        }
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }
}
