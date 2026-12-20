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

    private var pet: PetLibrary.Entry { store.entryOrDefault(id: petID) }
    private var art: PetArtwork { store.artwork(pet) }
    private var shown: PetAnimationKind { cheering ? .happy : animation }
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
                    animationPicker
                    IslandPreviewsSection(model: previewModel)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
                // Room under the island for the wandering pet.
                .padding(.top, walk ? 34 : 0)
            }
            .scrollIndicators(.hidden)
            .background(CandyBackground())
        }
        .onAppear {
            controller.refresh()
            if let current = controller.current { animation = current.animation }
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
            PetStageView(frames: store.images(pet, shown), pixels: art.frameSize,
                         pointsPerPixel: 6, epoch: epoch,
                         framesPerSecond: art.clip(shown).fps > 1 ? Double(art.clip(shown).fps) : 2)
                .id("\(pet.id)|\(pet.style.rawValue)|\(shown.rawValue)")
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

    private var previewModel: PetIslandModel {
        PetIslandModel(artwork: art, animation: shown, name: pet.name, caption: PetText.caption(shown),
                       togetherLabel: PetText.together, mode: mode, epoch: epoch,
                       startedAt: controller.togetherSince ?? epoch, style: pet.style,
                       images: store.islandImages(pet, shown))
    }

    private func select(_ kind: PetAnimationKind) {
        animation = kind
        epoch = Date()
        PetSounds.play(PetSoundCue.cue(for: kind), for: pet, text: PetText.caption(kind))
        Task { await controller.setAnimation(kind) }
    }

    private func cuddle() {
        taps += 1
        PetSounds.cuddle(taps, pet: pet)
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
