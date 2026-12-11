import CoreGraphics
import CoreText
import Foundation
import Testing
import PetCore

/// Checks the generated mask fonts (Tools/fontgen/make_pulse_fonts.py):
/// every digit is one em wide and is a full square iff digit % period == 0
/// (iff not, in the inverted fonts), separators are invisible and zero-width.
@Suite("Pulse fonts")
struct PulseFontTests {
    static var fontsDirectory: URL {
        if let env = ProcessInfo.processInfo.environment["ISOLINA_FONTS_DIR"] {
            return URL(fileURLWithPath: env, isDirectory: true)
        }
        // Tests/PetCoreUITests/PulseFontTests.swift -> repository root.
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("Shared/Fonts", isDirectory: true)
    }

    func loadFont(period: Int, inverted: Bool = false, size: CGFloat) throws -> CTFont {
        let url = Self.fontsDirectory.appendingPathComponent(TimerMaskSchedule.fontFileName(period: period,
                                                                                            inverted: inverted))
        try #require(FileManager.default.fileExists(atPath: url.path),
                     "missing \(url.path): run Tools/fontgen/make_pulse_fonts.py --out Shared/Fonts")
        let descriptors = try #require(CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])
        let descriptor = try #require(descriptors.first)
        let font = CTFontCreateWithFontDescriptor(descriptor, size, nil)
        #expect(CTFontCopyPostScriptName(font) as String == TimerMaskSchedule.fontName(period: period, inverted: inverted))
        return font
    }

    func glyph(_ font: CTFont, _ scalar: Unicode.Scalar) -> CGGlyph {
        var chars = Array(String(Character(scalar)).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: chars.count)
        _ = CTFontGetGlyphsForCharacters(font, &chars, &glyphs, chars.count)
        return glyphs[0]
    }

    func advance(_ font: CTFont, _ g: CGGlyph) -> CGFloat {
        var glyph = g
        var size = CGSize.zero
        CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &size, 1)
        return size.width
    }

    func isSquare(_ font: CTFont, _ g: CGGlyph, size: CGFloat) -> Bool {
        guard let path = CTFontCreatePathForGlyph(font, g, nil) else { return false }
        let box = path.boundingBoxOfPath
        return abs(box.width - size) < 0.5 && abs(box.height - size) < 0.5
    }

    @Test(arguments: [false, true], TimerMaskSchedule.fontPeriods)
    func digitsPulseOncePerPeriod(inverted: Bool, period: Int) throws {
        let size: CGFloat = 40
        let font = try loadFont(period: period, inverted: inverted, size: size)
        for d in 0..<10 {
            let g = glyph(font, Unicode.Scalar(UInt8(48 + d)))
            #expect(g != 0, "digit \(d) has no glyph")
            #expect(abs(advance(font, g) - size) < 0.01, "digit \(d) must be one em wide")
            let opaque = TimerMaskSchedule.pulseIsOpaque(elapsedSeconds: d, period: period, inverted: inverted)
            #expect(isSquare(font, g, size: size) == opaque, "digit \(d), period \(period), inverted \(inverted)")
            if !opaque { #expect(CTFontCreatePathForGlyph(font, g, nil).map { $0.isEmpty } ?? true) }
        }
        // Arabic-Indic digits behave like ASCII ones (timers follow the locale).
        #expect(isSquare(font, glyph(font, "\u{0660}"), size: size) == !inverted)
        for sep in [":", ".", ",", " ", "\u{202F}", "\u{200F}"] as [Unicode.Scalar] {
            let g = glyph(font, sep)
            #expect(g != 0, "separator U+\(String(sep.value, radix: 16)) missing")
            #expect(advance(font, g) == 0)
        }
    }
}
