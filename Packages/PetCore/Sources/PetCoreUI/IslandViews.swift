import Foundation
import PetCore
import SwiftUI

/// Everything the Live Activity presentations draw. Strings are already
/// localised by the caller (the widget / app own the String Catalog).
public struct PetIslandModel {
    public var name: String
    public var caption: String
    public var togetherLabel: String
    public var footnote: String?
    public var animation: PetAnimationKind
    public var mode: PetAnimationMode
    public var epoch: Date
    public var startedAt: Date
    public var isStale: Bool
    /// Diagnostics: draws the font check and live tests under the expanded island.
    public var showsDebug: Bool
    public var body: [CGImage]
    public var face: [CGImage]
    public var badge: [CGImage]
    public var bodyPixels: PixelSize
    public var facePixels: PixelSize
    public var badgePixels: PixelSize
    /// Frames per second of `body` and `face`.
    public var fps: Int

    public init(artwork: PetArtwork, animation: PetAnimationKind, name: String, caption: String,
                togetherLabel: String, footnote: String? = nil, mode: PetAnimationMode, epoch: Date,
                startedAt: Date, isStale: Bool = false, showsDebug: Bool = false,
                style: PetRenderStyle = .pixelKawaii, images: (body: [CGImage], face: [CGImage])? = nil) {
        let clip = artwork.clip(animation)
        self.name = name
        self.caption = caption
        self.togetherLabel = togetherLabel
        self.footnote = footnote
        self.animation = clip.kind
        self.mode = mode
        self.epoch = epoch.flooredToSecond
        self.startedAt = startedAt
        self.isStale = isStale
        self.showsDebug = showsDebug
        // `images`: the clip already drawn (the app caches them).
        let drawn = images ?? SpriteImage.clipImages(clip.frames, face: clip.face, palette: artwork.palette,
                                                     style: style, roles: artwork.roles)
        body = drawn.body
        face = drawn.face
        let badgeFrames = PetBadges.frames(animation.badge)
        badge = SpriteImage.cgImages(badgeFrames, palette: PetBadges.palette)
        bodyPixels = artwork.frameSize
        fps = clip.fps
        facePixels = PixelSize(width: clip.face.width, height: clip.face.height)
        badgePixels = PixelSize(width: badgeFrames.first?.width ?? 12, height: badgeFrames.first?.height ?? 12)
    }

    public func bodyInput(pointsPerPixel s: CGFloat) -> PetAnimationInput {
        PetAnimationInput(frames: body, size: CGSize(width: CGFloat(bodyPixels.width) * s,
                                                     height: CGFloat(bodyPixels.height) * s), epoch: epoch, fps: fps)
    }

    public func faceInput(pointsPerPixel s: CGFloat) -> PetAnimationInput {
        PetAnimationInput(frames: face, size: CGSize(width: CGFloat(facePixels.width) * s,
                                                     height: CGFloat(facePixels.height) * s), epoch: epoch, fps: fps)
    }

    public func badgeInput(pointsPerPixel s: CGFloat) -> PetAnimationInput {
        PetAnimationInput(frames: badge, size: CGSize(width: CGFloat(badgePixels.width) * s,
                                                      height: CGFloat(badgePixels.height) * s), epoch: epoch)
    }
}

// MARK: - Dynamic Island

/// Compact leading: the whole pet, leaning against the camera.
public struct IslandCompactLeading: View {
    let model: PetIslandModel
    public init(_ model: PetIslandModel) { self.model = model }

    public var body: some View {
        PetSpriteView(model.bodyInput(pointsPerPixel: 1), mode: model.mode)
            .accessibilityLabel(Text(verbatim: model.name))
    }
}

/// Compact trailing: a tiny animated badge (heart, zzz, sparkles...).
public struct IslandCompactTrailing: View {
    let model: PetIslandModel
    public init(_ model: PetIslandModel) { self.model = model }

    public var body: some View {
        PetSpriteView(model.badgeInput(pointsPerPixel: 2), mode: model.mode)
            .accessibilityLabel(Text(verbatim: model.caption))
    }
}

/// Minimal (several Live Activities) and limited width (28 pt circle): just the face.
public struct IslandMinimal: View {
    let model: PetIslandModel
    let limitedWidth: Bool
    public init(_ model: PetIslandModel, limitedWidth: Bool = false) {
        self.model = model
        self.limitedWidth = limitedWidth
    }

    public var body: some View {
        let input = model.faceInput(pointsPerPixel: limitedWidth ? 1 : 4.0 / 3.0)
        if MaskLab.options.contains("smin") {
            PixelImageView(input.frames.first, size: input.size)
                .accessibilityLabel(Text(verbatim: model.name))
        } else {
            PetSpriteView(input, mode: model.mode)
                .accessibilityLabel(Text(verbatim: model.name))
        }
    }
}

public struct IslandExpandedLeading: View {
    let model: PetIslandModel
    public init(_ model: PetIslandModel) { self.model = model }

    public var body: some View {
        PetSpriteView(model.bodyInput(pointsPerPixel: 2), mode: model.mode)
            .padding(.leading, 4)
            .accessibilityLabel(Text(verbatim: model.name))
    }
}

public struct IslandExpandedTrailing: View {
    let model: PetIslandModel
    public init(_ model: PetIslandModel) { self.model = model }

    public var body: some View {
        PetSpriteView(model.badgeInput(pointsPerPixel: 3), mode: model.mode)
            .padding(.trailing, 4)
            .accessibilityHidden(true)
    }
}

public struct IslandExpandedCenter: View {
    let model: PetIslandModel
    public init(_ model: PetIslandModel) { self.model = model }

    public var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: model.name)
                .font(.system(.headline, design: MaskLab.design).weight(.bold))
                .foregroundStyle(Theme.pink)
            Text(verbatim: model.caption)
                .font(.system(.subheadline, design: MaskLab.design))
                .foregroundStyle(Theme.lavender.opacity(0.85))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

public struct IslandExpandedBottom: View {
    let model: PetIslandModel
    public init(_ model: PetIslandModel) { self.model = model }

    public var body: some View {
        VStack(spacing: 2) {
            TogetherRow(model: model, tint: Theme.blush)
            if let footnote = model.footnote {
                Text(verbatim: footnote)
                    .font(.system(.caption2, design: MaskLab.design))
                    .foregroundStyle(Theme.sky.opacity(0.8))
            }
            if model.showsDebug {
                PulseDebugRow(epoch: model.epoch)
            }
        }
    }
}

/// Diagnostics under the expanded island: whether the process drawing the
/// Live Activity has the pulse fonts, and four live tests that should all
/// blink once a second. A: `Text(timerInterval:)` + pulse font, no mask.
/// B: `Text(date, style: .timer)` + pulse font, no mask. C: mask version 1.
/// D: current mask.
public struct PulseDebugRow: View {
    let epoch: Date

    public init(epoch: Date) { self.epoch = epoch }

    public var body: some View {
        let check = PulseFonts.check(period: 2)
        let side: CGFloat = 14
        let start = epoch.flooredToSecond.addingTimeInterval(-60)
        if MaskLab.options.contains("trim") {
            HStack(spacing: 6) {
                Text(verbatim: check.isAvailable ? "font ✓" : "font ✗ \(check.resolved)")
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Theme.pink.frame(width: side, height: side)
                    .mask { PulseMask(start: start, period: 2).frame(width: side, height: side) }
            }
            .font(.system(size: 9, weight: .semibold, design: MaskLab.design))
            .foregroundStyle(Theme.sky)
        } else {
        HStack(spacing: 6) {
            Text(verbatim: check.isAvailable ? "font ✓" : "font ✗ \(check.resolved)")
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            box("A", side: side) {
                timerCell(side: side) {
                    Text(timerInterval: start...start.addingTimeInterval(TimerMaskSchedule.timerSpan), countsDown: false)
                        .font(.custom(check.requested, fixedSize: side))
                }
            }
            box("B", side: side) {
                timerCell(side: side) {
                    Text(start, style: .timer)
                        .font(.custom(check.requested, fixedSize: side))
                }
            }
            box("C", side: side) {
                Theme.pink.frame(width: side, height: side)
                    .mask { LegacyPulseMask(start: start, period: 2, cell: side) }
            }
            box("D", side: side) {
                Theme.pink.frame(width: side, height: side)
                    .mask { PulseMask(start: start, period: 2).frame(width: side, height: side) }
            }
        }
        .font(.system(size: 9, weight: .semibold, design: .monospaced))
        .foregroundStyle(Theme.sky)
        }
    }

    /// Same layout as `PulseMask`, with the timer drawn as content.
    private func timerCell<T: View>(side: CGFloat, @ViewBuilder text: () -> T) -> some View {
        let label = text()
        return GeometryReader { _ in
            label
                .frame(width: side * 9, height: side, alignment: .trailing)
                .multilineTextAlignment(.trailing)
                .offset(x: -side * 8)
        }
        .frame(width: side, height: side)
        .clipped()
    }

    private func box<Content: View>(_ label: String, side: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 1) {
            content()
                .foregroundStyle(Theme.pink)
                .frame(width: side, height: side)
                .overlay(Rectangle().stroke(Theme.sky.opacity(0.6), lineWidth: 0.5))
            Text(verbatim: label)
        }
    }
}

/// "Together for 1:23:45": a live timer from the start of the activity.
struct TogetherRow: View {
    let model: PetIslandModel
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            if !MaskLab.options.contains("nosym") {
                Image(systemName: "heart.fill")
                    .font(.system(size: 10, weight: .bold))
            }
            Text(verbatim: model.togetherLabel)
            Text(timerInterval: model.startedAt...model.startedAt.addingTimeInterval(TimerMaskSchedule.timerSpan),
                 countsDown: false)
                .monospacedDigit()
                .frame(maxWidth: 64, alignment: .leading)
        }
        .font(.system(.caption, design: MaskLab.design).weight(.semibold))
        .foregroundStyle(tint)
        .lineLimit(1)
    }
}

// MARK: - Lock Screen / StandBy

public struct PetLockScreenView: View {
    let model: PetIslandModel
    let showsBackground: Bool
    let compactFamily: Bool
    @Environment(\.colorScheme) private var colorScheme

    /// - Parameters:
    ///   - showsBackground: false in StandBy (black background, scaled 2x by the system).
    ///   - compactFamily: Apple Watch Smart Stack / CarPlay (`.small` family).
    public init(_ model: PetIslandModel, showsBackground: Bool = true, compactFamily: Bool = false) {
        self.model = model
        self.showsBackground = showsBackground
        self.compactFamily = compactFamily
    }

    private var dark: Bool { colorScheme == .dark || !showsBackground }

    public var body: some View {
        if compactFamily {
            HStack(spacing: 8) {
                PetSpriteView(model.bodyInput(pointsPerPixel: 1.5), mode: model.mode)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: model.name).font(.system(.headline, design: MaskLab.design).weight(.bold))
                    Text(verbatim: model.caption).font(.system(.caption, design: MaskLab.design))
                }
                .foregroundStyle(Theme.pink)
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(10)
        } else {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(dark ? AnyShapeStyle(Theme.nightSoft.opacity(0.9)) : AnyShapeStyle(Theme.glow))
                        .frame(width: 84, height: 84)
                    PetSpriteView(model.bodyInput(pointsPerPixel: 2), mode: model.mode)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: model.name)
                        .font(.system(.title3, design: MaskLab.design).weight(.heavy))
                        .foregroundStyle(dark ? Theme.pink : Theme.plum)
                    Text(verbatim: model.caption)
                        .font(.system(.subheadline, design: MaskLab.design).weight(.medium))
                        .foregroundStyle(dark ? Theme.lavender.opacity(0.85) : Theme.plum.opacity(0.72))
                    TogetherRow(model: model, tint: dark ? Theme.blush : Theme.rose)
                        .padding(.top, 2)
                    if let footnote = model.footnote {
                        Text(verbatim: footnote)
                            .font(.system(.caption2, design: MaskLab.design))
                            .foregroundStyle(dark ? Theme.sky : Theme.plum.opacity(0.6))
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                PetSpriteView(model.badgeInput(pointsPerPixel: 3), mode: model.mode)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .background {
                if showsBackground {
                    ZStack {
                        (dark ? Theme.candyNight : Theme.candy)
                        if !MaskLab.options.contains("nosym") {
                            Sparkles(color: dark ? Theme.lilac.opacity(0.35) : Color.white.opacity(0.8))
                        }
                    }
                }
            }
        }
    }
}

/// A few static twinkles for the lock screen background.
struct Sparkles: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let pts: [(CGFloat, CGFloat, CGFloat)] = [(0.62, 0.18, 7), (0.78, 0.78, 5), (0.93, 0.32, 4),
                                                      (0.52, 0.86, 4), (0.36, 0.12, 3)]
            ForEach(0..<pts.count, id: \.self) { i in
                Image(systemName: "sparkle")
                    .font(.system(size: pts[i].2 * 2))
                    .foregroundStyle(color)
                    .position(x: geo.size.width * pts[i].0, y: geo.size.height * pts[i].1)
            }
        }
        .accessibilityHidden(true)
    }
}
