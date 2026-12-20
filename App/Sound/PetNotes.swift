import Foundation
import PetCore
import UserNotifications

/// "Achille sent you a woof 💕": little notes with the pet's own sound at
/// random moments while the app is closed. Off by default, never in the quiet
/// hours, rescheduled at every launch for the next two weeks.
enum PetNotes {
    static let prefix = "isolina.pet."

    /// The sounds a note can bring.
    static func cues(for voice: PetVoice) -> [PetSoundCue] {
        let cues: [PetSoundCue] = [.call, .heart, .giggle, .purr, .whistle, .nom, .yawn, .sneeze]
        return voice.snorty ? cues + [.snort] : cues
    }

    static func reschedule(pet: PetLibrary.Entry, settings: AppSettings) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let ours = pending.filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)
        let voice = pet.voice
        // The alert of the pet's return keeps its file too.
        var keep: Set<String> = settings.voiceAlerts ? [PetSoundFiles.name(.call, voice: voice)] : []
        defer { PetSoundFiles.prune(keeping: keep) }
        guard settings.petNotes != .never else { return }
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }
        // iOS keeps 64 pending notifications per app: room for the others too.
        let dates = NotificationPlanner.plan(from: .now, frequency: settings.petNotes, quiet: settings.notesQuiet,
                                             limit: 64 - (pending.count - ours.count),
                                             seed: UInt64.random(in: 1...UInt64.max))
        let cues = cues(for: voice).shuffled()
        for (i, date) in dates.enumerated() {
            let cue = cues[i % cues.count]
            let content = UNMutableNotificationContent()
            content.body = PetText.note(cue, name: pet.name, species: pet.species)
            if let file = PetSoundFiles.ensure(cue, voice: voice) {
                content.sound = UNNotificationSound(named: UNNotificationSoundName(file))
                keep.insert(file)
            } else {
                content.sound = .default
            }
            content.threadIdentifier = "isolina.pet"
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: "\(prefix)\(i)", content: content, trigger: trigger))
        }
    }
}

extension PetText {
    /// The note's text: what the pet sent, in its sound's words.
    static func note(_ cue: PetSoundCue, name: String, species: PetSpecies) -> String {
        switch cue {
        case .call: call(name, species)
        case .purr: species == .cat ? String(localized: "\(name) is purring for you 💕")
            : String(localized: "\(name) is snoring softly 💤")
        case .heart: String(localized: "\(name) sent you a little heart 💕")
        case .giggle: String(localized: "\(name) is giggling 🤭")
        case .whistle: String(localized: "\(name) is whistling a tune for you 🎶")
        case .nom: String(localized: "\(name) says nom nom 🍪")
        case .yawn: String(localized: "\(name) yawned: nap time? 🥱")
        case .sneeze: String(localized: "\(name) sneezed! Bless you 🤧")
        case .snort: String(localized: "\(name) sent you a snort 💕")
        case .babble: String(localized: "\(name) has something to tell you 💬")
        }
    }

    private static func call(_ name: String, _ species: PetSpecies) -> String {
        switch species {
        case .cat: String(localized: "\(name) sent you a meow 💕")
        case .dog: String(localized: "\(name) sent you a woof 💕")
        case .bunny: String(localized: "\(name) sent you a little squeak 💕")
        case .hamster: String(localized: "\(name) sent you a squeak 💕")
        case .redPanda: String(localized: "\(name) sent you a chirp 💕")
        case .penguin: String(localized: "\(name) sent you a honk 💕")
        case .bear: String(localized: "\(name) sent you a little growl 💕")
        case .frog: String(localized: "\(name) sent you a ribbit 💕")
        case .unicorn: String(localized: "\(name) sent you a neigh 💕")
        case .dragon: String(localized: "\(name) sent you a rawr 💕")
        case .ghost: String(localized: "\(name) sent you a boo 💕")
        case .mochi: String(localized: "\(name) sent you a pon 💕")
        case .other: String(localized: "\(name) sent you a peep 💕")
        }
    }
}
