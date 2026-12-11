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
        /// The inverted font (4 fps).
        public var inverted: Bool
        /// PostScript name asked for.
        public var requested: String
        /// PostScript name CoreText answered with (a system font when missing).
        public var resolved: String
        /// Digit 0 is a full 1 em square and digit 1 is empty, as in our font
        /// (the other way round in the inverted one).
        public var glyphsOK: Bool

        public var isAvailable: Bool { resolved == requested && glyphsOK }
    }

    public static func check(period: Int, inverted: Bool = false) -> Check {
        let name = TimerMaskSchedule.fontName(period: period, inverted: inverted)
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
                let (on, off) = inverted ? (rects[1], rects[0]) : (rects[0], rects[1])
                let full = on.width >= size * 0.95 && on.height >= size * 0.95
                let empty = (period == 1 && !inverted) || off.width < 1 || off.height < 1
                glyphsOK = full && empty
            }
        }
        return Check(period: period, inverted: inverted, requested: name, resolved: resolved, glyphsOK: glyphsOK)
    }

    public static var checks: [Check] { TimerMaskSchedule.fontPeriods.map { check(period: $0) } }
    /// The inverted fonts, needed by 4 fps clips.
    public static var fastChecks: [Check] { TimerMaskSchedule.fontPeriods.map { check(period: $0, inverted: true) } }

    /// Computed once per process, on first use.
    public static let allAvailable: Bool = TimerMaskSchedule.fontPeriods.allSatisfy { check(period: $0).isAvailable }
    /// 4 fps clips can play: the inverted fonts are there too. Else they play at 1 fps.
    public static let fastAvailable: Bool = allAvailable
        && TimerMaskSchedule.fontPeriods.allSatisfy { check(period: $0, inverted: true).isAvailable }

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
        let files = [false, true].flatMap { inverted in
            TimerMaskSchedule.fontPeriods.map { TimerMaskSchedule.fontFileName(period: $0, inverted: inverted) }
        }
        return files.map { file in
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
