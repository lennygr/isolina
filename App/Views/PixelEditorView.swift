import PetCore
import PetCoreUI
import PhotosUI
import SwiftUI
import UIKit

/// "Touch up" for a pet pixelated from a photo: brush and eraser on its
/// 32 x 32 drawing, palette, eye position, mirror, accessories, and
/// "Improve the poses" with a photo from the side (run) and one lying down
/// (sleep). The photos are used and forgotten.
struct PixelEditorView: View {
    @Binding var pet: PixelPet
    @State private var erasing = false
    @State private var colorIndex: UInt8 = PixelPet.fur
    @State private var sideItem: PhotosPickerItem?
    @State private var lyingItem: PhotosPickerItem?
    @State private var working = false
    @State private var failure: LocalizedStringKey?

    private let side = PixelPetRig.frameSize.width

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            canvas
            Picker(selection: $erasing) {
                Label("Brush", systemImage: "paintbrush.pointed.fill").tag(false)
                Label("Eraser", systemImage: "eraser.fill").tag(true)
            } label: {
                Text("Tool")
            }
            .pickerStyle(.segmented)
            palette
            HStack(spacing: 8) {
                Text("Eyes")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.plum)
                Spacer()
                arrow("arrow.left", dx: -1, dy: 0, Text("Eyes left"))
                arrow("arrow.up", dx: 0, dy: -1, Text("Eyes up"))
                arrow("arrow.down", dx: 0, dy: 1, Text("Eyes down"))
                arrow("arrow.right", dx: 1, dy: 0, Text("Eyes right"))
                Button { pet.mirror() } label: {
                    Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right.fill")
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.white.opacity(0.75)))
                }
                .accessibilityLabel(Text("Mirror"))
            }
            .foregroundStyle(Theme.plum)
            accessories
            poses
            if let failure {
                Text(failure)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.rose)
            }
        }
        .buttonStyle(.plain)
        .onChange(of: sideItem) { _, item in addPose(item, "run") }
        .onChange(of: lyingItem) { _, item in addPose(item, "sleep") }
    }

    // MARK: Canvas

    private var canvas: some View {
        let art = PixelPetRig.artwork(pet, fast: false)
        let frame = art.clip(.idle).frames.first ?? PixelSprite(width: side, height: side)
        let palette = art.palette
        return GeometryReader { geo in
            let cell = geo.size.width / CGFloat(side)
            Canvas { context, _ in
                for y in 0..<side {
                    for x in 0..<side {
                        let rect = CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell)
                        let index = Int(frame[x, y])
                        if index == 0 || index >= palette.count {
                            context.fill(Path(rect), with: .color((x + y) % 2 == 0 ? .white : Color(white: 0.93)))
                        } else {
                            let c = palette[index]
                            context.fill(Path(rect), with: .color(Color(.sRGB, red: Double(c.r) / 255,
                                                                        green: Double(c.g) / 255,
                                                                        blue: Double(c.b) / 255)))
                        }
                    }
                }
            }
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let x = Int(drag.location.x / cell), y = Int(drag.location.y / cell)
                guard x >= 0, y >= 0, x < side, y < side else { return }
                pet.paint(x: x, y: y, index: erasing ? 0 : colorIndex)
            })
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityLabel(Text("Drawing, 32 by 32 pixels"))
    }

    // MARK: Palette

    private var palette: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(1...pet.colors.count, id: \.self) { i in
                        let index = UInt8(i)
                        Button {
                            colorIndex = index
                            erasing = false
                        } label: {
                            swatch(pet.colors[i - 1], on: index == colorIndex && !erasing)
                        }
                        .accessibilityLabel(Text("Colour \(i)"))
                        .accessibilityAddTraits(index == colorIndex ? .isSelected : [])
                    }
                }
                .padding(2)
            }
            .scrollIndicators(.hidden)
            ColorPicker(selection: Binding(
                get: { color(pet.colors[Int(colorIndex) - 1]) },
                set: { pet.setColor(colorIndex, rgb($0)) }), supportsOpacity: false) {
                Text("Change this colour")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.plum)
            }
        }
    }

    private func swatch(_ rgb: UInt32, on: Bool) -> some View {
        let ring: Color = on ? Theme.rose : Color.white
        return Circle()
            .fill(color(rgb))
            .frame(width: 32, height: 32)
            .overlay(Circle().stroke(ring, lineWidth: 3))
    }

    private func color(_ rgb: UInt32) -> Color {
        Color(.sRGB, red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255,
              blue: Double(rgb & 0xFF) / 255)
    }

    private func rgb(_ color: Color) -> UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        let c = { (v: CGFloat) in UInt32(max(0, min(255, (v * 255).rounded()))) }
        return c(r) << 16 | c(g) << 8 | c(b)
    }

    private func arrow(_ icon: String, dx: Int, dy: Int, _ label: Text) -> some View {
        Button { pet.moveEyes(dx: dx, dy: dy) } label: {
            Image(systemName: icon)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.white.opacity(0.75)))
        }
        .accessibilityLabel(label)
    }

    // MARK: Accessories

    private var accessories: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Accessories")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.plum)
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(PixelPet.wearable, id: \.self) { item in
                        let on = pet.accessories?.contains(item) == true
                        Button { pet.toggle(item) } label: {
                            Text(verbatim: PetNames.accessory(item))
                                .font(.footnote.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .foregroundStyle(on ? Color.white : Theme.plum)
                                .background(Capsule().fill(on ? Theme.rose : Color.white.opacity(0.7)))
                        }
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: Poses

    private var poses: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Improve the poses")
                    .font(.subheadline.weight(.bold))
                if working { ProgressView() }
            }
            .foregroundStyle(Theme.plum)
            Text("More photos of your pet make its poses real: one from the side for running, one lying down for sleeping.")
                .font(.caption)
                .foregroundStyle(Theme.plum.opacity(0.7))
            HStack(spacing: 8) {
                poseButton($sideItem, "run", Text("From the side"), "figure.run")
                poseButton($lyingItem, "sleep", Text("Lying down"), "bed.double.fill")
            }
            .disabled(working)
        }
    }

    private func poseButton(_ item: Binding<PhotosPickerItem?>, _ name: String, _ title: Text,
                            _ icon: String) -> some View {
        let added = pet.pose(name) != nil
        return HStack(spacing: 4) {
            PhotosPicker(selection: item, matching: .images, preferredItemEncoding: .compatible) {
                Label { title } icon: { Image(systemName: added ? "checkmark.circle.fill" : icon) }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.plum)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(added ? Theme.pink.opacity(0.5) : Color.white.opacity(0.7)))
            }
            if added {
                Button { pet.setPose(name, nil) } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.plum.opacity(0.6))
                }
                .accessibilityLabel(Text("Remove"))
            }
        }
    }

    private func addPose(_ item: PhotosPickerItem?, _ name: String) {
        guard let item else { return }
        working = true
        failure = nil
        Task {
            defer {
                working = false
                if name == "run" { sideItem = nil } else { lyingItem = nil }
            }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let photo = PhotoPetPipeline.photo(from: data),
                  let cut = try? await PhotoPetPipeline.cutout(photo),
                  let sprite = ChibiPixelizer.pose(cut.image, of: pet, pose: cut.pose, closedEyes: name == "sleep")
            else {
                failure = "No pet found in this photo: try one where it is well in view."
                return
            }
            pet.setPose(name, sprite)
        }
    }
}
