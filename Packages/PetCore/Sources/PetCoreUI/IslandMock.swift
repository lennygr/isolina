import PetCore
import SwiftUI

/// Approximate drawings of the Dynamic Island / Lock Screen used by the
/// in-app previews and by the CI preview renderer. Sizes follow the HIG
/// specifications for 393 pt wide screens (iPhone 17 Pro is 402 pt).
public struct IslandMock: View {
    public enum Presentation: String, CaseIterable, Sendable {
        case compact, minimal, expanded, limitedWidth, lockScreen, standBy
    }

    let presentation: Presentation
    let model: PetIslandModel

    public init(_ presentation: Presentation, model: PetIslandModel) {
        self.presentation = presentation
        self.model = model
    }

    static let pillWidth: CGFloat = 126
    static let height: CGFloat = 36.67

    public var body: some View {
        switch presentation {
        case .compact:
            HStack(spacing: 0) {
                IslandCompactLeading(model)
                    .frame(width: 52.33, height: Self.height, alignment: .trailing)
                Color.black.frame(width: Self.pillWidth, height: Self.height)
                    .overlay(alignment: .trailing) { camera.padding(.trailing, 30) }
                IslandCompactTrailing(model)
                    .frame(width: 52.33, height: Self.height, alignment: .leading)
            }
            .padding(.horizontal, 8)
            .background(Capsule().fill(.black))
        case .minimal:
            HStack(spacing: 8) {
                Capsule().fill(.black).frame(width: Self.pillWidth, height: Self.height)
                    .overlay(alignment: .trailing) { camera.padding(.trailing, 30) }
                IslandMinimal(model)
                    .frame(width: Self.height + 4, height: Self.height)
                    .background(Capsule().fill(.black))
            }
        case .limitedWidth:
            HStack(spacing: 8) {
                IslandMinimal(model, limitedWidth: true)
                    .frame(width: 28, height: 28)
                    .padding(4)
                    .background(Circle().fill(.black))
                Capsule().fill(.black).frame(width: 90, height: Self.height)
            }
        case .expanded:
            VStack(spacing: 6) {
                HStack(alignment: .top) {
                    IslandExpandedLeading(model)
                    Spacer()
                    IslandExpandedTrailing(model)
                }
                .overlay(alignment: .top) {
                    VStack(spacing: 6) {
                        camera
                        IslandExpandedCenter(model)
                    }
                    .padding(.top, 4)
                }
                IslandExpandedBottom(model)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(width: 371)
            .background(RoundedRectangle(cornerRadius: 44, style: .continuous).fill(.black))
        case .lockScreen:
            PetLockScreenView(model)
                .frame(width: 371)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        case .standBy:
            PetLockScreenView(model, showsBackground: false)
                .frame(width: 371)
                .scaleEffect(2)
                .frame(width: 742, height: 260)
                .background(Color.black)
        }
    }

    private var camera: some View {
        Circle().fill(Color(white: 0.12)).frame(width: 11, height: 11)
    }
}
