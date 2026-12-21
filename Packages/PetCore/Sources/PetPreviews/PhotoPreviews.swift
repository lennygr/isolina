import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import PetCore
import PetCoreUI
import SwiftUI
import Vision

/// "Create from a photo", before and after: each CC0 photo in
/// `Tests/Fixtures` (and a dark, a blurred and a small copy of it) cut out,
/// checked, pixelated in the three first variants and as a look-alike.
enum PhotoPreviews {
    @MainActor static func section(photos: URL, out: URL) -> [String] {
        let files = ((try? FileManager.default.contentsOfDirectory(at: photos, includingPropertiesForKeys: nil)) ?? [])
            .filter { ["jpg", "jpeg", "png"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.path < $1.path }
        guard !files.isEmpty else { return [] }
        var md = ["## Pet da foto: prima e dopo", "",
                  "Foto CC0 in `Tests/Fixtures`. Da sinistra: la foto, \"Modello + colori\", i 3 \"Fedele alla foto\", il \"Somigliante\".", ""]
        for file in files {
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let photo = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
            let name = file.deletingPathExtension().lastPathComponent
            for (suffix, label, image) in variants(photo) {
                let cut = cutout(image)
                let issues = PhotoQuality.check(cut.image)
                let breed = BreedLook.best(cut.labels)
                let guesses = SpeciesGuess.top(cut.labels)
                let species = guesses.first?.animal.species ?? breed?.parts.species ?? .mochi
                let pets = PixelizeOptions.variants(round: 0).compactMap {
                    ChibiPixelizer.pixelate(cut.image, species: species, pose: cut.pose, options: $0)
                }
                var stills: [CGImage] = pets.compactMap { pet in
                    let art = PixelPetRig.artwork(pet, fast: false)
                    return SpriteImage.cgImages([art.clip(.idle).frames[0]], palette: art.palette).first
                }
                var modelPoses: [CGImage] = []
                if let animal = guesses.first?.animal,
                   let art = PhotoModels.artwork(PhotoModels.pet(animal: animal, analysis: PhotoLook.analyze(cut.image),
                                                                 breed: breed?.parts), fast: false) {
                    let kinds: [PetAnimationKind] = [.idle, .sleep, .eat, .run, .wave, .love, .happy, .dance]
                    modelPoses = kinds.compactMap { kind in
                        let clip = art.clip(kind)
                        let frame = clip.frames[min(1, clip.frames.count - 1)]
                        return SpriteImage.cgImages([frame], palette: art.palette).first
                    }
                    if let first = modelPoses.first { stills.insert(first, at: 0) }
                }
                if let look = PhotoLook.analyze(cut.image) {
                    var recipe = PhotoLook.recipe(species: species, analysis: look, name: "")
                    if let breed { recipe = BreedLook.apply(breed.parts, to: recipe) }
                    let art = PetRig.artwork(recipe, kinds: [.idle])
                    if let still = SpriteImage.cgImages([art.clip(.idle).frames[0]], palette: art.palette).first {
                        stills.append(still)
                    }
                }
                let row = HStack(spacing: 8) {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 150, height: 120)
                    ForEach(stills.indices, id: \.self) { i in
                        PixelImageView(stills[i], size: CGSize(width: 120, height: 120))
                            .background(Color.white)
                    }
                }
                .padding(8)
                .background(Color(white: 0.92))
                let file = "photo_\(name)_\(suffix).png"
                if let img = PetPreviewsTool.render(row, scale: 2) { PetPreviewsTool.writePNG(img, out, file) }
                // "Model + colours": its poses (idle, sleep, eat, run, wave, love, happy, dance).
                let posesFile = "photo_\(name)_\(suffix)_model.png"
                let poses = modelPoses
                if !poses.isEmpty, let img = PetPreviewsTool.render(HStack(spacing: 4) {
                    ForEach(poses.indices, id: \.self) { i in
                        PixelImageView(poses[i], size: CGSize(width: 96, height: 96)).background(Color.white)
                    }
                }.padding(6).background(Color(white: 0.92)), scale: 2) {
                    PetPreviewsTool.writePNG(img, out, posesFile)
                }
                let warn = issues.isEmpty ? "nessun avviso" : "avvisi: " + issues.map(\.rawValue).joined(separator: ", ")
                md += ["**\(name), \(label)**: ritaglio \(cut.how), occhi \(cut.pose == nil ? "non trovati" : "trovati"), "
                    + "razza \(breed?.label ?? "-"), \(warn)", "",
                       "Specie (prime 3): " + (guesses.isEmpty ? "non riconosciuta"
                           : guesses.map { "\($0.animal.rawValue) \($0.percent)%" }.joined(separator: ", "))
                           + expectation(name, guesses), "",
                       "![\(name) \(label)](\(file))", "",
                       modelPoses.isEmpty ? "" : "Modello + colori, le pose: ![\(name) modello](\(posesFile))", ""]
            }
        }
        return md
    }

    /// The photo, then darker, blurred and small copies (the warnings).
    static func variants(_ photo: CGImage) -> [(String, String, CGImage)] {
        let ci = CIImage(cgImage: photo)
        let context = CIContext()
        var out: [(String, String, CGImage)] = [("orig", "originale", photo)]
        if let dark = CIFilter(name: "CIColorControls", parameters: [kCIInputImageKey: ci, kCIInputBrightnessKey: -0.45]),
           let made = dark.outputImage, let img = context.createCGImage(made, from: ci.extent) {
            out.append(("scura", "scura", img))
        }
        if let blur = CIFilter(name: "CIGaussianBlur", parameters: [kCIInputImageKey: ci.clampedToExtent(),
                                                                     kCIInputRadiusKey: 8]),
           let made = blur.outputImage, let img = context.createCGImage(made, from: ci.extent) {
            out.append(("mossa", "mossa", img))
        }
        let small = ci.transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25))
        if let img = context.createCGImage(small, from: small.extent) {
            out.append(("piccola", "piccola", img))
        }
        return out
    }

    /// The animal the file name says (dog-…, cat-…, rabbit…): is it among the three?
    static func expectation(_ name: String, _ guesses: [SpeciesGuess.Guess]) -> String {
        let expected: [String: Set<PhotoAnimal>] = [
            "dog": [.smallDog, .mediumDog, .largeDog], "cat": [.cat], "chelsea": [.cat], "rabbit": [.rabbit],
            "hamster": [.hamster], "guinea": [.guineaPig, .hamster], "bird": [.smallBird, .parrot],
            "parrot": [.parrot, .smallBird], "turtle": [.turtle], "chicken": [.chicken], "fish": [.fish],
            "lizard": [.lizard], "horse": [.horse],
        ]
        guard let key = expected.keys.first(where: { name.hasPrefix($0) }), let wanted = expected[key] else { return "" }
        return guesses.contains { wanted.contains($0.animal) } ? " — atteso \(key): **sì**" : " — atteso \(key): **NO**"
    }

    struct Cut {
        var image: RGBAImage
        var pose: PhotoPose?
        var labels: [(identifier: String, confidence: Double)]
        var how: String
    }

    /// Vision as in the app (foreground mask, animal pose, labels); without
    /// a mask (no Neural Engine on the runner) an ellipse in the middle.
    static func cutout(_ photo: CGImage) -> Cut {
        let handler = VNImageRequestHandler(cgImage: photo)
        let mask = VNGenerateForegroundInstanceMaskRequest()
        let pose = VNDetectAnimalBodyPoseRequest()
        let classify = VNClassifyImageRequest()
        try? handler.perform([mask, pose, classify])
        let w = photo.width, h = photo.height
        var image: RGBAImage?
        var how = "Vision"
        if let found = mask.results?.first,
           let buffer = try? found.generateMaskedImage(ofInstances: found.allInstances, from: handler,
                                                       croppedToInstancesExtent: false) {
            let ci = CIImage(cvPixelBuffer: buffer)
            if let cg = CIContext().createCGImage(ci, from: ci.extent) { image = rgba(cg) }
        }
        if image?.opaqueBounds == nil, var plain = rgba(photo) {
            how = "ellisse (Vision non disponibile)"
            for y in 0..<h {
                for x in 0..<w {
                    let dx = (Double(x) - Double(w) / 2) / (0.42 * Double(w))
                    let dy = (Double(y) - Double(h) / 2) / (0.46 * Double(h))
                    if dx * dx + dy * dy > 1 { plain.bytes[(y * w + x) * 4 + 3] = 0 }
                }
            }
            image = plain
        }
        var photoPose: PhotoPose?
        if let found = pose.results?.first,
           let left = try? found.recognizedPoint(.leftEye), let right = try? found.recognizedPoint(.rightEye),
           left.confidence > 0.3, right.confidence > 0.3 {
            let eyes = [left, right].map {
                PhotoPoint(x: Double($0.location.x) * Double(w), y: (1 - Double($0.location.y)) * Double(h))
            }
            photoPose = PhotoPose(eyes: eyes.sorted { $0.x < $1.x })
        }
        let labels = (classify.results ?? []).filter { $0.confidence > 0.05 }
            .map { (identifier: $0.identifier, confidence: Double($0.confidence)) }
        return Cut(image: image ?? RGBAImage(width: 1, height: 1), pose: photoPose, labels: labels, how: how)
    }

    /// Straight (not premultiplied) RGBA pixels.
    static func rgba(_ image: CGImage) -> RGBAImage? {
        let w = image.width, h = image.height
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let p = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        var bytes = [UInt8](UnsafeBufferPointer(start: p, count: w * h * 4))
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let a = Int(bytes[i + 3])
            guard a > 0, a < 255 else { continue }
            for c in 0..<3 { bytes[i + c] = UInt8(min(255, Int(bytes[i + c]) * 255 / a)) }
        }
        return RGBAImage(width: w, height: h, bytes: bytes)
    }
}
