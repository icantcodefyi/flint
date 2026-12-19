import AudioToolbox
import Foundation

/// Plays the bundled dry flint strike sound (< 80 ms CAF) on the spark tap only.
/// Uses `AudioServicesPlaySystemSound` so it respects the iOS hardware silent switch,
/// never interrupts background audio, and adds negligible memory overhead in a keyboard extension.
@MainActor
final class StrikeSoundPlayer {
    private var soundID: SystemSoundID = 0
    private var didAttemptLoad = false

    deinit {
        if soundID != 0 {
            AudioServicesDisposeSystemSoundID(soundID)
        }
    }

    func play(hasFullAccess: Bool) {
        guard hasFullAccess else { return }
        if !didAttemptLoad {
            didAttemptLoad = true
            if let url = Bundle.main.url(forResource: "strike", withExtension: "caf") {
                var id: SystemSoundID = 0
                if AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError {
                    soundID = id
                }
            }
        }
        if soundID != 0 {
            AudioServicesPlaySystemSound(soundID)
        }
    }
}
