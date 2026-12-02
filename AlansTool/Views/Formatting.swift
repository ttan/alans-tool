import Foundation

enum Format {
    /// `UTC+02:00`, `UTC−05:30`, `UTC`
    static func utcOffset(_ seconds: Int) -> String {
        guard seconds != 0 else { return "UTC" }
        let sign = seconds > 0 ? "+" : "−"
        let absolute = abs(seconds)
        return String(format: "UTC%@%02d:%02d", sign, absolute / 3600, (absolute % 3600) / 60)
    }

    /// A short human description of a time distance, e.g. `45 s`, `12 min`, `3 h 5 min`, `2 days`.
    static func duration(_ interval: TimeInterval) -> String {
        let seconds = Int(interval.rounded())
        if seconds < 60 { return "\(seconds) s" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        if hours < 48 {
            let rest = minutes % 60
            return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
        }
        return "\(hours / 24) days"
    }

    static func coordinate(latitude: Double, longitude: Double) -> String {
        String(format: "%.5f° %@, %.5f° %@",
               abs(latitude), latitude >= 0 ? "N" : "S",
               abs(longitude), longitude >= 0 ? "E" : "W")
    }

    static func altitude(_ meters: Double) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
    }

    /// The camera's wall-clock time. It is stored as a UTC date whose fields equal the camera's,
    /// so it is formatted in UTC to show exactly what the camera recorded.
    static func cameraTime(_ time: PhotoTime) -> String {
        cameraFormatter.string(from: time.wallClock)
    }

    static func trackTime(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    private static let cameraFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .medium
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()
}
