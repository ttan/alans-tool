import Foundation

/// When a photo was taken, as written by the camera.
///
/// Cameras store the *local* wall-clock time without a time zone (`DateTimeOriginal`). We keep that
/// wall-clock time as a `Date` whose UTC fields equal the camera's local fields, plus the
/// UTC offset if the camera recorded one (`OffsetTimeOriginal`, common on phones and recent cameras).
public struct PhotoTime: Equatable, Sendable {
    public var wallClock: Date
    public var embeddedOffset: Int?

    public init(wallClock: Date, embeddedOffset: Int? = nil) {
        self.wallClock = wallClock
        self.embeddedOffset = embeddedOffset
    }
}

/// How camera times are converted to UTC.
public struct TimeSettings: Equatable, Sendable {
    /// Offset from UTC, in seconds, of the camera clock. Used for photos without an embedded offset,
    /// or for all photos when `preferEmbeddedOffset` is false.
    public var cameraOffset: Int
    /// Use the offset the camera wrote into the photo when there is one.
    public var preferEmbeddedOffset: Bool

    public init(cameraOffset: Int, preferEmbeddedOffset: Bool = true) {
        self.cameraOffset = cameraOffset
        self.preferEmbeddedOffset = preferEmbeddedOffset
    }

    public func usesEmbeddedOffset(_ time: PhotoTime) -> Bool {
        preferEmbeddedOffset && time.embeddedOffset != nil
    }

    public func utc(for time: PhotoTime) -> Date {
        let offset = usesEmbeddedOffset(time) ? time.embeddedOffset! : cameraOffset
        return time.wallClock.addingTimeInterval(-TimeInterval(offset))
    }
}

/// All track points of the loaded GPX files, sorted by time, for fast nearest-in-time lookup.
public struct TrackIndex: Sendable {
    public let points: [TrackPoint]

    public init(tracks: [GPXTrack]) {
        self.init(points: tracks.flatMap { $0.segments.flatMap { $0 } })
    }

    public init(points: [TrackPoint]) {
        self.points = points.sorted { $0.time < $1.time }
    }

    public var isEmpty: Bool { points.isEmpty }
    public var startTime: Date? { points.first?.time }
    public var endTime: Date? { points.last?.time }

    /// The track point closest in time to `date` (snap to nearest), and the absolute distance in seconds.
    public func nearest(to date: Date) -> (point: TrackPoint, delta: TimeInterval)? {
        guard !points.isEmpty else { return nil }
        var low = 0
        var high = points.count
        while low < high {
            let mid = (low + high) / 2
            if points[mid].time < date { low = mid + 1 } else { high = mid }
        }
        // `low` is the first point at or after `date`.
        var best: (TrackPoint, TimeInterval)?
        for i in [low - 1, low] where i >= 0 && i < points.count {
            let delta = abs(points[i].time.timeIntervalSince(date))
            if best == nil || delta < best!.1 { best = (points[i], delta) }
        }
        return best.map { (point: $0.0, delta: $0.1) }
    }
}

public enum MatchOutcome: Equatable, Sendable {
    /// The photo snaps to `point`, which is `delta` seconds away from the photo's time.
    case matched(point: TrackPoint, delta: TimeInterval)
    /// The nearest track point is further away than the allowed gap.
    case tooFar(nearestDelta: TimeInterval)
    /// The photo has no usable capture date.
    case noTimestamp
    /// No GPX track is loaded.
    case noTrack

    public var point: TrackPoint? {
        if case .matched(let point, _) = self { return point }
        return nil
    }
}

public enum Geotagger {
    /// Real-world UTC offsets, in seconds. Used for the time-zone picker and for auto-detection.
    public static let commonOffsets: [Int] = offsetHours.map { Int($0 * 3600) }

    private static let offsetHours: [Double] = [
        -12, -11, -10, -9.5, -9, -8, -7, -6, -5, -4, -3.5, -3, -2, -1,
        0, 1, 2, 3, 3.5, 4, 4.5, 5, 5.5, 5.75, 6, 6.5, 7, 8, 8.75, 9, 9.5,
        10, 10.5, 11, 12, 12.75, 13, 14,
    ]

    public static func match(_ time: PhotoTime?, index: TrackIndex, settings: TimeSettings,
                             maxGap: TimeInterval) -> MatchOutcome {
        guard !index.isEmpty else { return .noTrack }
        guard let time else { return .noTimestamp }
        guard let nearest = index.nearest(to: settings.utc(for: time)) else { return .noTrack }
        if nearest.delta <= maxGap {
            return .matched(point: nearest.point, delta: nearest.delta)
        }
        return .tooFar(nearestDelta: nearest.delta)
    }

    /// Finds the camera UTC offset that lets the most photos fall within `maxGap` of the track.
    ///
    /// Only photos whose time depends on the camera offset are considered (those without an embedded
    /// offset, or all of them when embedded offsets are ignored). Ties are broken in favour of the
    /// offset closest to `settings.cameraOffset`. Returns nil when no offset matches any photo.
    public static func suggestCameraOffset(times: [PhotoTime], index: TrackIndex, settings: TimeSettings,
                                           maxGap: TimeInterval,
                                           candidates: [Int] = commonOffsets) -> (offset: Int, matches: Int)? {
        let relevant = times.filter { !settings.usesEmbeddedOffset($0) }
        guard !relevant.isEmpty, !index.isEmpty else { return nil }
        var best: (offset: Int, matches: Int)?
        var allCandidates = candidates
        if !allCandidates.contains(settings.cameraOffset) { allCandidates.append(settings.cameraOffset) }
        for candidate in allCandidates {
            var trial = settings
            trial.cameraOffset = candidate
            let count = relevant.reduce(0) { total, time in
                guard let near = index.nearest(to: trial.utc(for: time)) else { return total }
                return near.delta <= maxGap ? total + 1 : total
            }
            guard count > 0 else { continue }
            if let current = best {
                let closer = abs(candidate - settings.cameraOffset) < abs(current.offset - settings.cameraOffset)
                if count > current.matches || (count == current.matches && closer) {
                    best = (candidate, count)
                }
            } else {
                best = (candidate, count)
            }
        }
        return best
    }
}
