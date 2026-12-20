import Foundation

/// Achille (bulldog inglese) e Leo (bassotto a pelo lungo biondo): pet disegnati a mano
/// nel formato dei pet da foto (`PixelPet`), quindi animati da `PixelPetRig` con tutte
/// le 11 animazioni e disponibili in tutti e tre gli stili.
///
/// Disegno: 32 × 32, un carattere per pixel: "." trasparente, "1"…"9" e "a"…"c" gli
/// indici di `colors` (1 contorno, 2 pelo, poi gli altri; gli ultimi tre sono occhi,
/// luce degli occhi e guance, come vuole `PixelPet`). Gli occhi sono 2 × 3.
public enum HouseDogs {
    public static var all: [PetLibrary.CustomPet] { [achille, leo] }

    public static var achille: PetLibrary.CustomPet {
        // Ricetta: nome, specie e sosia di riserva se il disegno non si legge.
        let recipe = PetRecipe(name: "Achille", species: .dog, body: .chubby, ears: .bear, tail: .none,
                               eyes: .dot, cheeks: .blush, mouth: .wide, pattern: .mask,
                               colors: PetColors(fur: 0xDE9C5E, secondary: 0xFFF7EE, accent: 0x8A5638))
        let pixel = PixelPet(species: .dog,
                             colors: [0x4A3230, 0xDE9C5E, 0xBE7D45, 0xFFF7EE, 0xEADFD3, 0x5A4A4F, 0x86767A, 0xF2A2AA, 0x8A5638, 0x2A1E24, 0xFFFFFF, 0xFF9DB6],
                             sprite: sprite(achilleRows),
                             eyes: [PixelPoint(x: 9, y: 11), PixelPoint(x: 21, y: 11)], eyeWidth: 2)
        return PetLibrary.CustomPet(id: "custom-achille", recipe: recipe, pixel: pixel, created: created)
    }

    public static var leo: PetLibrary.CustomPet {
        let recipe = PetRecipe(name: "Leo", species: .dog, body: .slim, ears: .puppy, tail: .fluffy,
                               eyes: .big, cheeks: .blush, mouth: .cat, pattern: .plain,
                               colors: PetColors(fur: 0xF6DDB0, secondary: 0xEDBE84, accent: 0xFFB8B0))
        let pixel = PixelPet(species: .dog,
                             colors: [0x5A3B2C, 0xF6DDB0, 0xE6C28C, 0xFFF3DE, 0xEDBE84, 0xD9A36A, 0x2E2226, 0x2A1E24, 0xFFFFFF, 0xFF9DB6],
                             sprite: sprite(leoRows),
                             eyes: [PixelPoint(x: 6, y: 11), PixelPoint(x: 12, y: 11)], eyeWidth: 2)
        return PetLibrary.CustomPet(id: "custom-leo", recipe: recipe, pixel: pixel, created: created)
    }

    /// 20 dicembre 2026.
    static let created = Date(timeIntervalSince1970: 1_797_724_800)

    static func sprite(_ rows: [String]) -> PixelSprite {
        let symbols = Array(".123456789abcdef")
        var pixels: [UInt8] = []
        pixels.reserveCapacity(32 * 32)
        for row in rows {
            for ch in row { pixels.append(UInt8(symbols.firstIndex(of: ch) ?? 0)) }
        }
        return PixelSprite(width: 32, height: 32, pixels: pixels)
    }

    static let achilleRows = [
        "................................",
        "................................",
        "................................",
        "................................",
        "................................",
        "................................",
        "............11111111............",
        ".....1111.112224422211.1111.....",
        "....199911222224422222119991....",
        "....199122223324423322221991....",
        "....191222222224422222222191....",
        "....11222ba2222442222ba22211....",
        ".....1222aa2222442222aa2221.....",
        ".....1222aa2244444422aa2221.....",
        ".....1222222241111422222221.....",
        ".....132c21117111171112c231.....",
        "......12217777711777771221......",
        "......13177777177177777131......",
        ".......116777711117777611.......",
        "........1166618888166611........",
        "........1211111881111121........",
        ".......122224111111422221.......",
        ".......122244444444442221.......",
        ".....1112224444444444222111.....",
        "....122122244444444442221221....",
        "...12221222444444444422212221...",
        "...12222122444444444422122221...",
        "...12222211111144111121222221...",
        "...13222214444411444412222231...",
        "....132221554451154455122331....",
        ".....1333111551..1551113311.....",
        "......111...11....11...11.......",
    ]

    static let leoRows = [
        "................................",
        "................................",
        "................................",
        "................................",
        "................................",
        "................................",
        "................................",
        "....11.111111.1.................",
        "...1551222222151................",
        "...15551222215551...............",
        "..1555512222155551..............",
        "..1555982222985551..............",
        ".15555882222885551..............",
        ".155558822228855551.............",
        ".155551247742155551.............",
        ".1665a14477441a5651.............",
        ".166551444444155651.............",
        ".166551241142155651111111.......",
        ".1665511222211556512222221111...",
        ".16655111111215565122222221251..",
        ".156551122222155651222222221551.",
        "..15511222222215512222222221551.",
        "...11.13222222211222222222215551",
        ".......122222222222222222231551.",
        ".......13322222222222222231.11..",
        "........113333333333333331......",
        "........121111115551111111......",
        "........122212211111331331......",
        "........13221221...1331331......",
        ".........1331331...1331331......",
        "..........11.11.....11.11.......",
        "................................",
    ]
}
