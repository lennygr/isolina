import PetCore
import PetCoreUI
import SwiftUI
import WidgetKit

/// One moment of a Home / Lock Screen widget.
struct PetWidgetEntry: TimelineEntry {
    var date: Date
    var pet: PetPayload
    var mode: PetAnimationMode
    var step: WidgetStep
    /// The routine's next change (Medium).
    var next: WidgetStep?
    /// Today's diary (Large).
    var diary: [DayDiary.Entry] = []
    var cuddled = false
    /// Diagnostics, when chosen in the widget's settings: where the pet came from.
    var source: String? = nil

    var animation: PetAnimationKind { cuddled ? .love : step.animation }

    var caption: String {
        if cuddled { return PetText.caption(.love) }
        if step.mood != nil || step.reason == .idle { return PetText.caption(step.animation) }
        return PetText.caption(step.activity)
    }

    var reason: String? {
        cuddled || step.reason == .idle || step.quiet == true ? nil : DayTexts.reason(step.reason)
    }

    /// The same mask engine and drawings as the island (the pet's clip only).
    func model() -> PetIslandModel {
        let attributes = PetActivityAttributes(petID: pet.id, petName: pet.name, petVersion: 1, startedAt: date,
                                               channel: .auto, art: nil, showsDiagnostics: false)
        let dressed = !cuddled && step.mood == nil && step.reason != .idle
        let state = PetActivityAttributes.ContentState(animation: animation, mode: mode, epoch: date, pet: pet,
                                                       activity: dressed ? step.activity : nil,
                                                       wear: step.wear.isEmpty ? nil : step.wear)
        return PetIslandModel(attributes: attributes, state: state, isStale: false)
    }

    /// The timeline from the app's file: now, then every change of the
    /// routine, a cuddle shown for a minute.
    static func timeline(_ s: WidgetSnapshot, petID: String?, now: Date = .now,
                         cuddledAt: Date? = WidgetCuddle.last) -> [PetWidgetEntry] {
        let pet = s.pet(id: petID == PetWidgetEntity.activeID ? nil : petID)
        let steps = WidgetPlan.steps(s, from: now)
        var entries: [PetWidgetEntry] = []
        for (i, step) in steps.enumerated() {
            entries.append(PetWidgetEntry(date: step.at, pet: pet, mode: s.mode, step: step,
                                          next: i + 1 < steps.count ? steps[i + 1] : nil,
                                          diary: WidgetPlan.diary(s, at: step.at)))
        }
        if let cuddledAt, now.timeIntervalSince(cuddledAt) < WidgetCuddle.lasts, var first = entries.first {
            first.cuddled = true
            entries.insert(first, at: 0)
            entries[1].date = cuddledAt.addingTimeInterval(WidgetCuddle.lasts)
            if entries.count > 2, entries[2].date <= entries[1].date { entries.remove(at: 1) }
        }
        return entries
    }
}

/// Every family: Home Screen (small, medium, large), Lock Screen
/// (circular, rectangular, inline) and StandBy (the small one, full screen).
struct PetHomeWidgetView: View {
    let entry: PetWidgetEntry
    /// The app's widget gallery (CI screenshots): the family and StandBy to draw.
    var forcedFamily: WidgetFamily? = nil
    var forcedStandBy = false
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    private var shown: WidgetFamily { forcedFamily ?? family }
    private var standBy: Bool { forcedStandBy || !showsBackground }

    /// Lock Screen and tinted Home Screen: no colours of our own.
    private var tinted: Bool { renderingMode != .fullColor }

    var body: some View {
        let model = entry.model()
        Group {
            switch shown {
            case .accessoryCircular: circular(model)
            case .accessoryRectangular: rectangular(model)
            case .accessoryInline: Text(verbatim: "\(entry.pet.name) · \(entry.caption)")
            case .systemMedium: medium(model)
            case .systemLarge, .systemExtraLarge: large(model)
            default: small(model)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let source = entry.source, !shown.isAccessory {
                Text(verbatim: source)
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("widget.source")
            }
        }
        .containerBackground(for: .widget) {
            if shown.isAccessory {
                Color.clear
            } else if tinted {
                Color.clear
            } else {
                Theme.candy
            }
        }
        .widgetURL(URL(string: "isolina://pet"))
    }

    // MARK: Pet

    /// Points per pixel so the pet fits `side` points.
    private func scale(_ model: PetIslandModel, _ side: CGFloat) -> CGFloat {
        max(1, (side / CGFloat(max(model.bodyPixels.width, model.bodyPixels.height))).rounded(.down))
    }

    private func pet(_ model: PetIslandModel, side: CGFloat) -> some View {
        PetSpriteView(model.bodyInput(pointsPerPixel: scale(model, side)), mode: model.mode)
            .accessibilityLabel(Text(verbatim: model.name))
    }

    private var name: some View {
        Text(verbatim: entry.pet.name)
            .font(.system(.headline, design: .rounded).weight(.heavy))
            .foregroundStyle(tinted ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.plum))
            .widgetAccentable()
            .lineLimit(1)
    }

    private var caption: some View {
        Text(verbatim: entry.caption)
            .font(.system(.caption, design: .rounded).weight(.semibold))
            .foregroundStyle(tinted ? AnyShapeStyle(.secondary) : AnyShapeStyle(Theme.plum.opacity(0.75)))
            .lineLimit(2)
            .minimumScaleFactor(0.8)
    }

    private var cuddle: some View {
        Button(intent: CuddlePetIntent()) {
            Text("♥ Cuddle")
                .font(.system(.caption, design: .rounded).weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
        }
        .buttonStyle(.plain)
        .foregroundStyle(tinted ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.white))
        .background(tinted ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Theme.rose), in: Capsule())
        .widgetAccentable()
        .accessibilityIdentifier("widget.cuddle")
    }

    // MARK: Families

    @ViewBuilder
    private func small(_ model: PetIslandModel) -> some View {
        if standBy {
            // StandBy: a big pet on black.
            pet(model, side: 140)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 4) {
                pet(model, side: 84)
                    .frame(maxHeight: .infinity)
                name
                caption
            }
            .multilineTextAlignment(.center)
        }
    }

    private func medium(_ model: PetIslandModel) -> some View {
        HStack(spacing: 12) {
            pet(model, side: 110)
                .frame(width: 120)
            VStack(alignment: .leading, spacing: 4) {
                name
                caption
                if let reason = entry.reason {
                    Text(verbatim: reason)
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let next = entry.next {
                    Text("Then at \(next.at.formatted(date: .omitted, time: .shortened)): \(next.mood.map { PetText.caption($0) } ?? PetText.caption(next.activity))")
                        .font(.system(.caption2, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                cuddle
            }
            Spacer(minLength: 0)
        }
    }

    private func large(_ model: PetIslandModel) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                pet(model, side: 96)
                VStack(alignment: .leading, spacing: 4) {
                    name
                    caption
                    cuddle
                }
                Spacer(minLength: 0)
            }
            Text("Today with \(entry.pet.name)")
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .widgetAccentable()
            let rows = Array(entry.diary.suffix(7))
            if rows.isEmpty {
                Text("The diary fills up as the day goes by.")
                    .font(.system(.caption, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            ForEach(rows, id: \.at) { row in
                HStack(spacing: 8) {
                    Text(row.at.formatted(date: .omitted, time: .shortened))
                        .font(.system(.caption, design: .rounded).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 52, alignment: .leading)
                    Text(verbatim: PetText.caption(row.activity))
                        .font(.system(.caption, design: .rounded).weight(.semibold))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func circular(_ model: PetIslandModel) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            PetSpriteView(model.faceInput(pointsPerPixel: max(1, (40 / CGFloat(max(model.facePixels.width, model.facePixels.height))).rounded(.down))),
                          mode: model.mode)
                .accessibilityLabel(Text(verbatim: model.name))
        }
    }

    private func rectangular(_ model: PetIslandModel) -> some View {
        HStack(spacing: 6) {
            pet(model, side: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: entry.pet.name)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .widgetAccentable()
                Text(verbatim: entry.caption)
                    .font(.system(.caption, design: .rounded))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
    }
}

extension WidgetFamily {
    var isAccessory: Bool { self == .accessoryCircular || self == .accessoryRectangular || self == .accessoryInline }
}
