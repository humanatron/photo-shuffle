import Foundation

/// Running totals shown on the Stats screen. Kept in the App Group so the widget can add to them.
enum Stats {
    private static var d: UserDefaults { AppGroup.defaults }

    static var photosSeen: Int { d.integer(forKey: "stats.seen") }
    static var photosDeleted: Int { d.integer(forKey: "stats.deleted") }
    static var bytesFreed: Int64 { Int64(d.double(forKey: "stats.bytesFreed")) }
    static var sweepRounds: Int { d.integer(forKey: "stats.sweepRounds") }
    static var sweepBest: Int { d.integer(forKey: "stats.sweepBest") }
    static var sweepFastestPerPhoto: Double { d.double(forKey: "stats.sweepFastest") }

    static func addSeen() { d.set(photosSeen + 1, forKey: "stats.seen") }

    static func addDeleted(count: Int, bytes: Int64) {
        d.set(photosDeleted + count, forKey: "stats.deleted")
        d.set(Double(bytesFreed + bytes), forKey: "stats.bytesFreed")
    }

    /// Returns true if this is a new best score.
    @discardableResult
    static func addSweep(score: Int, secondsPerPhoto: Double?) -> Bool {
        d.set(sweepRounds + 1, forKey: "stats.sweepRounds")
        if let secondsPerPhoto, secondsPerPhoto > 0,
           sweepFastestPerPhoto == 0 || secondsPerPhoto < sweepFastestPerPhoto {
            d.set(secondsPerPhoto, forKey: "stats.sweepFastest")
        }
        guard score > sweepBest else { return false }
        d.set(score, forKey: "stats.sweepBest")
        return true
    }
}
