import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// A single timed position from a GPX track.
public struct TrackPoint: Equatable, Sendable {
    public var time: Date
    public var latitude: Double
    public var longitude: Double
    public var elevation: Double?

    public init(time: Date, latitude: Double, longitude: Double, elevation: Double? = nil) {
        self.time = time
        self.latitude = latitude
        self.longitude = longitude
        self.elevation = elevation
    }
}

/// The timed points of one GPX file, split into segments as they appear in the file.
public struct GPXTrack: Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var sourceURL: URL?
    public var segments: [[TrackPoint]]

    public init(name: String, sourceURL: URL? = nil, segments: [[TrackPoint]]) {
        self.id = UUID()
        self.name = name
        self.sourceURL = sourceURL
        self.segments = segments
    }

    public var pointCount: Int { segments.reduce(0) { $0 + $1.count } }
    public var startTime: Date? { segments.lazy.compactMap { $0.first?.time }.min() }
    public var endTime: Date? { segments.lazy.compactMap { $0.last?.time }.max() }
}

public enum GPXError: LocalizedError, Equatable {
    case invalidFile(String)
    case noTimedPoints(String)

    public var errorDescription: String? {
        switch self {
        case .invalidFile(let name): return "“\(name)” is not a valid GPX file."
        case .noTimedPoints(let name): return "“\(name)” contains no track points with a time stamp."
        }
    }
}

public enum GPXParser {
    public static func parse(contentsOf url: URL) throws -> GPXTrack {
        let data = try Data(contentsOf: url)
        return try parse(data: data, fileName: url.lastPathComponent, sourceURL: url)
    }

    /// Parses `<trkpt>` and `<rtept>` elements that carry a `<time>`. Points without a time are ignored,
    /// because they cannot be matched to a photo.
    public static func parse(data: Data, fileName: String, sourceURL: URL? = nil) throws -> GPXTrack {
        let parser = XMLParser(data: data)
        let delegate = GPXParserDelegate()
        parser.delegate = delegate
        guard parser.parse(), delegate.sawGPXRoot else {
            throw GPXError.invalidFile(fileName)
        }
        delegate.closeSegment()
        let segments = delegate.segments
            .map { $0.sorted { $0.time < $1.time } }
            .filter { !$0.isEmpty }
        guard !segments.isEmpty else { throw GPXError.noTimedPoints(fileName) }
        let fallbackName = (fileName as NSString).deletingPathExtension
        let name = delegate.trackName.flatMap { $0.isEmpty ? nil : $0 } ?? fallbackName
        return GPXTrack(name: name, sourceURL: sourceURL, segments: segments)
    }

    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Parses GPX (ISO 8601) times. A time without a zone designator is treated as UTC, as the GPX spec requires.
    public static func parseTime(_ raw: String) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if let d = isoPlain.date(from: s) ?? isoFractional.date(from: s) { return d }
        let withZone = s + "Z"
        return isoPlain.date(from: withZone) ?? isoFractional.date(from: withZone)
    }
}

private final class GPXParserDelegate: NSObject, XMLParserDelegate {
    var segments: [[TrackPoint]] = []
    var trackName: String?
    var sawGPXRoot = false

    private var current: [TrackPoint] = []
    private var stack: [String] = []
    private var text = ""

    private var pointLat: Double?
    private var pointLon: Double?
    private var pointTime: Date?
    private var pointEle: Double?
    private var insidePoint = false

    func closeSegment() {
        if !current.isEmpty { segments.append(current) }
        current = []
    }

    private static func localName(_ qName: String) -> String {
        if let idx = qName.lastIndex(of: ":") { return String(qName[qName.index(after: idx)...]).lowercased() }
        return qName.lowercased()
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = Self.localName(elementName)
        stack.append(name)
        text = ""
        switch name {
        case "gpx":
            sawGPXRoot = true
        case "trkseg", "rte":
            closeSegment()
        case "trkpt", "rtept":
            insidePoint = true
            pointLat = attributeDict["lat"].flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            pointLon = attributeDict["lon"].flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            pointTime = nil
            pointEle = nil
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = Self.localName(elementName)
        let parent = stack.count >= 2 ? stack[stack.count - 2] : nil
        switch name {
        case "time" where insidePoint && (parent == "trkpt" || parent == "rtept"):
            pointTime = GPXParser.parseTime(text)
        case "ele" where insidePoint && (parent == "trkpt" || parent == "rtept"):
            pointEle = Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
        case "name" where !insidePoint && (parent == "trk" || parent == "rte"):
            if trackName == nil {
                trackName = text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        case "trkpt", "rtept":
            if let lat = pointLat, let lon = pointLon, let time = pointTime,
               (-90...90).contains(lat), (-180...180).contains(lon) {
                current.append(TrackPoint(time: time, latitude: lat, longitude: lon, elevation: pointEle))
            }
            insidePoint = false
        case "trkseg", "trk", "rte":
            closeSegment()
        default:
            break
        }
        if !stack.isEmpty { stack.removeLast() }
        text = ""
    }
}
