import PetCore
import PetCoreUI
import SwiftUI

/// "Today with Nuvola": the day's timeline (time, activity, why), the last
/// 7 days, and "Share the day" as a pretty picture.
struct DiaryView: View {
    let petName: String
    @State private var dayOffset = 0
    @State private var shared: Image?

    private var day: DayController { DayController.shared }
    private var date: Date { Calendar.current.date(byAdding: .day, value: -dayOffset, to: Date()) ?? Date() }
    private var entries: [DayDiary.Entry] { day.diary.day(date) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker(selection: $dayOffset) {
                    ForEach(0..<7, id: \.self) { i in
                        let d = Calendar.current.date(byAdding: .day, value: -i, to: Date()) ?? Date()
                        Text(d, format: .dateTime.weekday(.abbreviated)).tag(i)
                    }
                } label: {
                    Text("Day")
                }
                .pickerStyle(.segmented)
                timeline
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.75)))
                if !entries.isEmpty, let shared {
                    ShareLink(item: shared, preview: SharePreview(Text("Today with \(petName)"), image: shared)) {
                        Label("Share the day", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(CandyButtonStyle())
                }
                Text("The diary stays on this iPhone and keeps 7 days.")
                    .font(.footnote)
                    .foregroundStyle(Theme.plum.opacity(0.6))
            }
            .padding(20)
        }
        .background(CandyBackground())
        .navigationTitle(Text("Today with \(petName)"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: makeShare)
        .onChange(of: dayOffset) { makeShare() }
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(date, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.headline)
                .foregroundStyle(Theme.plum)
            if entries.isEmpty {
                Text("Nothing yet on this day.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.plum.opacity(0.6))
            }
            ForEach(entries, id: \.self) { e in
                HStack(alignment: .top, spacing: 10) {
                    Text(e.at, format: .dateTime.hour().minute())
                        .font(.subheadline.monospacedDigit().weight(.bold))
                        .frame(width: 52, alignment: .leading)
                    Image(systemName: DayTexts.icon(e.activity))
                        .foregroundStyle(Theme.rose)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: PetText.caption(e.activity)).font(.subheadline.weight(.semibold))
                        Text(verbatim: DayTexts.reason(e.reason))
                            .font(.caption)
                            .foregroundStyle(Theme.plum.opacity(0.65))
                    }
                }
                .foregroundStyle(Theme.plum)
            }
        }
    }

    /// The picture shared: the timeline on the app's candy background.
    private func makeShare() {
        let card = VStack(alignment: .leading, spacing: 12) {
            Text("Today with \(petName)")
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.rose)
            timeline
        }
        .padding(24)
        .frame(width: 390)
        .background(CandyBackground())
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        shared = renderer.uiImage.map { Image(uiImage: $0) }
    }
}
