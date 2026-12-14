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
    /// A pixel heart for "Together" (not an SF Symbol: the widget loads no symbol catalog).
    public var heart: CGImage?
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
        heart = PetBadges.frames(.heart).last.flatMap { SpriteImage.cgImage($0, palette: PetBadges.palette) }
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
        PetSpriteView(model.faceInput(pointsPerPixel: limitedWidth ? 1 : 4.0 / 3.0), mode: model.mode)
            .accessibilityLabel(Text(verbatim: model.name))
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
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(Theme.pink)
            Text(verbatim: model.caption)
                .font(.system(.subheadline, design: .rounded))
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
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(Theme.sky.opacity(0.8))
            }
            if model.showsDebug {
                PulseDebugRow(epoch: model.epoch)
            }
        }
    }
}

/// Diagnostics under the expanded island: whether the process drawing the
/// Live Activity has the pulse fonts, and test D, the current mask, which
/// should blink once a second. Kept small: every live timer costs widget
/// memory (the other tests are in the app's Diagnostics).
public struct PulseDebugRow: View {
    let epoch: Date

    public init(epoch: Date) { self.epoch = epoch }

    public var body: some View {
        let check = PulseFonts.check(period: 2)
        let side: CGFloat = 14
        let start = epoch.flooredToSecond.addingTimeInterval(-60)
        HStack(spacing: 6) {
            Text(verbatim: check.isAvailable ? "font ✓" : "font ✗ \(check.resolved)")
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            VStack(spacing: 1) {
                Theme.pink.frame(width: side, height: side)
                    .mask { PulseMask(start: start, period: 2).frame(width: side, height: side) }
                    .overlay(Rectangle().stroke(Theme.sky.opacity(0.6), lineWidth: 0.5))
                Text(verbatim: "D")
            }
        }
        .font(.system(size: 9, weight: .semibold, design: .rounded))
        .foregroundStyle(Theme.sky)
    }
}

/// "Together for 1:23:45": a live timer from the start of the activity.
struct TogetherRow: View {
    let model: PetIslandModel
    let tint: Color

    var body: some View {
        HStack(spacing: 3) {
            PixelImageView(model.heart, size: CGSize(width: 12, height: 12))
            Text(verbatim: model.togetherLabel)
            Text(timerInterval: model.startedAt...model.startedAt.addingTimeInterval(TimerMaskSchedule.timerSpan),
                 countsDown: false)
                .monospacedDigit()
                .frame(maxWidth: 64, alignment: .leading)
        }
        .font(.system(.caption, design: .rounded).weight(.semibold))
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
                    Text(verbatim: model.name).font(.system(.headline, design: .rounded).weight(.bold))
                    Text(verbatim: model.caption).font(.system(.caption, design: .rounded))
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
                        .font(.system(.title3, design: .rounded).weight(.heavy))
                        .foregroundStyle(dark ? Theme.pink : Theme.plum)
                    Text(verbatim: model.caption)
                        .font(.system(.subheadline, design: .rounded).weight(.medium))
                        .foregroundStyle(dark ? Theme.lavender.opacity(0.85) : Theme.plum.opacity(0.72))
                    TogetherRow(model: model, tint: dark ? Theme.blush : Theme.rose)
                        .padding(.top, 2)
                    if let footnote = model.footnote {
                        Text(verbatim: footnote)
                            .font(.system(.caption2, design: .rounded))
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
                        Sparkles(color: dark ? Theme.lilac.opacity(0.35) : Color.white.opacity(0.8))
                    }
                }
            }
        }
    }
}

/// A few static twinkles for the lock screen background (drawn shapes, not
/// SF Symbols: the widget loads no symbol catalog).
struct Sparkles: View {
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let pts: [(CGFloat, CGFloat, CGFloat)] = [(0.62, 0.18, 7), (0.78, 0.78, 5), (0.93, 0.32, 4),
                                                      (0.52, 0.86, 4), (0.36, 0.12, 3)]
            ForEach(0..<pts.count, id: \.self) { i in
                SparkleShape()
                    .fill(color)
                    .frame(width: pts[i].2 * 2, height: pts[i].2 * 2)
                    .position(x: geo.size.width * pts[i].0, y: geo.size.height * pts[i].1)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A four-pointed twinkle with curved sides.
struct SparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width / 2, ry = rect.height / 2
        // Control points a little off the centre: plump, not needle-thin, arms.
        let k: CGFloat = 0.18
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y - ry))
        path.addQuadCurve(to: CGPoint(x: c.x + rx, y: c.y), control: CGPoint(x: c.x + rx * k, y: c.y - ry * k))
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + ry), control: CGPoint(x: c.x + rx * k, y: c.y + ry * k))
        path.addQuadCurve(to: CGPoint(x: c.x - rx, y: c.y), control: CGPoint(x: c.x - rx * k, y: c.y + ry * k))
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - ry), control: CGPoint(x: c.x - rx * k, y: c.y - ry * k))
        path.closeSubpath()
        return path
    }
}
