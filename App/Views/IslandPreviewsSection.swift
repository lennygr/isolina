import PetCore
import PetCoreUI
import SwiftUI

/// Every Live Activity presentation, drawn in the app with the real animator.
struct IslandPreviewsSection: View {
    let model: PetIslandModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("How it looks")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.plum)
                PreviewBadge()
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 18) {
                    preview(.compact) { Text("Dynamic Island") }
                    preview(.minimal) { Text("With other activities") }
                    preview(.limitedWidth) { Text("Narrow island") }
                    preview(.expanded) { Text("Long press") }
                    preview(.lockScreen) { Text("Lock Screen") }
                    standBy
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func preview<Title: View>(_ presentation: IslandMock.Presentation,
                                      @ViewBuilder title: () -> Title) -> some View {
        VStack(spacing: 8) {
            IslandMock(presentation, model: model)
            title()
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.plum.opacity(0.7))
        }
    }

    private var standBy: some View {
        VStack(spacing: 8) {
            IslandMock(.standBy, model: model)
                .scaleEffect(0.5)
                .frame(width: 371, height: 130)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text("StandBy")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.plum.opacity(0.7))
        }
    }
}
