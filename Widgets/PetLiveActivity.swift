import ActivityKit
import PetCore
import PetCoreUI
import SwiftUI
import WidgetKit

/// The pet's Live Activity: Dynamic Island (compact, minimal, expanded),
/// Lock Screen, StandBy and the small family (Apple Watch / CarPlay).
struct PetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PetActivityAttributes.self) { context in
            Group {
                if context.attributes.lab?.hasSuffix("islandonly") == true {
                    EmptyView()
                } else {
                    LockScreenSlot(model: WidgetPerf.model(context.attributes, context.state, isStale: context.isStale,
                                                           slot: "lock"))
                }
            }
                .activityBackgroundTint(Color(hex: 0xFFEAF3))
                .activitySystemActionForegroundColor(Theme.plum)
        } dynamicIsland: { context in
            let model = WidgetPerf.model(context.attributes, context.state, isStale: context.isStale, slot: "island")
            if context.attributes.lab?.hasSuffix("lockonly") == true {
                return DynamicIsland {
                    DynamicIslandExpandedRegion(.center) { EmptyView() }
                } compactLeading: { EmptyView() } compactTrailing: { EmptyView() } minimal: { EmptyView() }
            }
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandExpandedLeading(model)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandExpandedTrailing(model)
                }
                DynamicIslandExpandedRegion(.center) {
                    IslandExpandedCenter(model)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandExpandedBottom(model)
                }
            } compactLeading: {
                if context.attributes.fpsProbe == true {
                    FpsProbeLeading(epoch: context.state.epoch)
                } else if context.attributes.geometryProbe != true {
                    CompactLeadingSlot(model: model)
                }
            } compactTrailing: {
                if context.attributes.fpsProbe == true {
                    FpsProbeTrailing(epoch: context.state.epoch)
                } else if context.attributes.geometryProbe != true {
                    CompactTrailingSlot(model: model)
                }
            } minimal: {
                MinimalSlot(model: model)
            }
            .keylineTint(Theme.pink)
            .widgetURL(URL(string: "isolina://pet"))
        }
        .supplementalActivityFamilies([.small])
    }
}

struct LockScreenSlot: View {
    let model: PetIslandModel
    @Environment(\.activityFamily) private var family
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    var body: some View {
        PetLockScreenView(model, showsBackground: showsBackground, compactFamily: family == .small)
    }
}

// MARK: - Limited width (iOS 27: landscape, several activities...): 28 pt circle.

struct CompactLeadingSlot: View {
    let model: PetIslandModel

    var body: some View {
        if #available(iOS 27.0, *) {
            LimitedWidthAware(model: model, slot: .leading)
        } else {
            IslandCompactLeading(model)
        }
    }
}

struct CompactTrailingSlot: View {
    let model: PetIslandModel

    var body: some View {
        if #available(iOS 27.0, *) {
            LimitedWidthAware(model: model, slot: .trailing)
        } else {
            IslandCompactTrailing(model)
        }
    }
}

struct MinimalSlot: View {
    let model: PetIslandModel

    var body: some View {
        if #available(iOS 27.0, *) {
            LimitedWidthAware(model: model, slot: .minimal)
        } else {
            IslandMinimal(model)
        }
    }
}

@available(iOS 27.0, *)
struct LimitedWidthAware: View {
    enum Slot { case leading, trailing, minimal }

    let model: PetIslandModel
    let slot: Slot
    @Environment(\.isDynamicIslandLimitedInWidth) private var limited

    var body: some View {
        switch slot {
        case .leading:
            if limited { IslandMinimal(model, limitedWidth: true) } else { IslandCompactLeading(model) }
        case .trailing:
            if limited { EmptyView() } else { IslandCompactTrailing(model) }
        case .minimal:
            IslandMinimal(model, limitedWidth: limited)
        }
    }
}
