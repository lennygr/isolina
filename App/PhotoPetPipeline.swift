import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import PetCore
import Vision

/// From a photo to a pet, all on the phone: Vision cuts the animal out,
/// recognises cats and dogs and finds their eyes; PetCore makes the pet.
/// Nothing leaves the device and the photo is not kept.
enum PhotoPetPipeline {
    struct Cutout: @unchecked Sendable {
        /// The animal alone on transparency, as big as the photo read.
        var image: RGBAImage
        /// The photo read (oriented, at most `maxSide`), for Image Playground.
        var photo: CGImage?
        var species: PetSpecies?
        /// Eye centres in `image` pixels (top-left origin), cats and dogs only.
        var eyes: [(x: Double, y: Double)]
        /// Head and eyes, from the animal's (or a person's) body pose.
        var pose: PhotoPose? = nil
        /// Vision's image labels (breeds among them), for "Look-alike".
        var labels: [(identifier: String, confidence: Double)] = []
        /// Small, blurred or dark: advice shown before creating.
        var issues: [PhotoQuality.Issue] = []
        /// The three likeliest animals, with a percentage (empty: not recognised).
        var guesses: [SpeciesGuess.Guess] = []
    }

    enum Failure: Error {
        case unreadable
        case noSubject
    }

    /// Longest side the photo is read at: plenty for a 24 pixel sprite.
    static let maxSide = 1024

    /// The photo file (JPEG, HEIC, PNG...) read upright and small.
    static func photo(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Each subject Vision finds in the photo, cropped, to choose one when
    /// there are several (at most 6). Empty or one: nothing to choose.
    static func subjects(_ photo: CGImage) async -> [CGImage] {
        let handler = ImageRequestHandler(photo)
        guard let mask = try? await handler.perform(GenerateForegroundInstanceMaskRequest()),
              mask.allInstances.count > 1 else { return [] }
        var out: [CGImage] = []
        for instance in mask.allInstances.prefix(6) {
            guard let buffer = try? mask.generateMaskedImage(for: IndexSet(integer: instance), imageFrom: handler,
                                                             croppedToInstancesExtent: true) else { continue }
            let ci = CIImage(cvPixelBuffer: buffer)
            if let image = CIContext().createCGImage(ci, from: ci.extent) { out.append(image) }
        }
        return out
    }

    /// The pet cut out of `photo`: all subjects, or only the `subject`-th
    /// of `subjects(_:)`.
    static func cutout(_ photo: CGImage, subject: Int? = nil) async throws -> Cutout {
        let handler = ImageRequestHandler(photo)
        guard let mask = try await handler.perform(GenerateForegroundInstanceMaskRequest()),
              !mask.allInstances.isEmpty else { throw Failure.noSubject }
        var instances = mask.allInstances
        if let subject, let chosen = Array(mask.allInstances.prefix(6)).dropFirst(subject).first {
            instances = IndexSet(integer: chosen)
        }
        let buffer = try mask.generateMaskedImage(for: instances, imageFrom: handler,
                                                  croppedToInstancesExtent: false)
        let ci = CIImage(cvPixelBuffer: buffer)
        guard let masked = CIContext().createCGImage(ci, from: ci.extent),
              let image = rgba(masked), image.opaqueBounds != nil else { throw Failure.noSubject }

        let animals = (try? await handler.perform(RecognizeAnimalsRequest())) ?? []
        let label = animals.flatMap(\.labels).max { $0.confidence < $1.confidence }
        let species = PhotoLook.species(visionLabel: label?.identifier)
        let size = CGSize(width: image.width, height: image.height)
        func point(_ joint: Joint?) -> PhotoPoint? {
            guard let joint, joint.confidence > 0.3 else { return nil }
            let p = joint.location.toImageCoordinates(size, origin: .upperLeft)
            return PhotoPoint(x: Double(p.x), y: Double(p.y))
        }

        // The head: eyes, nose and ears of the animal, or of a person (a pet
        // from a photo of someone, or a plush toy Vision reads as a person).
        var head: [PhotoPoint?] = []
        if let pose = (try? await handler.perform(DetectAnimalBodyPoseRequest()))?.first {
            head = [pose.joint(for: .leftEye), pose.joint(for: .rightEye), pose.joint(for: .nose),
                    pose.joint(for: .leftEarBottom), pose.joint(for: .rightEarBottom)].map(point)
        } else if let pose = (try? await handler.perform(DetectHumanBodyPoseRequest()))?.first {
            head = [pose.joint(for: .leftEye), pose.joint(for: .rightEye), pose.joint(for: .nose),
                    pose.joint(for: .leftEar), pose.joint(for: .rightEar)].map(point)
        }
        let eyePoints = head.prefix(2).compactMap { $0 }.sorted { $0.x < $1.x }
        var photoPose: PhotoPose?
        if eyePoints.count == 2 {
            photoPose = PhotoPose(eyes: eyePoints)
            let ears = head.suffix(2).compactMap { $0 }
            if ears.count == 2, var p = photoPose {
                p.headRadius = max(p.headRadius, abs(ears[0].x - ears[1].x) / 2)
                photoPose = p
            }
        }
        let eyes = species == nil ? [] : eyePoints.map { (x: $0.x, y: $0.y) }

        let classes = (try? await handler.perform(ClassifyImageRequest())) ?? []
        let labels = classes.filter { $0.confidence > 0.05 }.map { (identifier: $0.identifier,
                                                                     confidence: Double($0.confidence)) }
        let guesses = SpeciesGuess.top(labels, recognised: label.map { (identifier: $0.identifier,
                                                                        confidence: Double($0.confidence)) })
        return Cutout(image: image, photo: photo, species: species, eyes: eyes, pose: photoPose, labels: labels,
                      issues: PhotoQuality.check(image), guesses: guesses)
    }

    /// Only with "Keep the original photo": in the app's own folder, never shared.
    static func keep(_ data: Data, for id: String) {
        guard let url = keptPhotoURL(id) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    /// Removes the kept photo (the pet was deleted, or the photo).
    static func forget(_ id: String) {
        guard let url = keptPhotoURL(id), FileManager.default.fileExists(atPath: url.path) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func keptPhotoURL(_ id: String) -> URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Photos", isDirectory: true)
            .appendingPathComponent("\(id).jpg")
    }

    /// Straight (not premultiplied) RGBA pixels of `image`.
    static func rgba(_ image: CGImage) -> RGBAImage? {
        let w = image.width, h = image.height
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let p = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        var bytes = [UInt8](UnsafeBufferPointer(start: p, count: w * h * 4))
        for i in stride(from: 0, to: bytes.count, by: 4) {
            let a = Int(bytes[i + 3])
            guard a > 0, a < 255 else { continue }
            for c in 0..<3 { bytes[i + c] = UInt8(min(255, Int(bytes[i + c]) * 255 / a)) }
        }
        return RGBAImage(width: w, height: h, bytes: bytes)
    }
}
