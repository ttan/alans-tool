import Foundation

/// Location metadata already present in a photo.
public struct ExistingLocation: Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var altitude: Double?
}

/// What we read from a photo before geotagging it.
public struct PhotoMetadata: Equatable, Sendable {
    public var time: PhotoTime?
    public var location: ExistingLocation?
}

/// Parsing of EXIF date strings such as `2024:05:01 10:00:00`, `2024:05:01 10:00:00.25+02:00`.
public enum ExifDate {
    private static let utcCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    /// Returns the wall-clock time (as a Date whose UTC fields equal the EXIF fields) and,
    /// if the string carries one, the UTC offset in seconds.
    public static func parse(_ raw: String) -> (wallClock: Date, offset: Int?)? {
        let chars = Array(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard chars.count >= 19 else { return nil }
        func number(_ from: Int, _ to: Int) -> Int? { Int(String(chars[from..<to])) }
        guard let year = number(0, 4), let month = number(5, 7), let day = number(8, 10),
              let hour = number(11, 13), let minute = number(14, 16), let second = number(17, 19),
              year > 1900, (1...12).contains(month), (1...31).contains(day),
              (0...23).contains(hour), (0...59).contains(minute), (0...60).contains(second)
        else { return nil }

        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = min(second, 59)
        guard let date = utcCalendar.date(from: components) else { return nil }

        var rest = chars[19...]
        if rest.first == "." {
            rest = rest.dropFirst().drop(while: { $0.isNumber })
        }
        let offset = rest.isEmpty ? nil : parseOffset(String(rest))
        return (date, offset)
    }

    /// Parses `+02:00`, `-0530`, `+02`, `Z`. Returns seconds east of UTC.
    public static func parseOffset(_ raw: String) -> Int? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s == "Z" || s == "z" { return 0 }
        guard let sign = s.first, sign == "+" || sign == "-" else { return nil }
        let digits = s.dropFirst().filter { $0 != ":" }
        guard digits.allSatisfy(\.isNumber), digits.count == 2 || digits.count == 4 else { return nil }
        let hours = Int(String(digits.prefix(2))) ?? 0
        let minutes = digits.count == 4 ? Int(String(digits.suffix(2))) ?? 0 : 0
        guard hours <= 14, minutes < 60 else { return nil }
        let total = hours * 3600 + minutes * 60
        return sign == "-" ? -total : total
    }
}

/// Builds ExifTool arguments and parses its output. Kept free of process handling so it can be unit-tested.
public enum ExifToolCommands {
    /// Arguments that read capture time and location as JSON. `#` asks for numeric (signed decimal) values.
    public static let readArguments: [String] = [
        "-json",
        "-DateTimeOriginal",
        "-CreateDate",
        "-OffsetTimeOriginal",
        "-OffsetTime",
        "-GPSPosition#",
        "-Composite:GPSAltitude#",
    ]

    /// Arguments common to every write: modify the file in place without leaving `_original` copies,
    /// and keep the file's modification date.
    public static let writeOptions: [String] = ["-overwrite_original", "-P"]

    /// Writes the position into the standard EXIF GPS tags, the most widely supported location
    /// (Photos, Lightroom, Capture One, Finder, web services) for JPEG, HEIC, TIFF and RAW files alike.
    /// If the file already carries XMP GPS tags, ExifTool updates them with the same values,
    /// so the two copies never contradict each other.
    public static func writeLocationArguments(_ point: TrackPoint) -> [String] {
        var args = [
            "-GPSLatitude*=\(format(point.latitude))",
            "-GPSLongitude*=\(format(point.longitude))",
        ]
        if let elevation = point.elevation, elevation.isFinite {
            args.append("-GPSAltitude*=\(String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), elevation))")
        } else {
            args.append("-GPSAltitude=")
            args.append("-GPSAltitudeRef=")
        }
        args.append("-GPSDateStamp=\(gpsDateFormatter.string(from: point.time))")
        args.append("-GPSTimeStamp=\(gpsTimeFormatter.string(from: point.time))")
        args.append("-GPSMapDatum=WGS-84")
        return args
    }

    /// Removes every EXIF GPS tag and the XMP copies of them.
    public static let removeLocationArguments: [String] = ["-gps:all=", "-xmp-exif:gps*="]

    private static func format(_ value: Double) -> String {
        String(format: "%.7f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private static let gpsDateFormatter: DateFormatter = makeUTCFormatter("yyyy:MM:dd")
    private static let gpsTimeFormatter: DateFormatter = makeUTCFormatter("HH:mm:ss")

    private static func makeUTCFormatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = format
        return f
    }

    /// Parses the JSON printed for `readArguments`, keyed by the file path ExifTool reports (`SourceFile`).
    public static func parseReadOutput(_ json: String) -> [String: PhotoMetadata] {
        guard let start = json.firstIndex(of: "["),
              let data = String(json[start...]).data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return [:] }

        var result: [String: PhotoMetadata] = [:]
        for entry in array {
            guard let path = entry["SourceFile"] as? String else { continue }
            result[path] = metadata(from: entry)
        }
        return result
    }

    static func metadata(from entry: [String: Any]) -> PhotoMetadata {
        func string(_ key: String) -> String? {
            switch entry[key] {
            case let s as String: return s
            case let n as NSNumber: return n.stringValue
            default: return nil
            }
        }
        func double(_ key: String) -> Double? {
            switch entry[key] {
            case let n as NSNumber: return n.doubleValue
            case let s as String: return Double(s.trimmingCharacters(in: .whitespaces))
            default: return nil
            }
        }

        var time: PhotoTime?
        let originalDate = string("DateTimeOriginal").flatMap(ExifDate.parse)
        let parsedDate = originalDate ?? string("CreateDate").flatMap(ExifDate.parse)
        if let parsed = parsedDate {
            let explicitOffset = (originalDate != nil ? string("OffsetTimeOriginal") : nil)
                ?? string("OffsetTime")
            let offset = parsed.offset ?? explicitOffset.flatMap(ExifDate.parseOffset)
            time = PhotoTime(wallClock: parsed.wallClock, embeddedOffset: offset)
        }

        var location: ExistingLocation?
        if let position = string("GPSPosition") {
            let parts = position.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }
            if parts.count >= 2, (-90...90).contains(parts[0]), (-180...180).contains(parts[1]) {
                location = ExistingLocation(latitude: parts[0], longitude: parts[1], altitude: double("GPSAltitude"))
            }
        }
        return PhotoMetadata(time: time, location: location)
    }

    /// Interprets the console output of one write command (`-execute`) for a single file.
    /// Returns nil on success, or an error message.
    public static func writeError(stdout: String, stderr: String) -> String? {
        let updated = stdout.contains("1 image files updated") || stdout.contains("1 image files unchanged")
        if updated { return nil }
        let errorLines = stderr
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("{ready") }
        if let error = errorLines.first(where: { $0.hasPrefix("Error") }) ?? errorLines.first {
            return error
        }
        return "The file could not be updated."
    }
}
