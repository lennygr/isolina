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

    /// The island and the Lock Screen draw the same model: built once, so
    /// both share the frames' images (half the images in memory).
    private struct Key: Equatable {
        var id: String
        var state: PetActivityAttributes.ContentState
        var isStale: Bool
    }
    nonisolated(unsafe) private static var last: (key: Key, model: PetIslandModel)?

    static func model(id: String, _ attributes: PetActivityAttributes, _ state: PetActivityAttributes.ContentState,
                      isStale: Bool, slot: String) -> PetIslandModel {
        IslandFeed.seen(attributes, state)
        let key = Key(id: id, state: state, isStale: isStale)
        // Which pet: CI checks that every pet of the memory budget was drawn.
        let pet = state.pet?.id ?? attributes.petID
        lock.lock()
        let shared = last.flatMap { $0.key == key ? $0.model : nil }
        lock.unlock()
        if let shared {
            let memory = footprint()
            log.notice("""
                render slot=\(slot, privacy: .public) clip=\(shared.animation.rawValue, privacy: .public) \
                style=\((state.pet?.style ?? .pixelKawaii).rawValue, privacy: .public) fps=\(shared.fps) \
                frames=\(shared.body.count) unique=\(Set(shared.body.map(ObjectIdentifier.init)).count) \
                ms=0.0 footprintMB=\(memory.now, format: .fixed(precision: 1)) \
                peakMB=\(memory.peak, format: .fixed(precision: 1)) shared pet=\(pet, privacy: .public)
                """)
            logAfter()
            return shared
        }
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
            peakMB=\(memory.peak, format: .fixed(precision: 1)) pet=\(pet, privacy: .public)
            """)
        if attributes.showsDiagnostics {
            let note = String(format: "%.0f ms · %.1f MB (max %.1f)", ms, memory.now, memory.peak)
            model.footnote = model.footnote.map { "\($0) · \(note)" } ?? note
        }
        logAfter()
        lock.lock()
        last = (key, model)
        lock.unlock()
        return model
    }

    /// Home and Lock Screen widgets: the timeline built, with the memory (CI budget).
    static func homeWidget(entries: Int, pet: String, source: String = "", activities: Int = 0) {
        let memory = footprint()
        log.notice("""
            homewidget entries=\(entries) footprintMB=\(memory.now, format: .fixed(precision: 1)) \
            peakMB=\(memory.peak, format: .fixed(precision: 1)) pet=\(pet, privacy: .public) \
            source=\(source, privacy: .public) activities=\(activities)
            """)
        logAfter()
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var afterPending = false

    /// The memory a moment after the last render, once SwiftUI has drawn the
    /// views (the CI budget check reads the peak).
    private static func logAfter() {
        lock.lock()
        defer { lock.unlock() }
        guard !afterPending else { return }
        afterPending = true
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.5) {
            lock.lock()
            afterPending = false
            lock.unlock()
            let memory = footprint()
            log.notice("""
                after footprintMB=\(memory.now, format: .fixed(precision: 1)) \
                peakMB=\(memory.peak, format: .fixed(precision: 1))
                """)
        }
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
