import PetCoreUI
import SwiftUI

// Frame-rate probe (Diagnostics and CI, `fpsProbe`): measures how often the
// system redraws time text in the Dynamic Island.
//
// Leading: a stopwatch with tenths of a second, in the system font.
// Trailing, one colour per cell, each a solid colour masked by a pulse timer:
// * red: the stopwatch tenths as a mask (`TenthsPulseMask`, period 2). With
//   ten redraws a second it flips ten times a second;
// * green, cyan, yellow, magenta: whole-second timer masks (`PulseMask`,
//   period 2) started a quarter of a second apart. If the system honours
//   fractions of a second they flip one after the other, else all together.
// The colours are pure so that CI can find them in a screen recording
// (`Tools/ci/measure_fps.py`).

struct FpsProbeLeading: View {
    let epoch: Date

    var body: some View {
        Text(.currentDate, format: .stopwatch(startingAt: epoch, showsHours: false, maxPrecision: .milliseconds(100)))
            .font(.system(size: 14, weight: .bold).monospacedDigit())
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

struct FpsProbeTrailing: View {
    let epoch: Date

    private static let quarterColors: [Color] = [
        Color(red: 0, green: 1, blue: 0), Color(red: 0, green: 1, blue: 1),
        Color(red: 1, green: 1, blue: 0), Color(red: 1, green: 0, blue: 1),
    ]

    var body: some View {
        HStack(spacing: 2) {
            cell(Color(red: 1, green: 0, blue: 0)) { TenthsPulseMask(start: epoch, period: 2) }
            ForEach(0..<4, id: \.self) { k in
                cell(Self.quarterColors[k]) {
                    PulseMask(start: epoch.addingTimeInterval(Double(k) / 4), period: 2)
                }
            }
        }
    }

    private func cell<Mask: View>(_ color: Color, @ViewBuilder mask: () -> Mask) -> some View {
        color
            .frame(width: 6, height: 14)
            .mask { mask().frame(width: 18, height: 18) }
    }
}
