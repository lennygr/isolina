import PetCore
import PetCoreUI
import SwiftUI
import UIKit

struct OnboardingView: View {
    let done: () -> Void
    @Environment(PetActivityController.self) private var controller
    @State private var page = 0
    @State private var epoch = Date()

    private var pet: PetDefinition { BuiltInPets.nuvola }
    private var art: PetArtwork { BuiltInPets.artwork(id: pet.id) ?? PetArtResolver.placeholder }

    var body: some View {
        TabView(selection: $page) {
            hello.tag(0)
            island.tag(1)
            ready.tag(2)
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .background(CandyBackground())
        .onAppear { controller.refresh() }
    }

    private var hello: some View {
        VStack(spacing: 18) {
            Spacer()
            PetStageView(frames: art.images(.idle), pixels: art.frameSize, pointsPerPixel: 7, epoch: epoch)
            Text("Hi! I'm \(pet.name)")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.rose)
            Text("A tiny pet that lives in your Dynamic Island.")
                .font(.title3.weight(.medium))
                .foregroundStyle(Theme.plum)
                .multilineTextAlignment(.center)
            Spacer()
            nextButton
        }
        .padding(28)
    }

    private var island: some View {
        VStack(spacing: 22) {
            Spacer()
            let model = PetIslandModel(artwork: art, animation: .love, name: pet.name,
                                       caption: PetText.caption(.love), togetherLabel: PetText.together,
                                       mode: .timer, epoch: epoch, startedAt: epoch)
            PreviewBadge()
            IslandMock(.compact, model: model)
            IslandMock(.expanded, model: model)
                .scaleEffect(0.85)
            Text("Always up there")
                .font(.title.weight(.heavy))
                .foregroundStyle(Theme.rose)
            Text("Long press the island to see \(pet.name) up close. No needs, no guilt: just cuddles.")
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.plum)
                .multilineTextAlignment(.center)
            Spacer()
            nextButton
        }
        .padding(28)
    }

    private var ready: some View {
        VStack(spacing: 18) {
            Spacer()
            PetStageView(frames: art.images(.happy), pixels: art.frameSize, pointsPerPixel: 6, epoch: epoch)
            Text("Ready?")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.rose)
            if controller.activitiesEnabled {
                Text("\(pet.name) will stay in the island for up to 8 hours, then come back by itself.")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.plum)
                    .multilineTextAlignment(.center)
            } else {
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
            Spacer()
            Button {
                Task {
                    await controller.start()
                    done()
                }
            } label: {
                Label("Put \(pet.name) in the island", systemImage: "sparkles")
            }
            .buttonStyle(CandyButtonStyle())
            .disabled(!controller.activitiesEnabled)
            Button("Later") { done() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.plum.opacity(0.7))
        }
        .padding(28)
    }

    private var nextButton: some View {
        Button {
            withAnimation { page += 1 }
        } label: {
            Text("Next")
        }
        .buttonStyle(CandyButtonStyle())
        .padding(.bottom, 24)
    }
}
