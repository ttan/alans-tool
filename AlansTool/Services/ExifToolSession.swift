import Foundation

enum ExifToolError: LocalizedError {
    case notBundled
    case perlMissing
    case processEnded(String)

    var errorDescription: String? {
        switch self {
        case .notBundled:
            return "ExifTool is missing from the application bundle."
        case .perlMissing:
            return "Perl (/usr/bin/perl) is required to read and write photo metadata but was not found on this Mac."
        case .processEnded(let detail):
            return "ExifTool stopped unexpectedly. \(detail)"
        }
    }
}

/// A long-running ExifTool process (`-stay_open` mode). Starting Perl and ExifTool takes a moment, so one
/// process handles many commands. Every method blocks: call them from a background thread.
final class ExifToolSession {
    private static let perlPath = "/usr/bin/perl"

    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let errors = Pipe()

    private let lock = NSLock()
    private let dataArrived = DispatchSemaphore(value: 0)
    private var outBuffer = Data()
    private var errBuffer = Data()
    private var commandNumber = 0
    private var closed = false

    static func scriptURL() -> URL? {
        Bundle.main.url(forResource: "exiftool", withExtension: nil, subdirectory: "exiftool")
    }

    /// Writing to a pipe whose reader has exited raises SIGPIPE, which would terminate the app.
    /// Ignoring it turns that into a regular write error instead.
    private static let ignoreSIGPIPE: Void = {
        _ = signal(SIGPIPE, SIG_IGN)
    }()

    init() throws {
        _ = Self.ignoreSIGPIPE
        guard let script = Self.scriptURL() else { throw ExifToolError.notBundled }
        guard FileManager.default.isExecutableFile(atPath: Self.perlPath) else { throw ExifToolError.perlMissing }

        process.executableURL = URL(fileURLWithPath: Self.perlPath)
        process.arguments = [script.path, "-stay_open", "True", "-@", "-"]
        var environment = ProcessInfo.processInfo.environment
        environment["LC_ALL"] = "en_US.UTF-8"
        environment.removeValue(forKey: "PERL5LIB")
        environment.removeValue(forKey: "PERL5OPT")
        process.environment = environment
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors

        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            self?.receive(handle.availableData, isError: false)
        }
        errors.fileHandleForReading.readabilityHandler = { [weak self] handle in
            self?.receive(handle.availableData, isError: true)
        }
        try process.run()
    }

    deinit {
        close()
    }

    private func receive(_ data: Data, isError: Bool) {
        if data.isEmpty { // end of file
            output.fileHandleForReading.readabilityHandler = nil
            errors.fileHandleForReading.readabilityHandler = nil
        }
        lock.lock()
        if isError { errBuffer.append(data) } else { outBuffer.append(data) }
        lock.unlock()
        dataArrived.signal()
    }

    /// Runs one ExifTool command (one argument per element) and returns what it printed.
    func execute(_ arguments: [String]) throws -> (stdout: String, stderr: String) {
        commandNumber += 1
        let number = commandNumber
        let marker = "{ready\(number)}"
        let markerData = Data(marker.utf8)

        // Each argument goes on its own line. `-echo4` prints the marker on stderr once the command is done,
        // so both streams can be read up to a known point.
        let lines = arguments.map { $0.replacingOccurrences(of: "\n", with: " ") }
            + ["-echo4", marker, "-execute\(number)"]
        let payload = Data((lines.joined(separator: "\n") + "\n").utf8)
        do {
            try input.fileHandleForWriting.write(contentsOf: payload)
        } catch {
            throw ExifToolError.processEnded(error.localizedDescription)
        }

        while true {
            lock.lock()
            let outRange = outBuffer.range(of: markerData)
            let errRange = errBuffer.range(of: markerData)
            if let outRange, let errRange {
                let out = String(decoding: outBuffer[..<outRange.lowerBound], as: UTF8.self)
                let err = String(decoding: errBuffer[..<errRange.lowerBound], as: UTF8.self)
                outBuffer.removeSubrange(..<Self.endOfLine(after: outRange.upperBound, in: outBuffer))
                errBuffer.removeSubrange(..<Self.endOfLine(after: errRange.upperBound, in: errBuffer))
                lock.unlock()
                return (out, err)
            }
            lock.unlock()

            if dataArrived.wait(timeout: .now() + 1) == .timedOut, !process.isRunning {
                let err = lock.withLock { String(decoding: errBuffer, as: UTF8.self) }
                throw ExifToolError.processEnded(err.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
    }

    private static func endOfLine(after index: Data.Index, in data: Data) -> Data.Index {
        var i = index
        while i < data.endIndex, data[i] == UInt8(ascii: "\n") || data[i] == UInt8(ascii: "\r") {
            i = data.index(after: i)
        }
        return i
    }

    func close() {
        lock.lock()
        let alreadyClosed = closed
        closed = true
        lock.unlock()
        guard !alreadyClosed else { return }
        if process.isRunning {
            try? input.fileHandleForWriting.write(contentsOf: Data("-stay_open\nFalse\n".utf8))
        }
        try? input.fileHandleForWriting.close()
    }
}
