import PetCore
import PetCoreUI
import SwiftUI
import UIKit

struct HomeView: View {
    @Environment(PetActivityController.self) private var controller
    @Environment(PetLibraryStore.self) private var store
    @AppStorage(AppSettings.Key.petID) private var petID = BuiltInPets.nuvola.id
    @AppStorage(AppSettings.Key.mode) private var mode: PetAnimationMode = .timer
    @AppStorage(AppSettings.Key.walk) private var walk = true
    @State private var animation: PetAnimationKind = .idle
    @State private var cheering = false
    @State private var hearts: [HeartSpark] = []
    @State private var taps = 0
    @State private var working = false
    @State private var epoch = Date()
    /// Bumped when the Home comes back or the pet changes: the big pet is
    /// made again, so its animation never stays frozen.
    @State private var stageToken = 0

    private var pet: PetLibrary.Entry { store.entryOrDefault(id: petID) }
    private var art: PetArtwork { store.artwork(pet) }
    private var day: DayController { DayController.shared }
    /// "The pet's day" decides the pose (unless everything is off).
    private var dayActivity: DayActivity? {
        DayController.isActive && day.decision.reason != .idle ? day.decision.activity : nil
    }
    private var shown: PetAnimationKind {
        cheering ? .happy : (dayActivity == nil ? animation : day.decision.animation)
    }
    private var shownImages: (body: [CGImage], face: [CGImage]) {
        let images = cheering ? store.islandImages(pet, .happy)
            : store.dayImages(pet, dayActivity, wear: DayController.isActive ? day.decision.wear : [], kind: shown)
        // Identical poses share one image: count the different ones.
        guard Set(images.body.map(ObjectIdentifier.init)).count <= 1 else { return images }
        // A single frame would stand still: the closest lively clip instead.
        for kind in [PetAnimationKind.idle, .happy, .blink] {
            let other = store.islandImages(pet, kind)
            if Set(other.body.map(ObjectIdentifier.init)).count > 1 { return other }
        }
        return images
    }
    private var inIsland: Bool { controller.current != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    header
                    stage
                    status
                    mainButton
                    if !controller.activitiesEnabled { disabledCard }
                    if let error = controller.lastError {
                        Text(verbatim: error)
                            .font(.footnote)
                            .foregroundStyle(Theme.rose)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if DayController.isActive {
                        daySection
                    } else {
                        animationPicker
                    }
                    IslandPreviewsSection(model: previewModel)
                    BackupReminderCard()
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
                // Room under the island for the wandering pet.
                .padding(.top, walk ? 34 : 0)
            }
            .scrollIndicators(.hidden)
            .courtyardScrolling()
            .background(CandyBackground())
        }
        .onAppear {
            controller.refresh()
            if let current = controller.current { animation = current.animation }
            stageToken += 1
            epoch = Date()
        }
        .onChange(of: petID) {
            stageToken += 1
            epoch = Date()
        }
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("Your pet")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.plum.opacity(0.6))
            Text(verbatim: pet.name)
                .font(.system(size: 40, weight: .heavy, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [Theme.rose, Theme.lilac], startPoint: .leading,
                                                endPoint: .trailing))
        }
        .padding(.top, 12)
    }

    private var stage: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.white.opacity(0.9), Theme.pink.opacity(0.0)], center: .center,
                                     startRadius: 10, endRadius: 150))
                .frame(width: 280, height: 280)
            PetStageView(frames: shownImages.body, pixels: art.frameSize,
                         pointsPerPixel: 6, epoch: epoch,
                         framesPerSecond: art.clip(shown).fps > 1 ? Double(art.clip(shown).fps) : 2,
                         calm: UserDefaults.standard.bool(forKey: "uiTestReduceMotion"))
                .id("\(pet.id)|\(pet.style.rawValue)|\(shown.rawValue)|\(dayActivity?.rawValue ?? "")|\(stageToken)")
            ForEach(hearts) { FloatingHeart(spark: $0) }
        }
        .frame(height: 250)
        .contentShape(Rectangle())
        .onTapGesture { cuddle() }
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(pet.name), \(PetText.caption(shown))"))
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Double tap to cuddle"))
        .accessibilityIdentifier("home.stage")
    }

    @ViewBuilder private var status: some View {
        HStack(spacing: 8) {
            if let until = controller.islandUntil {
                chip(systemImage: "sparkles") { Text("In the island until \(until, style: .time)") }
            } else if inIsland {
                chip(systemImage: "sparkles") { Text("In the island") }
            } else if let back = controller.returnsAt {
                chip(systemImage: "moon.zzz.fill") { Text("Back at \(back, style: .time)") }
            } else {
                chip(systemImage: "house.fill") { Text("At home with you") }
            }
            if inIsland, let back = controller.returnsAt {
                chip(systemImage: "arrow.clockwise") { Text("then back at \(back, style: .time)") }
            }
        }
        .font(.footnote.weight(.semibold))
    }

    private func chip<Content: View>(systemImage: String, @ViewBuilder label: () -> Content) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
            label()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .foregroundStyle(Theme.plum)
        .background(Capsule().fill(Color.white.opacity(0.75)))
    }

    private var mainButton: some View {
        Button {
            Task {
                working = true
                if inIsland {
                    await controller.stop()
                } else {
                    await controller.start(animation: animation)
                    epoch = Date()
                }
                working = false
            }
        } label: {
            if inIsland {
                Label("Bring \(pet.name) home", systemImage: "house.fill")
            } else {
                Label("Put \(pet.name) in the island", systemImage: "sparkles")
            }
        }
        .buttonStyle(CandyButtonStyle(colors: inIsland ? [Theme.lilac, Theme.sky] : [Theme.blush, Theme.lilac]))
        .disabled(working)
        .sensoryFeedback(.success, trigger: controller.current?.id)
    }

    private var disabledCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Label("Live Activities are off", systemImage: "exclamationmark.bubble.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.rose)
                Text("Open Settings › Isolina and turn on Live Activities, then come back here.")
                    .font(.subheadline)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .font(.subheadline.weight(.bold))
            }
        }
    }

    private var animationPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What is \(pet.name) doing?")
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.plum)
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(art.availableAnimations, id: \.self) { kind in
                        Button { select(kind) } label: {
                            VStack(spacing: 6) {
                                PixelImageView(store.thumbnail(pet, kind), size: CGSize(width: 48, height: 48))
                                Text(verbatim: PetText.animationName(kind))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.plum)
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(kind == animation ? Theme.pink.opacity(0.55) : Color.white.opacity(0.6)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: PetText.animationName(kind)))
                        .accessibilityAddTraits(kind == animation ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
            .sensoryFeedback(.selection, trigger: animation)
        }
    }

    /// "What is Nuvola doing?": the activity and why, then three rows:
    /// "Automatic" (with its reason), "Mood" (the 11 animations) and
    /// "Activities" (the day's ones, dancing too). A choice by hand lasts an
    /// hour, with the time left.
    private var daySection: some View {
        let d = day.decision
        return VStack(alignment: .leading, spacing: 12) {
            Text("What is \(pet.name) doing?")
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.plum)
            HStack(spacing: 12) {
                Image(systemName: d.mood == nil ? DayTexts.icon(d.activity) : "face.smiling")
                    .font(.title2)
                    .foregroundStyle(Theme.rose)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: d.mood.map { PetText.caption($0) } ?? PetText.caption(d.activity))
                        .font(.headline)
                    Text(verbatim: DayTexts.reason(d.reason))
                        .font(.subheadline)
                        .foregroundStyle(Theme.plum.opacity(0.7))
                    if let manual = day.manual {
                        HStack(spacing: 4) {
                            Text("Automatic again in")
                            Text(timerInterval: Date()...manual.until, countsDown: true)
                                .monospacedDigit()
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.rose)
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.plum)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.75)))
            Button { day.choose(nil) } label: {
                Label("Automatic", systemImage: "wand.and.stars")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(day.manual == nil ? Theme.pink.opacity(0.55) : Color.white.opacity(0.6)))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.plum)
            .accessibilityAddTraits(day.manual == nil ? .isSelected : [])
            .accessibilityIdentifier("day.automatic")
            choiceRow(Text("Mood")) {
                ForEach(art.availableAnimations, id: \.self) { kind in
                    dayChoice(Text(verbatim: PetText.animationName(kind)),
                              frames: store.islandImages(pet, kind).body,
                              on: day.manual?.mood == kind) { day.choose(mood: kind) }
                        .accessibilityIdentifier("day.mood.\(kind.rawValue)")
                }
            }
            choiceRow(Text("Activities")) {
                ForEach(DayActivity.pickable, id: \.self) { a in
                    dayChoice(Text(verbatim: PetText.caption(a)),
                              frames: store.dayImages(pet, a, wear: [], kind: a.animation).body,
                              on: day.manual?.mood == nil && day.manual?.activity == a) { day.choose(a) }
                        .accessibilityIdentifier("day.activity.\(a.rawValue)")
                }
            }
            NavigationLink {
                DiaryView(petName: pet.name)
            } label: {
                Label("Today with \(pet.name)", systemImage: "book.pages.fill")
                    .font(.subheadline.weight(.bold))
            }
        }
    }

    private func choiceRow(_ title: Text, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            title
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.plum.opacity(0.7))
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) { content() }
            }
            .scrollIndicators(.hidden)
            .sensoryFeedback(.selection, trigger: day.manual)
        }
    }

    /// A choice with the pet doing it, animated (slowly, cheaply: 1 fps).
    private func dayChoice(_ label: Text, frames: [CGImage], on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                PetStageView(frames: frames, pixels: art.frameSize, pointsPerPixel: 1.5, epoch: epoch,
                             framesPerSecond: 2, calm: true)
                    .frame(width: 48, height: 48)
                label
                    .font(.caption.weight(.bold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Theme.plum)
            .frame(width: 84, height: 96)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(on ? Theme.pink.opacity(0.55) : Color.white.opacity(0.6)))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var previewModel: PetIslandModel {
        PetIslandModel(artwork: art, animation: shown, name: pet.name,
                       caption: dayActivity.map { PetText.caption($0) } ?? PetText.caption(shown),
                       togetherLabel: PetText.together, mode: mode, epoch: epoch,
                       startedAt: controller.togetherSince ?? epoch, style: pet.style,
                       images: shownImages)
    }

    private func select(_ kind: PetAnimationKind) {
        animation = kind
        epoch = Date()
        Task { await controller.setAnimation(kind) }
    }

    private func cuddle() {
        taps += 1
        let symbols = ["heart.fill", "sparkle", "heart.fill"]
        let spark = HeartSpark(x: CGFloat.random(in: -70...70), symbol: symbols[taps % symbols.count])
        hearts.append(spark)
        cheering = true
        let count = taps
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            hearts.removeAll { $0.id == spark.id }
            try? await Task.sleep(for: .seconds(1.0))
            if taps == count { cheering = false }
        }
    }
}
