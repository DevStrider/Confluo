// Makes sure only one feed video plays at a time: starting one stops the others.
import Foundation
import Observation

@MainActor
@Observable
final class PlaybackCoordinator {
    /// "<post id>#<media index>" of the playing video, or nil.
    private(set) var activeMediaID: String?

    nonisolated init() {}

    func play(_ mediaID: String) {
        activeMediaID = mediaID
    }

    /// Only the active video can clear itself; a stale stop from another video is ignored.
    func stop(_ mediaID: String) {
        if activeMediaID == mediaID { activeMediaID = nil }
    }

    func isActive(_ mediaID: String) -> Bool {
        activeMediaID == mediaID
    }
}
