import Observation
import os
import SwiftUI

/// "Wandering pet": off, around the island, or in all the app (the courtyard).
enum WalkMode: String, CaseIterable, Identifiable {
    case off, island, app
    var id: String { rawValue }

    /// From the two settings (the old switch `walk` still turns it off).
    static func current(walk: Bool, mode: String) -> WalkMode {
        guard walk else { return .off }
        return WalkMode(rawValue: mode).flatMap { $0 == .off ? nil : $0 } ?? .app
    }
}

/// When the courtyard pet steps aside: creation screens, the keyboard, fast scrolling.
@MainActor @Observable
final class CourtyardState {
    static let shared = CourtyardState()
    var creating = 0
    var keyboard = false
    var scrolling = false
    var hides: Bool { creating > 0 || keyboard || scrolling }
}

extension View {
    /// A creation screen (Pet Maker, pixel editor, "Create from a photo"): the courtyard pet hides.
    func hidesCourtyard() -> some View {
        onAppear { CourtyardState.shared.creating += 1 }
            .onDisappear { CourtyardState.shared.creating = max(0, CourtyardState.shared.creating - 1) }
    }

    /// While this scroll view moves, the courtyard pet steps aside.
    func courtyardScrolling() -> some View {
        onScrollPhaseChange { _, phase in
            CourtyardState.shared.scrolling = phase == .interacting || phase == .decelerating
        }
    }
}

/// CI only (`-uiTestCpuLog YES`): the app's CPU use every 5 s, read by the
/// workflow with `log show` (the Home with the courtyard pet).
enum CpuLog {
    private static let log = Logger(subsystem: "com.leonardo.isolina", category: "cpu")

    static func startIfAsked() {
        guard UserDefaults.standard.bool(forKey: "uiTestCpuLog") else { return }
        Task.detached {
            var cpu = clock(), wall = ProcessInfo.processInfo.systemUptime
            while true {
                try? await Task.sleep(for: .seconds(5))
                let c = clock(), w = ProcessInfo.processInfo.systemUptime
                let percent = Double(c - cpu) / Double(CLOCKS_PER_SEC) / max(0.001, w - wall) * 100
                log.notice("cpu \(percent, format: .fixed(precision: 1), privacy: .public)%")
                cpu = c; wall = w
            }
        }
    }
}
