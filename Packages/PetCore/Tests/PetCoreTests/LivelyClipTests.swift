import Testing
@testable import PetCore

struct LivelyClipTests {
    let roles = StyleRoles(outline: 1, fur: 2, eye: 3, shine: 4)

    func face() -> PixelSprite {
        var s = PixelSprite(width: 8, height: 8)
        for y in 1..<7 { for x in 1..<7 { s[x, y] = 2 } }
        for y in 3...5 { s[2, y] = 3; s[5, y] = 3 }
        s[2, 3] = 4
        return s
    }

    @Test func stillClipGetsABlink() {
        let clip = PetAnimationClip(kind: .idle, frames: [face(), face()], face: PixelRect(x: 0, y: 0, width: 8, height: 8))
        let lively = clip.livened(roles)
        #expect(Set(lively.frames).count == 2)
        let closed = lively.frames.last!
        #expect(closed[2, 3] == 2 && closed[2, 5] == 1 && closed[5, 5] == 1)
    }

    @Test func livelyClipIsUnchanged() {
        var other = face()
        other[0, 0] = 1
        let clip = PetAnimationClip(kind: .idle, frames: [face(), other], face: PixelRect(x: 0, y: 0, width: 8, height: 8))
        #expect(clip.livened(roles) == clip)
    }
}
