import CoreLocation
import Foundation

struct PhotoItem: Identifiable, Equatable {
    let url: URL
    var metadata: PhotoMetadata
    var outcome: MatchOutcome = .noTrack

    var id: URL { url }
    var name: String { url.lastPathComponent }
    var hasLocation: Bool { metadata.location != nil }

    var status: PhotoStatus {
        switch outcome {
        case .matched:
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
