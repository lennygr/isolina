import Darwin
import Foundation
import os
import PetCore
import PetCoreUI

/// Cost of drawing the pet in the Live Activity: time to build the frames
/// (art + styled images) and the extension's memory footprint, which iOS
/// caps for widget extensions (about 30 MB). Logged for CI (`log show`,
/// category `perf`); with Diagnostics on, also written under the expanded
/// island. SwiftUI's own rendering of the views is not included.
enum WidgetPerf {
    private static let log = Logger(subsystem: "com.leonardo.isolina.widgets", category: "perf")

    static func model(_ attributes: PetActivityAttributes, _ state: PetActivityAttributes.ContentState,
                      isStale: Bool, slot: String) -> PetIslandModel {
        if let lab = attributes.lab { MemLab.arm(lab) }
        let clock = ContinuousClock()
        let start = clock.now
        var model = PetIslandModel(attributes: attributes, state: state, isStale: isStale)
        let elapsed = clock.now - start
        let ms = Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15
        let memory = footprint()
        let unique = Set(model.body.map(ObjectIdentifier.init)).count
        let style = (state.pet?.style ?? .pixelKawaii).rawValue
        log.notice("""
            render slot=\(slot, privacy: .public) clip=\(model.animation.rawValue, privacy: .public) \
            style=\(style, privacy: .public) fps=\(model.fps) frames=\(model.body.count) unique=\(unique) \
            ms=\(ms, format: .fixed(precision: 1)) footprintMB=\(memory.now, format: .fixed(precision: 1)) \
            peakMB=\(memory.peak, format: .fixed(precision: 1)) lab=\(attributes.lab ?? "-", privacy: .public)
            """)
        if attributes.showsDiagnostics {
            let note = String(format: "%.0f ms · %.1f MB", ms, memory.now)
            model.footnote = model.footnote.map { "\($0) · \(note)" } ?? note
        }
        return model
    }

    /// Physical footprint (what iOS checks against the limit) and its peak, in MB.
    static func footprint() -> (now: Double, peak: Double) {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, 0) }
        let mb = 1024.0 * 1024.0
        return (Double(info.phys_footprint) / mb, Double(info.ledger_phys_footprint_peak) / mb)
    }
}

/// CI memory lab (branch memlab): each variant is drawn by a fresh widget
/// process, which logs its lifetime peak a few seconds later and exits, so
/// that the next variant starts from scratch.
enum MemLab {
    nonisolated(unsafe) private static var armed: String?
    private static let log = Logger(subsystem: "com.leonardo.isolina.widgets", category: "perf")

    static func arm(_ variant: String) {
        MaskLab.options = Set(variant.split(separator: "-").map(String.init))
        if let armed, armed != variant {
            log.notice("lab-mixed old=\(armed, privacy: .public) new=\(variant, privacy: .public)")
        }
        if variant.hasPrefix("seq") {
            let m = WidgetPerf.footprint()
            log.notice("""
                lab-step variant=\(variant, privacy: .public) footprintMB=\(m.now, format: .fixed(precision: 1)) \
                peakMB=\(m.peak, format: .fixed(precision: 1))
                """)
        }
        guard armed == nil else { return }
        armed = variant
        let start = WidgetPerf.footprint()
        DispatchQueue.global().asyncAfter(deadline: .now() + (variant.hasPrefix("seq") ? 28.5 : 3)) {
            let m = WidgetPerf.footprint()
            log.notice("""
                lab variant=\(variant, privacy: .public) startMB=\(start.now, format: .fixed(precision: 1)) \
                footprintMB=\(m.now, format: .fixed(precision: 1)) peakMB=\(m.peak, format: .fixed(precision: 1))
                """)
            usleep(200_000)
            exit(0)
        }
    }
}
