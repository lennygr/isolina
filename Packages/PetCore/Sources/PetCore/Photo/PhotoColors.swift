import Foundation

/// A colour in Oklab: distances there match how different two colours look,
/// so clusters of photo colours come out as a person would group them.
struct Oklab: Hashable, Sendable {
    var l: Double
    var a: Double
    var b: Double

    init(l: Double, a: Double, b: Double) {
        self.l = l
        self.a = a
        self.b = b
    }

    init(_ c: RGBA) {
        func linear(_ v: UInt8) -> Double {
            let s = Double(v) / 255
            return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        let r = linear(c.r), g = linear(c.g), b = linear(c.b)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        self.l = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        self.a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        self.b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
    }

    var rgba: RGBA {
        let l_ = l + 0.3963377774 * a + 0.2158037573 * b
        let m_ = l - 0.1055613458 * a - 0.0638541728 * b
        let s_ = l - 0.0894841775 * a - 1.2914855480 * b
        let l3 = l_ * l_ * l_, m3 = m_ * m_ * m_, s3 = s_ * s_ * s_
        func srgb(_ v: Double) -> UInt8 {
            let c = max(0, min(1, v))
            let s = c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055
            return UInt8((max(0, min(1, s)) * 255).rounded())
        }
        return RGBA(r: srgb(4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3),
                    g: srgb(-1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3),
                    b: srgb(-0.0041960863 * l3 - 0.7034186147 * m3 + 1.7076147010 * s3))
    }

    var chroma: Double { (a * a + b * b).squareRoot() }
    /// Hue angle in degrees, 0..<360.
    var hue: Double {
        let h = atan2(b, a) * 180 / .pi
        return h < 0 ? h + 360 : h
    }

    init(l: Double, chroma: Double, hue: Double) {
        let h = hue * .pi / 180
        self.init(l: l, a: chroma * cos(h), b: chroma * sin(h))
    }

    func distance2(_ o: Oklab) -> Double {
        let dl = l - o.l, da = a - o.a, db = b - o.b
        return dl * dl + da * da + db * db
    }

    /// Lighter (positive) or darker, same hue.
    func lightened(_ dl: Double, chroma factor: Double = 1) -> Oklab {
        Oklab(l: max(0, min(1, l + dl)), chroma: chroma * factor, hue: hue)
    }

    /// The colour made "kawaii": never too dark or too dull, never glaring.
    /// Black fur becomes a soft charcoal with a hint of lilac, white a warm
    /// cream; real colours keep their hue.
    var kawaii: Oklab {
        var l = max(0.4, min(0.95, self.l))
        var c = chroma
        var h = hue
        if c < 0.025 {
            if l > 0.8 {
                c = 0.02
                h = 85
            } else {
                c = 0.025
                h = 300
            }
        } else {
            c = min(0.16, c * 1.12)
        }
        if self.l < 0.4 { l = 0.4 + self.l * 0.15 }
        return Oklab(l: l, chroma: c, hue: h)
    }
}

/// Groups colours with k-means (k-means++ start, fixed seed: the same photo
/// always gives the same pet).
enum KMeans {
    struct Result {
        /// Centres, the most common first.
        var centers: [Oklab]
        /// Points in each cluster, same order.
        var counts: [Int]
        /// For each point, its cluster in `centers`.
        var labels: [Int]
    }

    static func cluster(_ points: [Oklab], k: Int, iterations: Int = 12, seed: UInt64 = 7) -> Result {
        guard !points.isEmpty, k > 0 else { return Result(centers: [], counts: [], labels: []) }
        var rng = SplitMix64(seed: seed)
        var centers = [points[Int(rng.next() % UInt64(points.count))]]
        var nearest = points.map { $0.distance2(centers[0]) }
        while centers.count < min(k, points.count) {
            let total = nearest.reduce(0, +)
            guard total > 1e-12 else { break }
            var pick = rng.double(in: 0...total)
            var index = points.count - 1
            for (i, d) in nearest.enumerated() {
                pick -= d
                if pick <= 0 {
                    index = i
                    break
                }
            }
            centers.append(points[index])
            for i in points.indices { nearest[i] = min(nearest[i], points[i].distance2(points[index])) }
        }
        var labels = [Int](repeating: 0, count: points.count)
        for _ in 0..<iterations {
            var changed = false
            for (i, p) in points.enumerated() {
                var best = 0
                var bestD = Double.infinity
                for (j, c) in centers.enumerated() {
                    let d = p.distance2(c)
                    if d < bestD {
                        bestD = d
                        best = j
                    }
                }
                if labels[i] != best {
                    labels[i] = best
                    changed = true
                }
            }
            var sums = [(Double, Double, Double, Int)](repeating: (0, 0, 0, 0), count: centers.count)
            for (i, p) in points.enumerated() {
                let j = labels[i]
                sums[j] = (sums[j].0 + p.l, sums[j].1 + p.a, sums[j].2 + p.b, sums[j].3 + 1)
            }
            for j in centers.indices where sums[j].3 > 0 {
                let n = Double(sums[j].3)
                centers[j] = Oklab(l: sums[j].0 / n, a: sums[j].1 / n, b: sums[j].2 / n)
            }
            if !changed { break }
        }
        var counts = [Int](repeating: 0, count: centers.count)
        for j in labels { counts[j] += 1 }
        let order = centers.indices.filter { counts[$0] > 0 }.sorted { counts[$0] > counts[$1] }
        var remap = [Int](repeating: 0, count: centers.count)
        for (new, old) in order.enumerated() { remap[old] = new }
        return Result(centers: order.map { centers[$0] }, counts: order.map { counts[$0] },
                      labels: labels.map { remap[$0] })
    }
}
