import CoreLocation
import Foundation

struct PhotoItem: Identifiable, Equatable {
    let url: URL
    var metadata: PhotoMetadata
    var outcome: MatchOutcome = .noTrack
    /// Left out of Apply by the user.
    var isSkipped = false

    init(url: URL, metadata: PhotoMetadata, isSkipped: Bool = false) {
        self.url = url
        self.metadata = metadata
        self.isSkipped = isSkipped
    }

    var id: URL { url }
    var name: String { url.lastPathComponent }
    var hasLocation: Bool { metadata.location != nil }
    /// The position Apply will write, if any.
    var newPoint: TrackPoint? { isSkipped ? nil : outcome.point }

    /// Sort keys for the table.
    var sortDate: Date { metadata.time?.wallClock ?? .distantFuture }
    var statusRank: Int {
        switch status {
        case .willTag: return 0
        case .willReplace: return 1
        case .skipped: return 2
        case .tooFar: return 3
        case .noTimestamp: return 4
        case .hasLocation: return 5
        case .noLocation: return 6
        }
    }

    var status: PhotoStatus {
        switch outcome {
        case .matched:
            if isSkipped { return .skipped }
            return hasLocation ? .willReplace : .willTag
        case .tooFar(let delta):
            return .tooFar(delta)
        case .noTimestamp:
            return .noTimestamp
        case .noTrack:
            return hasLocation ? .hasLocation : .noLocation
        }
    }
}

enum PhotoStatus: Equatable {
    case willTag
    case willReplace
    case skipped
    case tooFar(TimeInterval)
    case noTimestamp
    case hasLocation
    case noLocation
}

/// Counts shown in the summary bar, before anything is written.
struct PhotoSummary {
    var total = 0
    var willTag = 0
    var willReplace = 0
    var skipped = 0
    var tooFar = 0
    var noTimestamp = 0
    var withLocation = 0

    init(photos: [PhotoItem]) {
        total = photos.count
        for photo in photos {
            if photo.hasLocation { withLocation += 1 }
            switch photo.status {
            case .willTag: willTag += 1
            case .willReplace: willReplace += 1
            case .skipped: skipped += 1
            case .tooFar: tooFar += 1
            case .noTimestamp: noTimestamp += 1
            case .hasLocation, .noLocation: break
            }
        }
    }

    var matched: Int { willTag + willReplace }
}

/// A write operation in progress.
struct OperationProgress {
    var title: String
    var done: Int
    var total: Int
    let cancel: CancellationFlag
}

/// The outcome of a write operation, shown when it finishes.
struct OperationReport: Identifiable {
    let id = UUID()
    var title: String
    var succeeded: Int
    var skipped: Int
    var cancelled: Int
    var failures: [WriteFailure]
    var successVerb: String
}

/// A polyline drawn on the map for one GPX track segment.
struct TrackLine: Identifiable {
    let id: Int
    let coordinates: [CLLocationCoordinate2D]
}
