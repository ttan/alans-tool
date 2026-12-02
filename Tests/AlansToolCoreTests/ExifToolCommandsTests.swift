import XCTest
@testable import AlansToolCore

final class ExifToolCommandsTests: XCTestCase {
    func testParsesExifDates() throws {
        let plain = try XCTUnwrap(ExifDate.parse("2024:05:01 10:00:00"))
        XCTAssertEqual(plain.wallClock, Date(timeIntervalSince1970: 1_714_557_600))
        XCTAssertNil(plain.offset)

        let withZone = try XCTUnwrap(ExifDate.parse("2024:05:01 10:00:00.123+05:30"))
        XCTAssertEqual(withZone.wallClock, plain.wallClock)
        XCTAssertEqual(withZone.offset, 19800)

        XCTAssertNil(ExifDate.parse("0000:00:00 00:00:00"))
        XCTAssertNil(ExifDate.parse(""))
    }

    func testParsesOffsets() {
        XCTAssertEqual(ExifDate.parseOffset("+02:00"), 7200)
        XCTAssertEqual(ExifDate.parseOffset("-0530"), -19800)
        XCTAssertEqual(ExifDate.parseOffset("+09"), 32400)
        XCTAssertEqual(ExifDate.parseOffset("Z"), 0)
        XCTAssertNil(ExifDate.parseOffset("   "))
        XCTAssertNil(ExifDate.parseOffset("+2:0"))
    }

    func testParsesReadOutput() {
        let json = """
            2 image files read
        [{
          "SourceFile": "/photos/a.jpg",
          "DateTimeOriginal": "2024:05:01 10:00:00",
          "OffsetTimeOriginal": "+02:00",
          "GPSPosition": "48.1234566999444 -2.5",
          "GPSAltitude": -12.4
        },
        {
          "SourceFile": "/photos/b.cr3",
          "CreateDate": "2024:05:01 11:00:00"
        },
        {
          "SourceFile": "/photos/c.png"
        }]
        """
        let result = ExifToolCommands.parseReadOutput(json)
        XCTAssertEqual(result.count, 3)

        let a = result["/photos/a.jpg"]
        XCTAssertEqual(a?.time?.embeddedOffset, 7200)
        XCTAssertEqual(a?.location?.latitude ?? 0, 48.1234567, accuracy: 0.000001)
        XCTAssertEqual(a?.location?.longitude, -2.5)
        XCTAssertEqual(a?.location?.altitude, -12.4)

        let b = result["/photos/b.cr3"]
        XCTAssertEqual(b?.time?.wallClock, Date(timeIntervalSince1970: 1_714_561_200))
        XCTAssertNil(b?.time?.embeddedOffset)
        XCTAssertNil(b?.location)

        XCTAssertNil(result["/photos/c.png"]?.time)
    }

    func testWriteArguments() {
        let point = TrackPoint(time: Date(timeIntervalSince1970: 1_714_550_405), latitude: -33.5, longitude: 151.25, elevation: 12.3)
        XCTAssertEqual(ExifToolCommands.writeLocationArguments(point), [
            "-GPSLatitude*=-33.5000000",
            "-GPSLongitude*=151.2500000",
            "-GPSAltitude*=12.30",
            "-GPSDateStamp=2024:05:01",
            "-GPSTimeStamp=08:00:05",
            "-GPSMapDatum=WGS-84",
        ])
        let noElevation = TrackPoint(time: point.time, latitude: 1, longitude: 2)
        XCTAssertTrue(ExifToolCommands.writeLocationArguments(noElevation).contains("-GPSAltitude="))
    }

    func testWriteResult() {
        XCTAssertNil(ExifToolCommands.writeError(stdout: "    1 image files updated\n", stderr: ""))
        XCTAssertNil(ExifToolCommands.writeError(stdout: "    0 image files updated\n    1 image files unchanged\n", stderr: ""))
        XCTAssertNil(ExifToolCommands.writeError(stdout: "    1 image files updated\n", stderr: "Warning: [minor] Odd offset\n"))
        XCTAssertEqual(ExifToolCommands.writeError(stdout: "    0 image files updated\n    1 files weren't updated due to errors\n",
                                                   stderr: "Error: File not found - x.jpg\n"),
                       "Error: File not found - x.jpg")
    }
}
