import Foundation

extension PetAnimationClip {
    /// A clip whose frames are all the same pose would stand still in the app:
    /// it gets a blink (eyes closed for one step out of five). Other clips are
    /// returned as they are.
    public func livened(_ roles: StyleRoles) -> PetAnimationClip {
        guard let first = frames.first, Set(frames).count <= 1 else { return self }
        let closed = first.blinked(roles)
        guard closed != first else { return self }
        return PetAnimationClip(kind: kind, frames: [first, first, first, first, closed], face: face, fps: fps)
    }
}

extension PixelSprite {
    /// Eyes closed: the eye (and its shine) painted with fur, a line of
    /// outline where the bottom of each eye was.
    public func blinked(_ roles: StyleRoles) -> PixelSprite {
        var out = self
        let eye = UInt8(clamping: roles.eye), shine = UInt8(clamping: roles.shine)
        let fur = UInt8(clamping: roles.fur), outline = UInt8(clamping: roles.outline)
        func isEye(_ x: Int, _ y: Int) -> Bool { self[x, y] == eye || self[x, y] == shine }
        for y in 0..<height {
            for x in 0..<width where isEye(x, y) {
                out[x, y] = isEye(x, y + 1) ? fur : outline
            }
        }
        return out
    }
}
