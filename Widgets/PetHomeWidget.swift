import PetCore
import SwiftUI
import WidgetKit

/// The pet on the Home Screen, the Lock Screen and in StandBy. The routine's
/// next changes are in the timeline: the pet changes with the app closed.
struct PetHomeWidget: Widget {
    static let kind = "PetHomeWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Self.kind, intent: PetWidgetIntent.self, provider: PetWidgetProvider()) { entry in
            PetHomeWidgetView(entry: entry)
        }
        .configurationDisplayName(Text("Your pet"))
        .description(Text("Your pet and what it is doing, animated like in the island."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct PetWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PetWidgetEntry {
        PetWidgetEntry.timeline(.fallback, petID: nil).first!
    }

    func snapshot(for configuration: PetWidgetIntent, in context: Context) async -> PetWidgetEntry {
        entries(configuration).first ?? placeholder(in: context)
    }

    func timeline(for configuration: PetWidgetIntent, in context: Context) async -> Timeline<PetWidgetEntry> {
        let entries = entries(configuration)
        WidgetPerf.homeWidget(entries: entries.count, pet: entries.first?.pet.id ?? "")
        // After the last change: worked out again from the same file.
        let end = (entries.last?.date ?? .now).addingTimeInterval(15 * 60)
        return Timeline(entries: entries, policy: .after(end))
    }

    private func entries(_ configuration: PetWidgetIntent) -> [PetWidgetEntry] {
        PetWidgetEntry.timeline(WidgetSnapshot.load() ?? .fallback, petID: configuration.pet?.id)
    }
}
