// Renders PNG/GIF previews of every built-in pet, every animation and every
// Live Activity presentation, so the art can be reviewed without a Mac.
//   swift run PetPreviews --fonts Shared/Fonts --out build/previews
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PetCore
import PetCoreUI
import SwiftUI
import UniformTypeIdentifiers

@main
enum PetPreviewsTool {
    static let captions: [PetAnimationKind: String] = [
        .idle: "Fa le fusa", .blink: "Ti guarda", .sleep: "Fa la nanna", .happy: "È felicissima",
        .love: "Ti vuole bene", .eat: "Fa merenda", .run: "Corre!", .tired: "È stanchina",
        .dance: "Balla", .wave: "Ti saluta", .stretch: "Si stiracchia",
    ]

    /// Pets with every clip and presentation in the previews.
    static let detailed: Set<String> = ["nuvola", "miele", "bubu"]

    /// Achille and Leo, as the app and (`island`) the Live Activity draw them.
    static var houseDogs: [(id: String, name: String, art: PetArtwork, island: PetArtwork)] {
        HouseDogs.all.compactMap { dog in
            guard let art = BuiltInPets.artwork(id: dog.id), let island = BuiltInPets.artwork(id: dog.id, slow: true)
            else { return nil }
            return (dog.id, dog.recipe.name, art, island)
        }
    }

    @MainActor static func main() {
        var fontsDir = "Shared/Fonts"
        var outDir = "build/previews"
        var photosDir = "Tests/Fixtures"
        var args = CommandLine.arguments.dropFirst().makeIterator()
        while let a = args.next() {
            switch a {
            case "--fonts": fontsDir = args.next() ?? fontsDir
            case "--out": outDir = args.next() ?? outDir
            case "--photos": photosDir = args.next() ?? photosDir
            default: break
            }
        }
        let out = URL(fileURLWithPath: outDir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for inverted in [false, true] {
            for p in TimerMaskSchedule.fontPeriods {
                let file = TimerMaskSchedule.fontFileName(period: p, inverted: inverted)
                let url = URL(fileURLWithPath: fontsDir).appendingPathComponent(file)
                var error: Unmanaged<CFError>?
                if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                    print("::warning::font registration failed for \(url.path): \(String(describing: error?.takeRetainedValue()))")
                }
            }
        }

        var markdown = ["# Isolina: anteprime", "", "Generate dalla CI con `PetPreviews` (ImageRenderer, macOS).", ""]
        var maskReport: [String] = []

        // Every clip and presentation of a few pets and of Achille and Leo;
        // every pet in every style below.
        var shown: [(id: String, name: String, art: PetArtwork, island: PetArtwork)] = []
        for pet in BuiltInPets.all where detailed.contains(pet.id) {
            guard let art = BuiltInPets.artwork(id: pet.id),
                  let islandArt = BuiltInPets.artwork(id: pet.id, slow: true) else { continue }
            shown.append((pet.id, pet.name, art, islandArt))
        }
        shown += houseDogs.map { ($0.id, $0.name, $0.art, $0.island) }
        for pet in shown {
            let art = pet.art, islandArt = pet.island
            markdown += ["## \(pet.name)", ""]
            for kind in art.availableAnimations {
                let clip = art.clip(kind)
                let frames = SpriteImage.cgImages(clip.frames, palette: art.palette)
                let base = "\(pet.id)_\(kind.rawValue)"
                // Strip of the frames on the island black.
                let strip = HStack(spacing: 6) {
                    ForEach(0..<frames.count, id: \.self) { i in
                        PixelImageView(frames[i], size: CGSize(width: 64, height: 64))
                    }
                }
                .padding(8)
                .background(Color.black)
                if let img = render(strip, scale: 4) { writePNG(img, out, "\(base)_frames.png") }
                // GIF at the clip's pace (1 or 4 frames per second; the Live Activity plays fast clips at 2).
                var gifFrames: [CGImage] = []
                for f in frames {
                    let v = PixelImageView(f, size: CGSize(width: 64, height: 64)).padding(8).background(Color.black)
                    if let img = render(v, scale: 3) { gifFrames.append(img) }
                }
                writeGIF(gifFrames, delay: 1.0 / Double(clip.fps), out, "\(base).gif")
                markdown.append("**\(kind.rawValue)** (\(clip.cycleSeconds) s, \(clip.fps) fps)")
                markdown.append("")
                markdown.append("![\(kind.rawValue)](\(base).gif) ![\(kind.rawValue)](\(base)_frames.png)")
                markdown.append("")

                // Live Activity presentations (still frame, deterministic).
                let now = Date()
                let model = PetIslandModel(artwork: art, animation: kind, name: pet.name,
                                           caption: captions[kind] ?? "", togetherLabel: "Insieme da",
                                           mode: .still, epoch: now, startedAt: now.addingTimeInterval(-5_025))
                for presentation in IslandMock.Presentation.allCases {
                    for dark in [false, true] where !dark || presentation == .lockScreen {
                        let view = IslandMock(presentation, model: model)
                            .padding(16)
                            .background(dark ? Color(white: 0.08) : Color(white: 0.82))
                            .environment(\.colorScheme, dark ? .dark : .light)
                        let name = "\(base)_\(presentation.rawValue)\(dark ? "_dark" : "").png"
                        if let img = render(view) { writePNG(img, out, name) }
                        markdown.append("![\(presentation.rawValue)](\(name))")
                    }
                }
                markdown.append("")

                // Proof of the timer-mask engine: render the real TimerMask view
                // and compare it with the frame the schedule says is visible.
                if clip.fps == TimerMaskSchedule.fastRate, TimerMaskSchedule.isFastAnimatable(frames: frames.count) {
                    // As the Live Activity plays it: 4 of the frames, at 2 fps.
                    let rate = TimerMaskSchedule.islandFastRate
                    let island = SpriteImage.cgImages(islandArt.clip(kind).frames, palette: islandArt.palette)
                    let check = fastMaskCheck(frames: island, rate: rate)
                    maskReport.append("\(base) (\(rate) fps): \(check.passed ? "PASS" : "FAIL") \(check.detail)")
                    if !check.shots.isEmpty {
                        writeGIF(check.shots, delay: 1 / Double(rate), out, "\(base)_timermask.gif")
                    }
                } else if frames.count > 1, TimerMaskSchedule.isAnimatable(cycle: frames.count) {
                    let check = timerMaskCheck(frames: frames)
                    maskReport.append("\(base): \(check.passed ? "PASS" : "FAIL") \(check.detail)")
                    if !check.shots.isEmpty { writeGIF(check.shots, delay: 1.0, out, "\(base)_timermask.gif") }
                }
            }
        }

        // Every pet in every style: a sheet per style (first frame of every
        // animation) and a GIF per pet with the three styles side by side.
        markdown += ["## Tutti i pet in tutti gli stili", ""]
        let builtIn: [(id: String, name: String, art: PetArtwork)] = BuiltInPets.all.compactMap { pet in
            BuiltInPets.artwork(id: pet.id).map { (pet.id, pet.name, $0) }
        }
        let everyPet = builtIn + houseDogs.map { (id: $0.id, name: $0.name, art: $0.art) }
        for style in PetRenderStyle.allCases {
            let sheet = VStack(alignment: .leading, spacing: 4) {
                ForEach(everyPet.indices, id: \.self) { i in
                    let art = everyPet[i].art
                    HStack(spacing: 4) {
                        Text(verbatim: everyPet[i].name)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white)
                            .frame(width: 84, alignment: .leading)
                        ForEach(PetAnimationKind.allCases, id: \.self) { kind in
                            let frame = art.clip(kind).frames[0]
                            let image = SpriteImage.cgImages([frame], palette: art.palette, style: style,
                                                             roles: art.roles).first
                            PixelImageView(image, size: CGSize(width: 64, height: 64))
                        }
                    }
                }
            }
            .padding(10)
            .background(Color(red: 0.13, green: 0.12, blue: 0.18))
            if let img = render(sheet, scale: 2) { writePNG(img, out, "styles_\(style.rawValue).png") }
            markdown += ["### \(style.rawValue)", "", "![\(style.rawValue)](styles_\(style.rawValue).png)", ""]
        }
        markdown += ["### Animazioni nei tre stili (happy, al ritmo dell'isola)", ""]
        var gifs: [String] = []
        for pet in everyPet {
            let art = pet.art
            let clip = art.clip(.happy)
            let styled = PetRenderStyle.allCases.map {
                SpriteImage.cgImages(clip.frames, palette: art.palette, style: $0, roles: art.roles)
            }
            var shots: [CGImage] = []
            for i in clip.frames.indices {
                let row = HStack(spacing: 10) {
                    ForEach(styled.indices, id: \.self) { s in
                        PixelImageView(styled[s].indices.contains(i) ? styled[s][i] : nil,
                                       size: CGSize(width: 96, height: 96))
                    }
                }
                .padding(8)
                .background(Color.black)
                if let img = render(row, scale: 2) { shots.append(img) }
            }
            writeGIF(shots, delay: 1.0 / Double(clip.fps), out, "\(pet.id)_styles.gif")
            gifs.append("![\(pet.name)](\(pet.id)_styles.gif)")
        }
        markdown += [gifs.joined(separator: " "), ""]

        // Every pet with all its animations at once, as the app plays them (10 s).
        markdown += ["### Tutte le animazioni di ogni pet (come nell'app)", ""]
        var all: [String] = []
        for pet in everyPet {
            let art = pet.art
            let kinds = PetAnimationKind.allCases
            let images = kinds.map { SpriteImage.cgImages(art.clip($0).frames, palette: art.palette) }
            var shots: [CGImage] = []
            for t in 0..<40 {
                let grid = VStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: 4) {
                            ForEach(0..<4, id: \.self) { col in
                                let k = row * 4 + col
                                if k < kinds.count {
                                    let clip = art.clip(kinds[k])
                                    let step = clip.fps >= TimerMaskSchedule.fastRate ? t : t / 4
                                    VStack(spacing: 2) {
                                        PixelImageView(images[k].isEmpty ? nil : images[k][step % images[k].count],
                                                       size: CGSize(width: 64, height: 64))
                                        Text(verbatim: kinds[k].rawValue)
                                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                                            .foregroundStyle(Color.white)
                                    }
                                } else {
                                    Color.clear.frame(width: 64, height: 76)
                                }
                            }
                        }
                    }
                }
                .padding(8)
                .background(Color.black)
                if let img = render(grid, scale: 2) { shots.append(img) }
            }
            writeGIF(shots, delay: 0.25, out, "\(pet.id)_all.gif")
            all.append("![\(pet.name)](\(pet.id)_all.gif)")
        }
        markdown += [all.joined(separator: " "), ""]

        markdown += DayPreviews.section(out: out)
        markdown += PhotoPreviews.section(photos: URL(fileURLWithPath: photosDir, isDirectory: true), out: out)

        markdown += ["## Motore TimerMask (render reale con il font maschera)", ""]
        markdown += maskReport.map { "- \($0)" }
        try? markdown.joined(separator: "\n").write(to: out.appendingPathComponent("README.md"),
                                                    atomically: true, encoding: .utf8)
        print(maskReport.joined(separator: "\n"))
        print("previews written to \(out.path)")
        if maskReport.contains(where: { $0.contains(": FAIL") }) {
            print("::warning::TimerMask render check failed (see previews README)")
        }
    }

    /// Renders the TimerMask view once per step, each time with an epoch that
    /// makes that step current, at the start of a wall-clock second (so the
    /// result is the same whether timers floor or round the elapsed seconds).
    @MainActor static func timerMaskCheck(frames: [CGImage]) -> (passed: Bool, detail: String, shots: [CGImage]) {
        let n = frames.count
        let size = CGSize(width: 32, height: 32)
        var passed = true
        var seen: [Int] = []
        var shots: [CGImage] = []
        for k in 0..<n {
            waitForEarlySecond()
            let now = Date()
            let epoch = now.flooredToSecond.addingTimeInterval(-Double(k))
            let input = PetAnimationInput(frames: frames, size: size, epoch: epoch)
            guard let got = render(PetSpriteView(input, mode: .timer), scale: 2) else {
                passed = false
                continue
            }
            // The timers read the clock while rendering: either end of the render is right.
            let expected = [now, Date()].map { TimerMaskSchedule.step(at: $0, epoch: epoch, cycle: n) }
            let match = bestMatch(got, frames: frames, size: size)
            seen.append(match)
            let ok = expected.contains { match == $0 || (match >= 0 && sameLook(frames[match], frames[$0], size: size)) }
            if !ok { passed = false }
            if let big = render(PixelImageView(got, size: CGSize(width: 96, height: 96)).padding(6)
                .background(Color.black), scale: 2) {
                shots.append(big)
            }
        }
        return (passed, "(atteso 0..\(n - 1), visto \(seen))", shots)
    }

    /// The fast engine (`rate` frames per second): renders the real TimerMask
    /// view (two masks per frame) early in each 1/`rate` of a second, with an
    /// epoch that makes frame k current, and compares it with the frames.
    @MainActor static func fastMaskCheck(frames: [CGImage], rate: Int) -> (passed: Bool, detail: String,
                                                                            shots: [CGImage]) {
        let n = frames.count
        let size = CGSize(width: 32, height: 32)
        var passed = true
        var seen: [Int] = []
        var shots: [CGImage] = []
        for k in 0..<n {
            waitForSlot(k % rate, rate: rate)
            let now = Date()
            let epoch = now.flooredToSecond.addingTimeInterval(-Double(k / rate))
            let input = PetAnimationInput(frames: frames, size: size, epoch: epoch, fps: rate)
            guard let got = render(PetSpriteView(input, mode: .timer), scale: 2) else {
                passed = false
                continue
            }
            // The timers read the clock while rendering: either end of the render is right.
            let expected = [now, Date()].map {
                TimerMaskSchedule.frame(at: $0, epoch: epoch, frames: n, fps: rate)
            }
            let match = bestMatch(got, frames: frames, size: size)
            seen.append(match)
            let ok = expected.contains { match == $0 || (match >= 0 && sameLook(frames[match], frames[$0], size: size)) }
            if !ok { passed = false }
            if let big = render(PixelImageView(got, size: CGSize(width: 96, height: 96)).padding(6)
                .background(Color.black), scale: 2) {
                shots.append(big)
            }
        }
        return (passed, "(atteso 0..\(n - 1), visto \(seen))", shots)
    }

    /// Sleeps until 0.1 s into slot `q` (of 1/`rate` s) of a wall-clock second.
    static func waitForSlot(_ q: Int, rate: Int) {
        let f = Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
        var wait = Double(q) / Double(rate) + 0.1 - f
        if wait < 0 { wait += 1 }
        Thread.sleep(forTimeInterval: wait)
    }

    static func waitForEarlySecond() {
        let f = Date().timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
        if f < 0.1 {
            Thread.sleep(forTimeInterval: 0.1 - f)
        } else if f > 0.3 {
            Thread.sleep(forTimeInterval: 1.1 - f)
        }
    }

    @MainActor static func render<V: View>(_ view: V, scale: CGFloat = 3) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return renderer.cgImage
    }

    static func writePNG(_ image: CGImage, _ dir: URL, _ name: String) {
        let url = dir.appendingPathComponent(name)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return }
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
    }

    static func writeGIF(_ images: [CGImage], delay: Double, _ dir: URL, _ name: String) {
        guard !images.isEmpty else { return }
        let url = dir.appendingPathComponent(name)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString,
                                                         images.count, nil) else { return }
        let fileProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
        CGImageDestinationSetProperties(dest, fileProps)
        let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary
        for img in images { CGImageDestinationAddImage(dest, img, frameProps) }
        CGImageDestinationFinalize(dest)
    }

    static func rgba(_ img: CGImage) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: img.width * img.height * 4)
        buf.withUnsafeMutableBytes { ptr in
            let ctx = CGContext(data: ptr.baseAddress, width: img.width, height: img.height, bitsPerComponent: 8,
                                bytesPerRow: img.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
        }
        return buf
    }

    /// Channel values that differ by more than 24 (nil: different sizes).
    static func pixelDiff(_ a: CGImage, _ b: CGImage) -> Int? {
        guard a.width == b.width, a.height == b.height else { return nil }
        let pa = rgba(a), pb = rgba(b)
        var diff = 0
        for i in 0..<pa.count where abs(Int(pa[i]) - Int(pb[i])) > 24 { diff += 1 }
        return diff
    }

    /// The frame closest to `got` (rig poses can differ by a pixel or two, so
    /// the first frame within tolerance is not enough); -1 if none is close.
    @MainActor static func bestMatch(_ got: CGImage, frames: [CGImage], size: CGSize) -> Int {
        var best = -1
        var bestDiff = Int.max
        for (i, f) in frames.enumerated() {
            guard let want = render(PixelImageView(f, size: size), scale: 2),
                  let diff = pixelDiff(got, want), diff < bestDiff else { continue }
            best = i
            bestDiff = diff
        }
        return bestDiff <= got.width * got.height * 4 / 200 ? best : -1
    }

    /// Two frames that render alike (repeated poses).
    @MainActor static func sameLook(_ a: CGImage, _ b: CGImage, size: CGSize) -> Bool {
        if a === b { return true }
        guard let ra = render(PixelImageView(a, size: size), scale: 2),
              let rb = render(PixelImageView(b, size: size), scale: 2) else { return false }
        return pixelDiff(ra, rb) == 0
    }
}
