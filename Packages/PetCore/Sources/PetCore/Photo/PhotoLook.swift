import Foundation

/// "Looks like": a Pet Maker recipe that resembles the animal in the photo,
/// so it is always cute. The species comes from Vision; the fur colour, the
/// second colour and the markings (stripes, spots, patch, belly, mask, socks)
/// from the cut-out photo.
public enum PhotoLook {
    public struct Analysis: Hashable, Sendable {
        public var fur: UInt32
        public var secondary: UInt32
        public var pattern: PetPattern
    }

    /// Colours and markings of the cut-out animal.
    public static func analyze(_ image: RGBAImage) -> Analysis? {
        guard let box = image.opaqueBounds else { return nil }
        // A coarse grid over the animal: enough for colours and markings.
        let cell = max(1, max(box.width, box.height) / 48)
        let gw = max(1, box.width / cell), gh = max(1, box.height / cell)
        var colors: [Oklab?] = []
        colors.reserveCapacity(gw * gh)
        for gy in 0..<gh {
            for gx in 0..<gw {
                let c = image[box.x + gx * cell + cell / 2, box.y + gy * cell + cell / 2]
                colors.append(c.a >= 200 ? Oklab(c) : nil)
            }
        }
        let points = colors.compactMap { $0 }
        guard points.count >= 8 else { return nil }
        let groups = KMeans.cluster(points, k: 3)
        let fur = groups.centers[0]
        // The second colour: common enough and clearly different.
        let second = groups.centers.indices.dropFirst().first {
            Double(groups.counts[$0]) >= Double(points.count) * 0.1 && groups.centers[$0].distance2(fur) >= 0.06 * 0.06
        }
        guard let second else {
            return Analysis(fur: fur.kawaii.rgba.rgb, secondary: fur.kawaii.rgba.rgb, pattern: .plain)
        }
        // Which cells are the second colour.
        var marks = [Bool](repeating: false, count: gw * gh)
        var label = 0
        for i in colors.indices where colors[i] != nil {
            marks[i] = groups.labels[label] == second
            label += 1
        }
        let secondary = groups.centers[second].kawaii
        return Analysis(fur: fur.kawaii.rgba.rgb, secondary: secondary.rgba.rgb,
                        pattern: pattern(marks, solid: colors.map { $0 != nil }, gw, gh))
    }

    /// Where the second colour is tells the markings.
    static func pattern(_ marks: [Bool], solid: [Bool], _ w: Int, _ h: Int) -> PetPattern {
        let total = solid.filter { $0 }.count
        let count = marks.filter { $0 }.count
        guard total > 0, count > 0 else { return .plain }
        let share = Double(count) / Double(total)
        // Changes fur / second colour along rows and columns: stripes change often.
        var changes = 0, runs = 0
        for y in 0..<h {
            var last: Bool?
            for x in 0..<w where solid[y * w + x] {
                let m = marks[y * w + x]
                if let last, last != m { changes += 1 }
                last = m
                runs += 1
            }
        }
        for x in 0..<w {
            var last: Bool?
            for y in 0..<h where solid[y * w + x] {
                let m = marks[y * w + x]
                if let last, last != m { changes += 1 }
                last = m
            }
        }
        let busy = Double(changes) / Double(max(1, runs))
        // Pieces of the second colour.
        var seen = [Bool](repeating: false, count: w * h)
        var pieces: [Int] = []
        for start in marks.indices where marks[start] && !seen[start] {
            var stack = [start]
            seen[start] = true
            var size = 0
            while let i = stack.popLast() {
                size += 1
                let x = i % w, y = i / w
                for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
                where nx >= 0 && ny >= 0 && nx < w && ny < h && marks[ny * w + nx] && !seen[ny * w + nx] {
                    seen[ny * w + nx] = true
                    stack.append(ny * w + nx)
                }
            }
            pieces.append(size)
        }
        let big = pieces.filter { $0 >= max(2, count / 20) }
        var sx = 0.0, sy = 0.0
        for i in marks.indices where marks[i] {
            sx += Double(i % w) / Double(max(1, w - 1))
            sy += Double(i / w) / Double(max(1, h - 1))
        }
        let cx = sx / Double(count), cy = sy / Double(count)

        if share < 0.08 { return .plain }
        if busy >= 0.22 && big.count >= 3 { return .stripes }
        if cy >= 0.8 { return .socks }
        if cy <= 0.32 { return .mask }
        if cy >= 0.55 && abs(cx - 0.5) <= 0.15 && share <= 0.45 { return .belly }
        if big.count >= 4 && (pieces.max() ?? 0) * 2 < count { return .spots }
        return .patch
    }

    /// The recipe: the parts of a starter pet of the same species, the photo's
    /// colours and markings.
    public static func recipe(species: PetSpecies, analysis: Analysis, name: String) -> PetRecipe {
        var r = StarterPets.recipes.first { $0.recipe.species == species }?.recipe
            ?? PetRecipe(name: name, species: species)
        r.name = name
        r.species = species
        r.pattern = analysis.pattern
        r.colors.fur = analysis.fur
        r.colors.secondary = analysis.secondary
        r.accessories = []
        return r
    }

    /// Vision's animal labels ("Cat", "Dog").
    public static func species(visionLabel: String?) -> PetSpecies? {
        switch visionLabel?.lowercased() {
        case "cat": .cat
        case "dog": .dog
        default: nil
        }
    }
}
