import XCTest
@testable import AlansToolCore

final class GeotaggingTests: XCTestCase {
    /// 2024-05-01 08:00:00 UTC
    private let t0 = Date(timeIntervalSince1970: 1_714_550_400)

    private func index() -> TrackIndex {
        // One point per minute from 08:00 to 08:59 UTC.
        TrackIndex(points: (0..<60).map {
            TrackPoint(time: t0.addingTimeInterval(Double($0) * 60), latitude: Double($0), longitude: 0, elevation: 100)
        })
    }

    func testNearestSnapsToClosestPoint() {
        let idx = index()
        XCTAssertEqual(idx.nearest(to: t0.addingTimeInterval(89))?.point.latitude, 1)   // 08:01:29 -> 08:01
        XCTAssertEqual(idx.nearest(to: t0.addingTimeInterval(91))?.point.latitude, 2)   // 08:01:31 -> 08:02
        XCTAssertEqual(idx.nearest(to: t0.addingTimeInterval(-30))?.point.latitude, 0)  // before the track
        XCTAssertEqual(idx.nearest(to: t0.addingTimeInterval(7200))?.point.latitude, 59) // after the track
        XCTAssertEqual(idx.nearest(to: t0.addingTimeInterval(7200))!.delta, 7200 - 59 * 60, accuracy: 0.001)
    }

    func testMatchUsesCameraOffset() {
        // Camera clock in UTC+2 shows 10:05 for 08:05 UTC.
        let photo = PhotoTime(wallClock: t0.addingTimeInterval(2 * 3600 + 5 * 60))
        let settings = TimeSettings(cameraOffset: 7200)
        let outcome = Geotagger.match(photo, index: index(), settings: settings, maxGap: 600)
        XCTAssertEqual(outcome.point?.latitude, 5)
    }

    func testEmbeddedOffsetWinsWhenPreferred() {
        let photo = PhotoTime(wallClock: t0.addingTimeInterval(3 * 3600 + 10 * 60), embeddedOffset: 3 * 3600)
        var settings = TimeSettings(cameraOffset: 0, preferEmbeddedOffset: true)
        XCTAssertEqual(Geotagger.match(photo, index: index(), settings: settings, maxGap: 600).point?.latitude, 10)
        settings.preferEmbeddedOffset = false
        XCTAssertEqual(Geotagger.match(photo, index: index(), settings: settings, maxGap: 600),
                       .tooFar(nearestDelta: 3 * 3600 + 10 * 60 - 59 * 60))
    }

    func testMaxGap() {
        let photo = PhotoTime(wallClock: t0.addingTimeInterval(59 * 60 + 9 * 60)) // 9 min after the last point
        let settings = TimeSettings(cameraOffset: 0)
        XCTAssertNotNil(Geotagger.match(photo, index: index(), settings: settings, maxGap: 600).point)
        XCTAssertNil(Geotagger.match(photo, index: index(), settings: settings, maxGap: 300).point)
    }

    func testNoTimestampAndNoTrack() {
        let settings = TimeSettings(cameraOffset: 0)
        XCTAssertEqual(Geotagger.match(nil, index: index(), settings: settings, maxGap: 600), .noTimestamp)
        XCTAssertEqual(Geotagger.match(PhotoTime(wallClock: t0), index: TrackIndex(points: []), settings: settings, maxGap: 600), .noTrack)
    }

    func testSuggestsCameraOffset() {
        // Photos shot by a camera set to UTC+5:30, during the track.
        let photos = [3, 20, 41].map { PhotoTime(wallClock: t0.addingTimeInterval(5.5 * 3600 + Double($0) * 60)) }
        let settings = TimeSettings(cameraOffset: 3600)
        let suggestion = Geotagger.suggestCameraOffset(times: photos, index: index(), settings: settings, maxGap: 600)
        XCTAssertEqual(suggestion?.offset, 19800)
        XCTAssertEqual(suggestion?.matches, 3)
    }

    func testSuggestionPrefersCurrentOffsetOnTies() {
        let photos = [PhotoTime(wallClock: t0.addingTimeInterval(30 * 60))]
        let settings = TimeSettings(cameraOffset: 0)
        // Only the current offset (0) puts the photo within 10 min of the track.
        XCTAssertEqual(Geotagger.suggestCameraOffset(times: photos, index: index(), settings: settings, maxGap: 600)?.offset, 0)
    }

    func testSuggestionIgnoresPhotosWithEmbeddedOffset() {
        let photos = [PhotoTime(wallClock: t0, embeddedOffset: 0)]
        XCTAssertNil(Geotagger.suggestCameraOffset(times: photos, index: index(), settings: TimeSettings(cameraOffset: 0), maxGap: 600))
    }
}
