import ActivityKit
import CoreText
import PetCore
import PetCoreUI
import SwiftUI
import UIKit

/// Why the pet might not show: are the pulse fonts usable in the app process,
/// and which way of drawing a timer with them works on this iPhone. The widget
/// extension shows its own check under the expanded island.
struct DiagnosticsView: View {
    @Environment(PetActivityController.self) private var controller
    @Environment(PetLibraryStore.self) private var library
    @State private var checks = PulseFonts.checks + PulseFonts.fastChecks
    @State private var measuring = false
    @State private var start = Date().flooredToSecond.addingTimeInterval(-60)
    @AppStorage(AppSettings.Key.fpsProbe) private var fpsProbe = false
    @AppStorage(AppSettings.Key.walk) private var walk = true
    @AppStorage(AppSettings.Key.islandOutline) private var islandOutline = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let side: CGFloat = 24
    private let period = 2

    var body: some View {
        Form {
            Section {
                LabeledContent("iOS") { Text(verbatim: UIDevice.current.systemVersion) }
                LabeledContent("Model") { Text(verbatim: DeviceInfo.modelIdentifier) }
                LabeledContent("Screen") { Text(verbatim: DeviceInfo.screen) }
                LabeledContent("Animation") {
                    if PetAnimators.timerAvailable { Text("Available") } else { Text("Not available") }
                }
                LabeledContent {
                    if PulseFonts.fastAvailable { Text("Available") } else { Text("Not available") }
                } label: {
                    Text(verbatim: "4 fps")
                }
            } header: {
                Text("This iPhone")
            }

            islandHealth

            wanderingPet

            Section {
                Toggle("Smoothness test in the island", isOn: $fpsProbe)
                    .onChange(of: fpsProbe) {
                        Task { await controller.start(animation: controller.current?.animation ?? .idle) }
                    }
            } header: {
                Text("Smoother animation (test)")
            } footer: {
                Text("While it is on, the island shows a test instead of the pet: on the left a stopwatch, on the right a red square and four coloured ones. Close the app and watch: if the four coloured squares light up one after the other within every second, lively animations move at 4 frames per second. Turn it off to get the pet back.")
            }

            Section {
                ForEach(TimerMaskSchedule.fontPeriods, id: \.self) { fontRow($0) }
                ForEach(TimerMaskSchedule.fontPeriods, id: \.self) { fontRow($0, inverted: true) }
            } header: {
                Text("Mask fonts (app)")
            } footer: {
                Text("Each font must answer with its own name. Error 105 means it was already registered at launch, which is fine.")
            }

            Section {
                testRow("A", "timerInterval · custom(size:)") { timer.font(.custom(name, size: side)) }
                testRow("B", "timerInterval · custom(fixedSize:)") { timer.font(.custom(name, fixedSize: side)) }
                testRow("C", "timerInterval · Font(CTFont)") {
                    timer.font(Font(CTFontCreateWithName(name as CFString, side, nil)))
                }
                testRow("D", "timerInterval · Font(UIFont)") {
                    if let ui = UIFont(name: name, size: side) {
                        // UIFont is toll-free bridged to CTFont.
                        timer.font(Font(unsafeBitCast(ui, to: CTFont.self)))
                    } else {
                        Text(verbatim: "UIFont nil").font(.caption)
                    }
                }
                testRow("E", "timerInterval · monospacedDigit") {
                    timer.font(.custom(name, size: side).monospacedDigit())
                }
                testRow("F", "Text(date, style: .timer)") {
                    Text(start, style: .timer).font(.custom(name, size: side))
                }
                maskRow("G", "mask v1") { LegacyPulseMask(start: start, period: period, cell: side) }
                maskRow("H", "mask v2") { PulseMask(start: start, period: period).frame(width: side, height: side) }
                testRow("I", "system font (reference)") { timer.font(.system(size: side * 0.8)) }
            } header: {
                Text("Live tests")
            } footer: {
                Text("Inside the app iOS draws timers with the system font, so A–H show digits here: that is expected, and the app animates the pet with code. The island does use the font: with “Show where the pixels come from” on, the expanded island shows test D, which must blink.")
            }

            Section {
                if controller.activities.isEmpty {
                    Text("No Live Activities")
                }
                ForEach(controller.activities) { activity in
                    LabeledContent {
                        Text(verbatim: "\(activity.state)")
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: String(activity.id.prefix(8)))
                                .font(.caption.monospaced())
                            if activity.state == .pending, let at = controller.returnsAt {
                                Text("Shift change after 8 hours: starts \(at, format: .dateTime.hour().minute())")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                LabeledContent("Limit (open + scheduled)") {
                    if let m = controller.measuredLimit {
                        Text(verbatim: "\(m)")
                    } else {
                        Text("\(controller.activityLimit) (not measured yet)")
                    }
                }
                Button {
                    measuring = true
                    Task {
                        _ = await controller.measureLimit()
                        measuring = false
                    }
                } label: {
                    if measuring { Text("Measuring…") } else { Text("Measure the limit") }
                }
                .disabled(measuring)
                .accessibilityIdentifier("diagnostics.measureLimit")
                LabeledContent("App Group") {
                    if let id = controller.appGroupID { Text(verbatim: id) } else { Text("Not available") }
                }
                LabeledContent("Library") {
                    Text(verbatim: library.lastError.map { "\(library.location): \($0)" } ?? library.location)
                }
            } header: {
                Text("Live Activities")
            } footer: {
                Text("The pending activity is intended: iOS starts it when the current one reaches 8 hours. Without the App Group (free signing) the pet travels inside the Live Activity data. Isolina keeps open and scheduled activities at least one below the limit; the measurement schedules test activities far ahead and ends them at once.")
            }
        }
        .accessibilityIdentifier("diagnostics.fonts")
        .scrollContentBackground(.hidden)
        .background(CandyBackground())
        .navigationTitle(Text("Diagnostics"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            checks = PulseFonts.checks + PulseFonts.fastChecks
            controller.refresh()
        }
    }

    private var name: String { TimerMaskSchedule.fontName(period: period) }

    private var timer: Text {
        Text(timerInterval: start...start.addingTimeInterval(TimerMaskSchedule.timerSpan), countsDown: false)
    }

    private func fontRow(_ period: Int, inverted: Bool = false) -> some View {
        let name = TimerMaskSchedule.fontName(period: period, inverted: inverted)
        let file = TimerMaskSchedule.fontFileName(period: period, inverted: inverted)
        let check = checks.first { $0.period == period && $0.inverted == inverted }
            ?? PulseFonts.check(period: period, inverted: inverted)
        let family = "IsolinaPulse\(inverted ? "Not" : "")\(period)"
        let before = LaunchFontReport.before.first { $0.period == period && $0.inverted == inverted }
        let registration = LaunchFontReport.registrations.first { $0.file == file }
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(verbatim: name).font(.subheadline.monospaced().weight(.semibold))
                Spacer()
                Image(systemName: check.isAvailable ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .foregroundStyle(check.isAvailable ? Color.green : Color.red)
            }
            line("UIFont(name:size:)", UIFont(name: name, size: 17)?.fontName ?? "nil")
            line("CTFont", check.resolved)
            line("familyNames", UIFont.familyNames.contains(family) ? "✓ \(family)" : "✗ \(family)")
            line("glyphs 0/1", check.glyphsOK ? "✓" : "✗")
            line("launch", before.map { $0.isAvailable ? "✓" : "✗ \($0.resolved)" } ?? "—")
            line("register", registration.map { describe($0) } ?? "—")
        }
        .padding(.vertical, 2)
    }

    /// Did the pet vanish because the extension stopped drawing it or because
    /// its Live Activity was closed? What the app found when it was opened.
    private var islandHealth: some View {
        Section {
            if let last = controller.openings.first {
                LabeledContent("Last opening") { Text(last.at, format: .dateTime.hour().minute().second()) }
                LabeledContent("Live Activity") { found(last.found) }
                Text(verdict(last.found))
                    .font(.footnote)
                    .foregroundStyle(last.found == .active ? Theme.rose : Color.secondary)
                ForEach(controller.openings.dropFirst()) { check in
                    LabeledContent {
                        found(check.found)
                    } label: {
                        Text(check.at, format: .dateTime.day().month().hour().minute())
                    }
                    .font(.caption)
                }
            } else {
                Text("No openings recorded yet")
            }
        } header: {
            Text("Island health")
        } footer: {
            Text("Each time it opens, the app notes whether the pet's Live Activity was still running, before bringing the pet back.")
        }
    }

    @ViewBuilder
    private func found(_ found: OpeningCheck.Found) -> some View {
        switch found {
        case .active: Text("Still active")
        case .closed: Text("Closed")
        case .missing: Text("Not there")
        case .atHome: Text("Pet at home")
        }
    }

    private func verdict(_ found: OpeningCheck.Found) -> LocalizedStringKey {
        switch found {
        case .active:
            "The Live Activity was still active: if the pet had vanished from the island, the widget extension was not drawing it (a crash or too much memory)."
        case .closed:
            "The Live Activity had been closed, by iOS or from the Lock Screen: that is why the pet had left the island."
        case .missing:
            "There was no Live Activity: it had been closed and removed, so the pet had left the island."
        case .atHome:
            "The pet was at home: you had brought it back from the island."
        }
    }

    /// Why the wandering pet may not show: model, island found or estimated,
    /// where it is, and an outline to compare with the real island.
    private var wanderingPet: some View {
        let geometry = IslandGeometry.current(windowWidth: DeviceInfo.windowWidth)
        return Section {
            LabeledContent("Model") { Text(verbatim: DeviceInfo.modelIdentifier) }
            LabeledContent("Island geometry") {
                switch geometry?.source {
                case .table: Text("Model table")
                case .estimate: Text("Estimated from the screen")
                case nil: Text("Not found")
                }
            }
            if let r = geometry?.rect {
                LabeledContent("Island (points)") {
                    Text(verbatim: String(format: "x %.1f · y %.1f · %.1f × %.1f", r.minX, r.minY, r.width, r.height))
                }
            }
            LabeledContent("In Settings") { if walk { Text("Turned on") } else { Text("Turned off") } }
            LabeledContent("Reduce Motion") { if reduceMotion { Text("Turned on") } else { Text("Turned off") } }
            Toggle("Show island outline", isOn: $islandOutline)
        } header: {
            Text("Wandering pet")
        } footer: {
            Text("The outline is drawn where the app thinks the island is: if it matches, the black island covers the pink fill and an even ring shows around it.")
        }
    }

    private func describe(_ registration: PulseFonts.Registration) -> String {
        guard let code = registration.errorCode else { return "✓ registered now" }
        return "\(registration.ok ? "✓" : "✗") \(code) \(registration.errorText ?? "")"
    }

    private func line(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: label).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(verbatim: value).multilineTextAlignment(.trailing)
        }
        .font(.caption.monospaced())
    }

    /// One live test: the last digit alone (as the masks use it), then the
    /// whole timer, both in pink.
    private func testRow<Content: View>(_ letter: String, _ title: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        let label = content()
        return HStack(spacing: 12) {
            Text(verbatim: letter).font(.headline.monospaced())
            GeometryReader { _ in
                label
                    .frame(width: side * 9, height: side, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
                    .offset(x: -side * 8)
            }
            .frame(width: side, height: side)
            .clipped()
            .overlay(Rectangle().stroke(Theme.sky.opacity(0.7), lineWidth: 0.5))
            label
                .lineLimit(1)
                .frame(width: side * 4, height: side, alignment: .leading)
                .clipped()
            Text(verbatim: title).font(.caption2.monospaced()).foregroundStyle(.secondary)
        }
        .foregroundStyle(Theme.pink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(letter) \(title)"))
    }

    private func maskRow<MaskContent: View>(_ letter: String, _ title: String,
                                      @ViewBuilder shape: () -> MaskContent) -> some View {
        let maskView = shape()
        return HStack(spacing: 12) {
            Text(verbatim: letter).font(.headline.monospaced())
            Theme.pink
                .frame(width: side, height: side)
                .mask { maskView }
                .overlay(Rectangle().stroke(Theme.sky.opacity(0.7), lineWidth: 0.5))
            Text(verbatim: title).font(.caption2.monospaced()).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(letter) \(title)"))
    }
}

/// Model identifier and screen of this iPhone (the simulator reports the
/// model it simulates).
enum DeviceInfo {
    static var isSimulator: Bool { ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] != nil }

    /// "iPhone18,1" (the simulated model in the simulator).
    static var model: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    static var modelIdentifier: String { isSimulator ? model + " (simulator)" : model }

    /// Width of the app's window (portrait, full screen).
    @MainActor static var windowWidth: CGFloat {
        (UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)?
            .screen.bounds.width ?? 0
    }

    @MainActor static var screen: String {
        guard let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen else { return "?" }
        let px = screen.nativeBounds.size
        let pt = screen.bounds.size
        return "\(Int(px.width))×\(Int(px.height)) px · \(Int(pt.width))×\(Int(pt.height)) pt"
    }
}
