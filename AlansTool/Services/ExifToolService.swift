import Foundation

/// A flag shared with background workers so the user can stop a long operation.
final class CancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool { lock.withLock { cancelled } }
    func cancel() { lock.withLock { cancelled = true } }
}

struct WriteJob: Sendable {
    let url: URL
    let arguments: [String]
}

struct WriteFailure: Identifiable, Sendable {
    let id = UUID()
    let url: URL
    let message: String
}

struct WriteReport: Sendable {
    var succeeded: [URL] = []
    var failed: [WriteFailure] = []
    var cancelled: Int = 0
}

/// Runs ExifTool on several processes in parallel.
enum ExifToolService {
    private static var workerCount: Int {
        max(1, min(4, ProcessInfo.processInfo.activeProcessorCount / 2))
    }

    /// Reads capture date and existing location of every file. `progress` receives the number of files just finished.
    static func readMetadata(of urls: [URL], progress: @escaping @Sendable (Int) -> Void) async throws -> [URL: PhotoMetadata] {
        guard !urls.isEmpty else { return [:] }
        let chunks = stride(from: 0, to: urls.count, by: 50).map { Array(urls[$0..<min($0 + 50, urls.count)]) }
        let assignments = distribute(chunks, into: min(workerCount, chunks.count))

        return try await withThrowingTaskGroup(of: [URL: PhotoMetadata].self) { group in
            for assigned in assignments {
                group.addTask {
                    try await runInBackground {
                        let session = try ExifToolSession()
                        defer { session.close() }
                        var result: [URL: PhotoMetadata] = [:]
                        for chunk in assigned {
                            let (out, _) = try session.execute(ExifToolCommands.readArguments + chunk.map(\.path))
                            let parsed = ExifToolCommands.parseReadOutput(out)
                            for url in chunk {
                                result[url] = parsed[url.path] ?? PhotoMetadata(time: nil, location: nil)
                            }
                            progress(chunk.count)
                        }
                        return result
                    }
                }
            }
            var merged: [URL: PhotoMetadata] = [:]
            for try await partial in group {
                merged.merge(partial) { first, _ in first }
            }
            return merged
        }
    }

    /// Modifies files in place. Each job is a separate ExifTool command so one bad file cannot affect another.
    static func write(_ jobs: [WriteJob], cancel: CancellationFlag,
                      progress: @escaping @Sendable (Int) -> Void) async throws -> WriteReport {
        guard !jobs.isEmpty else { return WriteReport() }
        let assignments = distribute(jobs, into: min(workerCount, jobs.count))

        return try await withThrowingTaskGroup(of: WriteReport.self) { group in
            for assigned in assignments {
                group.addTask {
                    try await runInBackground {
                        let session = try ExifToolSession()
                        defer { session.close() }
                        var report = WriteReport()
                        for job in assigned {
                            if cancel.isCancelled {
                                report.cancelled += 1
                                continue
                            }
                            let arguments = ExifToolCommands.writeOptions + job.arguments + [job.url.path]
                            let (out, err) = try session.execute(arguments)
                            if let message = ExifToolCommands.writeError(stdout: out, stderr: err) {
                                report.failed.append(WriteFailure(url: job.url, message: message))
                            } else {
                                report.succeeded.append(job.url)
                            }
                            progress(1)
                        }
                        return report
                    }
                }
            }
            var total = WriteReport()
            for try await partial in group {
                total.succeeded += partial.succeeded
                total.failed += partial.failed
                total.cancelled += partial.cancelled
            }
            return total
        }
    }

    /// Splits items round-robin into `count` lists.
    private static func distribute<T>(_ items: [T], into count: Int) -> [[T]] {
        var buckets = Array(repeating: [T](), count: max(1, count))
        for (i, item) in items.enumerated() {
            buckets[i % buckets.count].append(item)
        }
        return buckets.filter { !$0.isEmpty }
    }

    /// ExifTool calls block, so they run on a dispatch queue rather than tying up Swift's concurrency threads.
    private static func runInBackground<T>(_ work: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try work() })
            }
        }
    }
}
