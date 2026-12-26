import Darwin
import PetCore
import PetCoreUI
import SwiftUI
import WidgetKit

/// UI tests (CI): every widget family of the active pet at its real size,
/// drawn with the widget's own views and timeline, and the memory its
/// drawings take (the simulator cannot add widgets to the Home Screen).
struct WidgetGalleryView: View {
    private let entries: [PetWidgetEntry]
    private let memory: String

    /// `snapshot`: the island's (no App Group), with the widget set to
    /// "Active pet" and its source shown; nil, the app's file.
    init(snapshot island: WidgetSnapshot? = nil) {
        let before = Self.footprintMB()
        var snapshot = island ?? WidgetFeed.snapshot()
        snapshot.written = .now
        var entries = PetWidgetEntry.timeline(snapshot, petID: island == nil ? nil : PetWidgetEntity.activeID)
        if island != nil {
            for i in entries.indices { entries[i].source = "island · activity 1" }
        }
        // What one timeline costs: the model of every entry, as WidgetKit draws them ahead.
        let models = entries.map { $0.model() }
        let images = models.reduce(0) { sum, m in
            sum + (m.body + m.face + m.badge).reduce(0) { $0 + $1.bytesPerRow * $1.height }
        }
        let after = Self.footprintMB()
        self.entries = entries
        memory = String(format: "widget-memory entries=%d imagesMB=%.2f deltaMB=%.1f footprintMB=%.1f payloadKB=%.1f",
                        entries.count, Double(images) / 1_048_576, after - before, after,
                        Double((try? JSONEncoder().encode(snapshot))?.count ?? 0) / 1024)
            + " source=\(island == nil ? "file" : "island") pet=\(snapshot.active.id) activity=\(entries[0].step.activity.rawValue)"
        print(memory)
    }

    var body: some View {
        let entry = entries[0]
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: memory)
                    .font(.caption2.monospaced())
                    .accessibilityIdentifier("widget.memory")
                HStack(spacing: 14) {
                    tile(entry, .systemSmall, width: 170, height: 170)
                    lock(entry, .accessoryCircular, width: 72, height: 72)
                }
                tile(entry, .systemMedium, width: 364, height: 170)
                // Home Screen with tinted icons: the rest follows the tint, the pet keeps its colours
                // (the system's tint itself is only drawn on the phone).
                PetHomeWidgetView(entry: entry, forcedFamily: .systemMedium)
                    .padding(16)
                    .frame(width: 364, height: 170)
                    .background(Color(red: 0.45, green: 0.2, blue: 0.1), in: RoundedRectangle(cornerRadius: 22))
                    .environment(\.widgetRenderingMode, .accented)
                    .environment(\.colorScheme, .dark)
                    .accessibilityIdentifier("widget.systemMedium.accented")
                tile(entry, .systemLarge, width: 364, height: 382)
                lock(entry, .accessoryRectangular, width: 172, height: 76)
                lock(entry, .accessoryInline, width: 300, height: 24)
                PetHomeWidgetView(entry: entry, forcedFamily: .systemSmall, forcedStandBy: true)
                    .frame(width: 340, height: 340)
                    .background(.black, in: RoundedRectangle(cornerRadius: 30))
                    .accessibilityIdentifier("widget.standBy")
                if entries.count > 1 {
                    Text(verbatim: "next: \(entries[1].date.formatted(date: .omitted, time: .shortened)) \(entries[1].caption)")
                        .font(.caption)
                }
            }
            .padding(16)
        }
        .background(Color(white: 0.85))
        .environment(\.petLivePreview, true)
    }

    private func tile(_ entry: PetWidgetEntry, _ family: WidgetFamily, width: CGFloat, height: CGFloat) -> some View {
        PetHomeWidgetView(entry: entry, forcedFamily: family)
            .padding(16)
            .frame(width: width, height: height)
            .background(Theme.candy, in: RoundedRectangle(cornerRadius: 22))
            .accessibilityIdentifier("widget.\(family)")
    }

    /// Lock Screen: on a dark wallpaper.
    private func lock(_ entry: PetWidgetEntry, _ family: WidgetFamily, width: CGFloat, height: CGFloat) -> some View {
        PetHomeWidgetView(entry: entry, forcedFamily: family)
            .frame(width: width, height: height)
            .foregroundStyle(.white)
            .padding(6)
            .background(Theme.night, in: RoundedRectangle(cornerRadius: 14))
            .environment(\.colorScheme, .dark)
            .accessibilityIdentifier("widget.\(family)")
    }

    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}

/// UI tests: the widgets as they are without the App Group, from the pet in
/// the island (waits for the Live Activity to start).
struct IslandWidgetGalleryView: View {
    @State private var snapshot: WidgetSnapshot?

    var body: some View {
        Group {
            if let snapshot { WidgetGalleryView(snapshot: snapshot) } else { ProgressView() }
        }
        .task {
            // The island of the pet chosen at launch (an earlier one may still be there).
            let id = AppSettings.current.petID
            for _ in 0..<40 where snapshot == nil {
                try? await Task.sleep(for: .milliseconds(500))
                if let live = IslandFeed.live(now: .now), live.active.id == id { snapshot = live }
            }
        }
    }
}
