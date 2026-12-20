import CoreGraphics
import Foundation
import PetCore
import PetCoreUI
import SwiftUI

/// "The pet's day": every activity with its object, and every worn thing,
/// on a hand-drawn pet, a recipe pet and Achille (first frame of each).
enum DayPreviews {
    @MainActor static func section(out: URL) -> [String] {
        var pets: [(String, PetArtwork)] = []
        if let a = BuiltInPets.artwork(id: BuiltInPets.nuvola.id) { pets.append(("nuvola", a)) }
        if let r = StarterPets.recipes.first { pets.append((r.id, PetRig.artwork(r.recipe))) }
        if let a = BuiltInPets.artwork(id: "custom-achille") { pets.append(("custom-achille", a)) }
        var md = ["## La giornata del pet: attività e costumi", ""]
        for (id, art) in pets {
            let cells: [(String, CGImage?)] =
                DayActivity.allCases.map { a in
                    let d = DayDressing.dress(art, activity: a, wear: [])
                    return (a.rawValue, SpriteImage.cgImages([d.clip(a.animation).frames[0]], palette: d.palette).first)
                } + DayWear.allCases.map { w in
                    let d = DayDressing.dress(art, activity: nil, wear: [w])
                    return (w.rawValue, SpriteImage.cgImages([d.clip(.idle).frames[0]], palette: d.palette).first)
                }
            let columns = 8
            let grid = VStack(spacing: 4) {
                ForEach(0..<((cells.count + columns - 1) / columns), id: \.self) { row in
                    HStack(spacing: 4) {
                        ForEach(0..<columns, id: \.self) { col in
                            let i = row * columns + col
                            if i < cells.count {
                                VStack(spacing: 2) {
                                    PixelImageView(cells[i].1, size: CGSize(width: 64, height: 64))
                                    Text(verbatim: cells[i].0)
                                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                                        .foregroundStyle(Color.white)
                                        .lineLimit(1)
                                }
                                .frame(width: 72)
                            } else {
                                Color.clear.frame(width: 72, height: 76)
                            }
                        }
                    }
                }
            }
            .padding(8)
            .background(Color.black)
            let file = "day_\(id).png"
            if let img = PetPreviewsTool.render(grid, scale: 2) { PetPreviewsTool.writePNG(img, out, file) }
            md += ["![\(id)](\(file))", ""]
        }
        return md
    }
}
