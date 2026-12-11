import PetCore
import PetCoreUI
import SwiftUI

/// Soft pastel background of every screen.
struct CandyBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            if colorScheme == .dark { Theme.candyNight } else { Theme.candy }
            Circle()
                .fill(Theme.lilac.opacity(colorScheme == .dark ? 0.18 : 0.28))
                .frame(width: 320)
                .blur(radius: 60)
                .offset(x: 140, y: -260)
            Circle()
                .fill(Theme.pink.opacity(colorScheme == .dark ? 0.16 : 0.35))
                .frame(width: 280)
                .blur(radius: 70)
                .offset(x: -150, y: 220)
        }
        .ignoresSafeArea()
    }
}

/// Big rounded gradient button.
struct CandyButtonStyle: ButtonStyle {
    var colors: [Color] = [Theme.blush, Theme.lilac]

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)))
            .shadow(color: colors.first?.opacity(0.35) ?? .clear, radius: 12, y: 6)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Rounded translucent card.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(colorScheme == .dark ? Theme.nightSoft.opacity(0.7) : Color.white.opacity(0.7)))
    }
}

/// A heart that floats up and fades (pet cuddles).
struct HeartSpark: Identifiable {
    let id = UUID()
    let x: CGFloat
    let symbol: String
}

struct FloatingHeart: View {
    let spark: HeartSpark
    @State private var flying = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: spark.symbol)
            .font(.system(size: 22, weight: .bold))
            .foregroundStyle(Theme.rose)
            .offset(x: spark.x, y: flying && !reduceMotion ? -150 : -40)
            .scaleEffect(flying ? 1.3 : 0.5)
            .opacity(flying ? 0 : 1)
            .onAppear {
                withAnimation(.easeOut(duration: 1.3)) { flying = true }
            }
            .accessibilityHidden(true)
    }
}

extension PetArtwork {
    func images(_ kind: PetAnimationKind) -> [CGImage] {
        SpriteImage.cgImages(clip(kind).frames, palette: palette)
    }
}

/// Marks island drawings made by the app, as opposed to the real island.
struct PreviewBadge: View {
    var body: some View {
        Text("Preview")
            .font(.caption2.weight(.heavy))
            .textCase(.uppercase)
            .foregroundStyle(Theme.rose)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Theme.rose.opacity(0.14)))
    }
}
