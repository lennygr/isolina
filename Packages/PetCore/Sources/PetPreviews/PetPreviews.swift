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

    @MainActor static func main() {
        var fontsDir = "Shared/Fonts"
        var outDir = "build/previews"
        var args = CommandLine.arguments.dropFirst().makeIterator()
        while let a = args.next() {
            switch a {
            case "--fonts": fontsDir = args.next() ?? fontsDir
            case "--out": outDir = args.next() ?? outDir
            default: break
            }
        }
        let out = URL(fileURLWithPath: outDir, isDirectory: true)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for p in TimerMaskSchedule.fontPeriods {
            let url = URL(fileURLWithPath: fontsDir).appendingPathComponent(TimerMaskSchedule.fontFileName(period: p))
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                print("::warning::font registration failed for \(url.path): \(String(describing: error?.takeRetainedValue()))")
            }
        }

        var markdown = ["# Isolina: anteprime", "", "Generate dalla CI con `PetPreviews` (ImageRenderer, macOS).", ""]
        var maskReport: [String] = []

        for pet in BuiltInPets.all {
            guard let art = BuiltInPets.artwork(id: pet.id) else { continue }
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
                // GIF at the real Live Activity pace (1 frame per second).
                var gifFrames: [CGImage] = []
                for f in frames {
                    let v = PixelImageView(f, size: CGSize(width: 64, height: 64)).padding(8).background(Color.black)
                    if let img = render(v, scale: 3) { gifFrames.append(img) }
                }
                writeGIF(gifFrames, delay: 1.0, out, "\(base).gif")
                markdown.append("**\(kind.rawValue)** (\(clip.cycleSeconds) s)")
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
                if frames.count > 1, TimerMaskSchedule.isAnimatable(cycle: frames.count) {
                    let check = timerMaskCheck(frames: frames)
                    maskReport.append("\(base): \(check.passed ? "PASS" : "FAIL") \(check.detail)")
                    if !check.shots.isEmpty { writeGIF(check.shots, delay: 1.0, out, "\(base)_timermask.gif") }
                }
            }
        }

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
            let expected = TimerMaskSchedule.step(at: now, epoch: epoch, cycle: n)
            var match = -1
            for (i, f) in frames.enumerated() {
                if let want = render(PixelImageView(f, size: size), scale: 2), samePixels(got, want) {
                    match = i
                    break
                }
            }
            seen.append(match)
            if match != expected && !(match >= 0 && frames[match] === frames[expected]) { passed = false }
            if let big = render(PixelImageView(got, size: CGSize(width: 96, height: 96)).padding(6)
                .background(Color.black), scale: 2) {
                shots.append(big)
            }
        }
        return (passed, "(atteso 0..\(n - 1), visto \(seen))", shots)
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

    static func samePixels(_ a: CGImage, _ b: CGImage) -> Bool {
        guard a.width == b.width, a.height == b.height else { return false }
        let pa = rgba(a), pb = rgba(b)
        var diff = 0
        for i in 0..<pa.count where abs(Int(pa[i]) - Int(pb[i])) > 24 { diff += 1 }
        return diff <= pa.count / 200
    }
}
