import XCTest
@testable import AlansToolCore

final class GPXParserTests: XCTestCase {
    private let sample = """
    <?xml version="1.0" encoding="UTF-8"?>
    <gpx version="1.1" creator="Test" xmlns="http://www.topografix.com/GPX/1/1">
      <metadata><name>Metadata name</name><time>2024-05-01T07:00:00Z</time></metadata>
      <trk>
        <name>Morning hike</name>
        <trkseg>
          <trkpt lat="46.0" lon="7.0"><ele>1500.5</ele><time>2024-05-01T08:00:00Z</time></trkpt>
          <trkpt lat="46.001" lon="7.001"><ele>1510</ele><time>2024-05-01T08:00:10.500Z</time></trkpt>
          <trkpt lat="46.002" lon="7.002"></trkpt>
        </trkseg>
        <trkseg>
          <trkpt lat="46.1" lon="7.1"><time>2024-05-01T10:00:00+02:00</time></trkpt>
        </trkseg>
      </trk>
    </gpx>
    """

    func testParsesTimedPointsAndSegments() throws {
        let track = try GPXParser.parse(data: Data(sample.utf8), fileName: "hike.gpx")
        XCTAssertEqual(track.name, "Morning hike")
        XCTAssertEqual(track.segments.count, 2)
        XCTAssertEqual(track.pointCount, 3, "points without a time are skipped")
        let first = track.segments[0][0]
        XCTAssertEqual(first.latitude, 46.0)
        XCTAssertEqual(first.longitude, 7.0)
        XCTAssertEqual(first.elevation, 1500.5)
        XCTAssertEqual(first.time, Date(timeIntervalSince1970: 1_714_550_400))
        XCTAssertEqual(track.segments[0][1].time.timeIntervalSince(first.time), 10.5, accuracy: 0.001)
        // 10:00 at +02:00 is 08:00 UTC
        XCTAssertEqual(track.segments[1][0].time, Date(timeIntervalSince1970: 1_714_550_400))
        XCTAssertNil(track.segments[1][0].elevation)
    }

    func testFallsBackToFileNameWithoutTrackName() throws {
        let gpx = """
        <gpx><trk><trkseg><trkpt lat="1" lon="2"><time>2024-01-01T00:00:00Z</time></trkpt></trkseg></trk></gpx>
        """
        let track = try GPXParser.parse(data: Data(gpx.utf8), fileName: "Ride.gpx")
        XCTAssertEqual(track.name, "Ride")
    }

    func testRejectsFilesWithoutTimes() {
        let gpx = #"<gpx><trk><trkseg><trkpt lat="1" lon="2"/></trkseg></trk></gpx>"#
        XCTAssertThrowsError(try GPXParser.parse(data: Data(gpx.utf8), fileName: "x.gpx")) { error in
            XCTAssertEqual(error as? GPXError, .noTimedPoints("x.gpx"))
        }
    }

    func testRejectsNonGPX() {
        XCTAssertThrowsError(try GPXParser.parse(data: Data("<html></html>".utf8), fileName: "x.gpx"))
        XCTAssertThrowsError(try GPXParser.parse(data: Data("not xml".utf8), fileName: "x.gpx"))
    }

    func testTimeWithoutZoneIsUTC() {
        XCTAssertEqual(GPXParser.parseTime("2024-05-01T08:00:00"), Date(timeIntervalSince1970: 1_714_550_400))
    }
}
