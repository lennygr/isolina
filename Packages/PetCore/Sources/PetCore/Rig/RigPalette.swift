import Foundation

/// Palette slots of a rig pet, and the colours derived from a recipe.
/// Mirrors `Recipe.palette()` in `Tools/art/rig.py`.
enum RigPalette {
    static let clear: UInt8 = 0
    static let out: UInt8 = 1
    static let fur: UInt8 = 2
    static let furShade: UInt8 = 3
    static let sec: UInt8 = 4
    static let secShade: UInt8 = 5
    static let acc: UInt8 = 6
    static let blush: UInt8 = 7
    static let eye: UInt8 = 8
    static let shine: UInt8 = 9
    static let nose: UInt8 = 10
    static let feat: UInt8 = 11
    static let featShade: UInt8 = 12
    static let item: UInt8 = 13
    static let itemShade: UInt8 = 14
    static let heart: UInt8 = 15
    static let spark: UInt8 = 16
    static let zzz: UInt8 = 17
    static let food: UInt8 = 18
    static let foodShade: UInt8 = 19
    static let count = 20

    static let glyphTable: [Character: UInt8] = [
        "o": out, "e": eye, "l": shine, "h": heart, "y": spark, "z": zzz, "c": blush, "n": nose,
        "w": fur, "s": furShade, "f": feat, "F": featShade, "i": item, "I": itemShade, "k": food,
        "K": foodShade, "a": acc, "b": sec, "B": secShade, "g": shine, "N": nose,
    ]

    /// Mixes two `0xRRGGBB` colours: `num/den` of `b`.
    static func mix(_ a: UInt32, _ b: UInt32, _ num: UInt32, _ den: UInt32) -> UInt32 {
        var out: UInt32 = 0
        for shift: UInt32 in [16, 8, 0] {
            let ca = (a >> shift) & 0xFF
            let cb = (b >> shift) & 0xFF
            out |= ((ca * (den - num) + cb * num) / den) << shift
        }
        return out
    }

    /// `0xRRGGBB` per slot (slot 0 unused).
    static func rgb(_ c: PetColors) -> [UInt32] {
        let outline = mix(mix(c.fur, 0x2E1F3A, 3, 4), c.eye, 1, 4)
        var rgb = [UInt32](repeating: 0, count: count)
        rgb[Int(out)] = outline
        rgb[Int(fur)] = c.fur
        rgb[Int(furShade)] = mix(c.fur, outline, 1, 6)
        rgb[Int(sec)] = c.secondary
        rgb[Int(secShade)] = mix(c.secondary, outline, 1, 6)
        rgb[Int(acc)] = c.accent
        rgb[Int(blush)] = mix(c.accent, 0xFF5C93, 1, 2)
        rgb[Int(eye)] = c.eye
        rgb[Int(shine)] = 0xFFFFFF
        rgb[Int(nose)] = 0xEA6F92
        rgb[Int(feat)] = c.feature
        rgb[Int(featShade)] = mix(c.feature, outline, 1, 4)
        rgb[Int(item)] = c.item
        rgb[Int(itemShade)] = mix(c.item, outline, 1, 4)
        rgb[Int(heart)] = 0xFF6FA0
        rgb[Int(spark)] = 0xFFE28A
        rgb[Int(zzz)] = 0xA9D8FF
        rgb[Int(food)] = 0xFFB570
        rgb[Int(foodShade)] = 0xE07B5A
        return rgb
    }

    static func palette(_ c: PetColors) -> [RGBA] {
        rgb(c).enumerated().map { i, v in
            i == 0 ? .clear : RGBA(hex: v << 8 | 0xFF)
        }
    }
}
