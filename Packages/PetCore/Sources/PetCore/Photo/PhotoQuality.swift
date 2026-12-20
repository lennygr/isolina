import Foundation

/// Gentle warnings before making a pet from a photo: the pet is small in it,
/// the photo is blurred (moved) or dark. Only advice: the pet is made anyway.
public enum PhotoQuality {
    public enum Issue: String, CaseIterable, Hashable, Sendable {
        case small, blurred, dark
    }

    /// The pet's longest side, in photo pixels, under which it is "small".
    public static let smallSide = 180
    /// Mean brightness (0-255) of the pet under which the photo is "dark".
    public static let darkLuma = 55.0
    /// Sharpness (variance of the Laplacian inside the pet) under which it is "blurred".
    public static let blurredSharpness = 12.0

    /// The issues of `cutout` (the pet alone on transparency).
    public static func check(_ cutout: RGBAImage) -> [Issue] {
        guard let box = cutout.opaqueBounds else { return [.small] }
        var issues: [Issue] = []
        if max(box.width, box.height) < smallSide { issues.append(.small) }
        let (luma, sharp) = measure(cutout, box)
        if sharp < blurredSharpness { issues.append(.blurred) }
        if luma < darkLuma { issues.append(.dark) }
        return issues
    }

    /// Mean brightness and sharpness inside the pet (pixels whose four
    /// neighbours are opaque too, so the cut-out edge does not count).
    public static func measure(_ image: RGBAImage, _ box: PixelRect) -> (luma: Double, sharpness: Double) {
        // About 160 000 pixels at most: plenty for an estimate.
        let step = max(1, Int((Double(box.width * box.height) / 160_000).squareRoot().rounded(.up)))
        func y(_ x: Int, _ yy: Int) -> Double? {
            let c = image[x, yy]
            guard c.a >= 200 else { return nil }
            return 0.299 * Double(c.r) + 0.587 * Double(c.g) + 0.114 * Double(c.b)
        }
        var sum = 0.0, count = 0.0, lap = 0.0, lap2 = 0.0, lapCount = 0.0
        for yy in stride(from: box.y, to: box.y + box.height, by: step) {
            for x in stride(from: box.x, to: box.x + box.width, by: step) {
                guard let c = y(x, yy) else { continue }
                sum += c
                count += 1
                guard let l = y(x - step, yy), let r = y(x + step, yy), let u = y(x, yy - step),
                      let d = y(x, yy + step) else { continue }
                let v = l + r + u + d - 4 * c
                lap += v
                lap2 += v * v
                lapCount += 1
            }
        }
        let luma = count > 0 ? sum / count : 0
        guard lapCount > 0 else { return (luma, 0) }
        let mean = lap / lapCount
        return (luma, lap2 / lapCount - mean * mean)
    }
}
