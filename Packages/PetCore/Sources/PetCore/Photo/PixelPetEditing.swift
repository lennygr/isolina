import Foundation

/// "Touch up" for a pixel pet: brush and eraser on its 32 x 32 drawing,
/// palette colours, eye position, mirror and accessories.
extension PixelPet {
    /// Paints palette index `index` (0: eraser) at (x, y).
    public mutating func paint(x: Int, y: Int, index: UInt8) {
        guard var s = sprite, Int(index) <= colors.count, s[x, y] != index else { return }
        s[x, y] = index
        data = Self.encode(s)
    }

    /// Changes the colour of palette index `index` (1...colors.count).
    public mutating func setColor(_ index: UInt8, _ rgb: UInt32) {
        guard index >= 1, Int(index) <= colors.count else { return }
        colors[Int(index) - 1] = rgb & 0xFFFFFF
    }

    /// Moves both eyes by (dx, dy), staying on the drawing.
    public mutating func moveEyes(dx: Int, dy: Int) {
        let size = PixelPetRig.frameSize
        eyes = eyes.map {
            PixelPoint(x: max(0, min(size.width - eyeWidth, $0.x + dx)),
                       y: max(0, min(size.height - eyeHeight, $0.y + dy)))
        }
    }

    /// Flipped left to right (drawing, eyes and extra poses).
    public mutating func mirror() {
        let size = PixelPetRig.frameSize
        func flipped(_ s: PixelSprite) -> PixelSprite {
            var out = PixelSprite(width: s.width, height: s.height)
            for y in 0..<s.height {
                for x in 0..<s.width { out[s.width - 1 - x, y] = s[x, y] }
            }
            return out
        }
        guard let s = sprite else { return }
        data = Self.encode(flipped(s))
        eyes = eyes.map { PixelPoint(x: size.width - $0.x - eyeWidth, y: $0.y) }.sorted { $0.x < $1.x }
        for name in (poses ?? [:]).keys.sorted() {
            setPose(name, pose(name).map(flipped))
        }
    }

    /// Puts on or takes off an accessory.
    public mutating func toggle(_ accessory: PetAccessory) {
        var worn = accessories ?? []
        if let i = worn.firstIndex(of: accessory) {
            worn.remove(at: i)
        } else {
            worn.append(accessory)
        }
        accessories = worn.isEmpty ? nil : worn
    }

    /// The accessories offered in "Touch up".
    public static let wearable: [PetAccessory] = [.bow, .cap, .crown, .heartGlasses, .scarf]
}
