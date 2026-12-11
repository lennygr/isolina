import CoreGraphics
import CoreText
import Foundation
import PetCore

/// Checks, in the current process (app or widget extension), that the pulse
/// mask fonts are really there. Asking for a missing font silently gives the
/// system font, and the masks then turn into digit-shaped holes.
public enum PulseFonts {
    public struct Check: Sendable, Hashable {
        public var period: Int
        /// PostScript name asked for.
        public var requested: String
        /// PostScript name CoreText answered with (a system font when missing).
        public var resolved: String
        /// Digit 0 is a full 1 em square and digit 1 is empty, as in our font.
        public var glyphsOK: Bool

        public var isAvailable: Bool { resolved == requested && glyphsOK }
    }

    public static func check(period: Int) -> Check {
        let name = TimerMaskSchedule.fontName(period: period)
        let size: CGFloat = 100
        let font = CTFontCreateWithName(name as CFString, size, nil)
        let resolved = CTFontCopyPostScriptName(font) as String
        var glyphsOK = false
        if resolved == name {
            let chars: [UniChar] = [0x30, 0x31]
            var glyphs = [CGGlyph](repeating: 0, count: 2)
            if CTFontGetGlyphsForCharacters(font, chars, &glyphs, 2) {
                var rects = [CGRect](repeating: .zero, count: 2)
                _ = CTFontGetBoundingRectsForGlyphs(font, .horizontal, glyphs, &rects, 2)
                let full = rects[0].width >= size * 0.95 && rects[0].height >= size * 0.95
                let empty = period == 1 || rects[1].width < 1 || rects[1].height < 1
                glyphsOK = full && empty
            }
        }
        return Check(period: period, requested: name, resolved: resolved, glyphsOK: glyphsOK)
    }

    public static var checks: [Check] { TimerMaskSchedule.fontPeriods.map(check(period:)) }

    /// Computed once per process, on first use.
    public static let allAvailable: Bool = TimerMaskSchedule.fontPeriods.allSatisfy { check(period: $0).isAvailable }

    /// Outcome of an explicit registration of a bundled font file.
    public struct Registration: Sendable, Hashable {
        public var file: String
        /// nil: registered now. 105: already registered (by `UIAppFonts`).
        public var errorCode: Int?
        public var errorText: String?

        public var ok: Bool { errorCode == nil || errorCode == 105 }
    }

    /// Registers the pulse fonts of `bundle` for this process with
    /// `CTFontManagerRegisterFontsForURL`, reporting every error.
    public static func registerBundled(in bundle: Bundle) -> [Registration] {
        TimerMaskSchedule.fontPeriods.map { period in
            let file = TimerMaskSchedule.fontFileName(period: period)
            let base = (file as NSString).deletingPathExtension
            guard let url = bundle.url(forResource: base, withExtension: "ttf") else {
                return Registration(file: file, errorCode: -1, errorText: "file not in bundle")
            }
            var error: Unmanaged<CFError>?
            if CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
                return Registration(file: file, errorCode: nil, errorText: nil)
            }
            let cfError = error?.takeRetainedValue()
            let code = cfError.map { CFErrorGetCode($0) } ?? -2
            let text = cfError.map { CFErrorCopyDescription($0) as String } ?? "unknown error"
            return Registration(file: file, errorCode: code, errorText: text)
        }
    }
}
