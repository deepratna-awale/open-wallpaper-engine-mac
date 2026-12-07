import CoreAudio
import Foundation

/// Whether an application other than this one plays sound, from Core Audio's process objects
/// (macOS 14.2 and later; earlier systems report none). The helpers that play this app's
/// wallpapers (WebKit's, Chromium's) are this app's (`ProcessResponsibility`).
final class OtherApplicationAudio {
    private let ownPID: pid_t
    private var reportedFailure = false

    init(ownPID: pid_t) {
        self.ownPID = ownPID
    }

    func isPlaying() -> Bool {
        guard #available(macOS 14.2, *) else { return false }
        let processes: [AudioObjectID]
        switch CoreAudioProcessObjects.list() {
        case .success(let list):
            processes = list
        case .failure(let error):
            if !reportedFailure {
                reportedFailure = true
                OWELog.error(.audio, "Core Audio's process list can't be read (\(error)); \"Other application playing audio\" sees no audio")
            }
            return false
        }
        for process in processes {
            guard CoreAudioProcessObjects.isRunningOutput(process) == true,
                  let pid = CoreAudioProcessObjects.pid(of: process),
                  !ProcessResponsibility.belongs(pid, to: ownPID) else { continue }
            return true
        }
        return false
    }
}
