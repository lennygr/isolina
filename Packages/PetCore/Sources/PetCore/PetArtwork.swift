import Foundation

/// One animation: `fps` frames per second of the cycle.
public struct PetAnimationClip: Hashable, Sendable {
    public let kind: PetAnimationKind
    /// One frame per step; the Live Activity plays `fps` steps per second.
    public let frames: [PixelSprite]
    /// Region of the frames that shows the face (minimal presentation).
    public let face: PixelRect
    /// 1, or `TimerMaskSchedule.fastRate`: 4 frames for every second of the cycle.
    public let fps: Int

    public init(kind: PetAnimationKind, frames: [PixelSprite], face: PixelRect, fps: Int = 1) {
        self.kind = kind
        self.frames = frames
        self.face = face
        self.fps = max(1, fps)
    }

    public var cycleSeconds: Int { frames.count / fps }
    public var faceFrames: [PixelSprite] { frames.map { $0.cropped(to: face) } }
}

/// Everything needed to draw a pet.
public struct PetArtwork: Hashable, Sendable {
    public let palette: [RGBA]
    public let frameSize: PixelSize
    public let clips: [PetAnimationKind: PetAnimationClip]
    /// Which palette indices the render styles treat as outline, fur, eyes and shine.
    public var roles: StyleRoles = .rig

    public init(palette: [RGBA], frameSize: PixelSize, clips: [PetAnimationKind: PetAnimationClip]) {
        self.palette = palette
        self.frameSize = frameSize
        self.clips = clips
    }

    /// The clip for `kind`, falling back to idle (and then to any clip).
    public func clip(_ kind: PetAnimationKind) -> PetAnimationClip {
        if let c = clips[kind] { return c }
        if let c = clips[.idle] { return c }
        if let c = clips.values.sorted(by: { $0.kind.rawValue < $1.kind.rawValue }).first { return c }
        let empty = PixelSprite(width: frameSize.width, height: frameSize.height)
        return PetAnimationClip(kind: .idle, frames: [empty],
                                face: PixelRect(x: 0, y: 0, width: frameSize.width, height: frameSize.height))
    }

    public var availableAnimations: [PetAnimationKind] {
        PetAnimationKind.allCases.filter { clips[$0] != nil }
    }
}

extension PetArtwork {
    /// Builds an artwork from a generated pixel-art sheet.
    /// With `fast`, the clips drawn at 4 fps replace their 1 fps version.
    public init(sheet: PixelArtSheet, fast: Bool = true) {
        var clips: [PetAnimationKind: PetAnimationClip] = [:]
        let blank = PixelSprite(width: sheet.frameSize.width, height: sheet.frameSize.height)
        for (name, slow) in sheet.clips {
            guard let kind = PetAnimationKind(rawValue: name) else { continue }
            let quick = fast ? sheet.fastClips[name] : nil
            let clip = quick ?? slow
            let frames = clip.steps.map { sheet.frames[$0] ?? blank }
            clips[kind] = PetAnimationClip(kind: kind, frames: frames, face: clip.face,
                                           fps: quick == nil ? 1 : TimerMaskSchedule.fastRate)
        }
        self.init(palette: sheet.palette, frameSize: sheet.frameSize, clips: clips)
    }
}

extension PetArtwork {
    /// The lively animations: 8 steps at 4 fps in the app, 4 of them at 2 fps in the island.
    public static let livelyKinds: Set<PetAnimationKind> = [.eat, .run, .happy, .love, .dance, .wave]
    /// The calm ones with a 4 fps version (20 steps), only with `calmFast`.
    public static let calmFastKinds: Set<PetAnimationKind> = [.idle, .blink, .sleep]

    /// A pet drawn by hand (Nuvola, Achille, Leo), at the same frame rates as
    /// every other pet: lively clips at 4 fps (`slow`: 2 fps with 4 of their 8
    /// poses, as `PixelPetRig.slowFrames`), calm ones at 4 fps only with
    /// `calmFast`, tired and stretch always at 1 fps; every clip at 1 fps
    /// without `fast`. `kinds`: only those clips (the widget prepares the one shown).
    public init(handDrawn sheet: PixelArtSheet, roles: StyleRoles, fast: Bool = true, calmFast: Bool = false,
                slow: Bool = false, kinds: Set<PetAnimationKind>? = nil) {
        var clips: [PetAnimationKind: PetAnimationClip] = [:]
        let blank = PixelSprite(width: sheet.frameSize.width, height: sheet.frameSize.height)
        for (name, oneFps) in sheet.clips {
            guard let kind = PetAnimationKind(rawValue: name), kinds?.contains(kind) ?? true else { continue }
            let lively = Self.livelyKinds.contains(kind)
            let wantsFast = fast && (lively || (calmFast && Self.calmFastKinds.contains(kind)))
            if wantsFast, let quick = sheet.fastClips[name] {
                var steps = quick.steps
                var fps = TimerMaskSchedule.fastRate
                if slow, lively, steps.count == 8 {
                    steps = PixelPetRig.slowFrames(kind).map { steps[$0] }
                    fps = TimerMaskSchedule.islandFastRate
                }
                clips[kind] = PetAnimationClip(kind: kind, frames: steps.map { sheet.frames[$0] ?? blank },
                                               face: quick.face, fps: fps)
            } else {
                clips[kind] = PetAnimationClip(kind: kind, frames: oneFps.steps.map { sheet.frames[$0] ?? blank },
                                               face: oneFps.face)
            }
        }
        self.init(palette: sheet.palette, frameSize: sheet.frameSize, clips: clips)
        self.roles = roles
    }
}

/// Generic badge animations.
public enum PetBadges {
    public static var palette: [RGBA] { BuiltInArt.badges.palette }

    public static func frames(_ kind: PetBadgeKind) -> [PixelSprite] {
        let sheet = BuiltInArt.badges
        let names = sheet.clips[kind.rawValue] ?? sheet.clips[PetBadgeKind.heart.rawValue] ?? []
        let blank = PixelSprite(width: sheet.size.width, height: sheet.size.height)
        let frames = names.map { sheet.frames[$0] ?? blank }
        return frames.isEmpty ? [blank] : frames
    }
}
