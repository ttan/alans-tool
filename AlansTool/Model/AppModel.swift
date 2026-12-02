import AppKit
import CoreLocation
import Foundation
import Observation
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppModel {
    enum OffsetSource {
        /// The Mac's own time zone, used before anything better is known.
        case system
        /// Chosen automatically: the offset under which most photos fall on the GPX track.
        case autoDetected
        /// Picked by the user.
        case manual
    }

    // MARK: Photos

    /// Files and folders the user dropped or chose. Re-scanned when `includeSubfolders` changes.
    private(set) var photoSources: [URL] = []
    private(set) var photos: [PhotoItem] = []
    private(set) var isLoadingPhotos = false
    private(set) var loadingProgress: (done: Int, total: Int) = (0, 0)

    var includeSubfolders = false {
        didSet { if oldValue != includeSubfolders { reloadPhotos() } }
    }

    // MARK: Tracks

    private(set) var tracks: [GPXTrack] = [] {
        didSet {
            trackIndex = TrackIndex(tracks: tracks)
            trackLines = Self.makeTrackLines(tracks)
        }
    }
    private(set) var trackIndex = TrackIndex(points: [])
    /// Track segments simplified for drawing on the map.
    private(set) var trackLines: [TrackLine] = []

    // MARK: Matching settings

    private(set) var timeSettings = TimeSettings(cameraOffset: TimeZone.current.secondsFromGMT())
    private(set) var offsetSource: OffsetSource = .system

    /// Maximum time between a photo and the nearest track point for the photo to be tagged.
    var maxGap: TimeInterval = 10 * 60 {
        didSet { if oldValue != maxGap { settingsChanged(redetect: true) } }
    }

    // MARK: UI state

    var selection: Set<PhotoItem.ID> = []
    private(set) var operation: OperationProgress?
    var report: OperationReport?
    var alert: AppAlert?
    var isConfirmingOverwrite = false
    var isConfirmingRemoval = false
    /// Incremented when the content of the map changes so it can re-frame everything.
    private(set) var mapContentRevision = 0

    @ObservationIgnored private var metadataCache: [URL: PhotoMetadata] = [:]
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    /// Photos the user chose to leave untouched. Kept across re-scans.
    @ObservationIgnored private var skippedURLs: Set<URL> = []

    var summary: PhotoSummary { PhotoSummary(photos: photos) }
    var hasPhotos: Bool { !photos.isEmpty }
    var hasTracks: Bool { !tracks.isEmpty }
    var isBusy: Bool { operation != nil || isLoadingPhotos }
    /// Something was added: the boxes shrink and the table and map appear.
    var showsPreview: Bool { hasPhotos || hasTracks || isLoadingPhotos }
    var canApply: Bool { hasTracks && summary.matched > 0 && !isBusy }
    var canRemove: Bool { !hasTracks && summary.withLocation > 0 && !isBusy }

    /// The selected photo when exactly one is selected.
    var selectedPhoto: PhotoItem? {
        guard selection.count == 1, let id = selection.first else { return nil }
        return photos.first { $0.id == id }
    }

    // MARK: - Skipping

    func isSkipped(_ id: PhotoItem.ID) -> Bool { skippedURLs.contains(id) }

    /// Leaves the given photos out of Apply (or puts them back).
    func setSkipped(_ ids: Set<PhotoItem.ID>, _ skipped: Bool) {
        guard operation == nil else { return }
        if skipped { skippedURLs.formUnion(ids) } else { skippedURLs.subtract(ids) }
        for i in photos.indices where ids.contains(photos[i].id) {
            photos[i].isSkipped = skipped
        }
    }

    // MARK: - Photos

    func addPhotoItems(_ urls: [URL]) {
        let gpx = urls.filter(PhotoScanner.isGPX)
        if !gpx.isEmpty { addTracks(gpx) }
        let others = urls.filter { !PhotoScanner.isGPX($0) }
        guard !others.isEmpty else { return }
        let known = Set(photoSources.map(\.standardizedFileURL))
        photoSources += others.map(\.standardizedFileURL).filter { !known.contains($0) }
        reloadPhotos()
    }

    func choosePhotos() {
        let panel = NSOpenPanel()
        panel.title = "Choose Photos"
        panel.message = "Choose photos or folders containing photos."
        panel.prompt = "Add"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { addPhotoItems(panel.urls) }
    }

    func clearPhotos() {
        loadTask?.cancel()
        photoSources = []
        photos = []
        selection = []
        skippedURLs = []
        isLoadingPhotos = false
        if offsetSource == .autoDetected { offsetSource = .system }
        mapContentRevision += 1
    }

    private func reloadPhotos() {
        loadTask?.cancel()
        let sources = photoSources
        let includeSubfolders = includeSubfolders
        guard !sources.isEmpty else {
            clearPhotos()
            return
        }
        isLoadingPhotos = true
        loadingProgress = (0, 0)

        loadTask = Task { [weak self] in
            let urls = await Task.detached(priority: .userInitiated) {
                PhotoScanner.photos(in: sources, includeSubfolders: includeSubfolders)
            }.value
            guard let self, !Task.isCancelled else { return }

            let missing = urls.filter { self.metadataCache[$0] == nil }
            self.loadingProgress = (urls.count - missing.count, urls.count)
            do {
                let read = try await ExifToolService.readMetadata(of: missing) { [weak self] count in
                    Task { @MainActor in self?.loadingProgress.done += count }
                }
                guard !Task.isCancelled else { return }
                self.metadataCache.merge(read) { _, new in new }
            } catch {
                guard !Task.isCancelled else { return }
                self.alert = AppAlert(title: "Couldn't Read Photo Metadata", message: error.localizedDescription)
            }

            self.photos = urls.map {
                PhotoItem(url: $0,
                          metadata: self.metadataCache[$0] ?? PhotoMetadata(time: nil, location: nil),
                          isSkipped: self.skippedURLs.contains($0))
            }
            let ids = Set(self.photos.map(\.id))
            self.selection = self.selection.intersection(ids)
            self.skippedURLs = self.skippedURLs.intersection(ids)
            self.isLoadingPhotos = false
            self.settingsChanged(redetect: true)
            self.mapContentRevision += 1
        }
    }

    // MARK: - Tracks

    func chooseTracks() {
        let panel = NSOpenPanel()
        panel.title = "Choose GPX Tracks"
        panel.prompt = "Add"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        if let gpx = UTType(filenameExtension: "gpx") {
            panel.allowedContentTypes = [gpx]
        }
        if panel.runModal() == .OK { addTracks(panel.urls) }
    }

    func addTracks(_ urls: [URL]) {
        let files = PhotoScanner.gpxFiles(in: urls)
        guard !files.isEmpty else {
            alert = AppAlert(title: "No GPX Files Found", message: "Only .gpx files can be added as tracks.")
            return
        }
        let knownFiles = Set(tracks.compactMap { $0.sourceURL?.standardizedFileURL })
        let newFiles = files.filter { !knownFiles.contains($0.standardizedFileURL) }
        guard !newFiles.isEmpty else { return }

        Task { [weak self] in
            let parsed = await Task.detached(priority: .userInitiated) { () -> ([GPXTrack], [String]) in
                var tracks: [GPXTrack] = []
                var errors: [String] = []
                for url in newFiles {
                    do { tracks.append(try GPXParser.parse(contentsOf: url)) } catch { errors.append(error.localizedDescription) }
                }
                return (tracks, errors)
            }.value
            guard let self else { return }
            if !parsed.1.isEmpty {
                let title = parsed.1.count == 1 ? "Couldn't Read the GPX File" : "Couldn't Read \(parsed.1.count) GPX Files"
                self.alert = AppAlert(title: title, message: parsed.1.joined(separator: "\n"))
            }
            guard !parsed.0.isEmpty else { return }
            self.tracks += parsed.0
            self.settingsChanged(redetect: true)
            self.mapContentRevision += 1
        }
    }

    func removeTrack(_ track: GPXTrack) {
        tracks.removeAll { $0.id == track.id }
        settingsChanged(redetect: true)
        mapContentRevision += 1
    }

    func clearTracks() {
        tracks = []
        if offsetSource == .autoDetected { offsetSource = .system }
        settingsChanged(redetect: false)
        mapContentRevision += 1
    }

    private static func makeTrackLines(_ tracks: [GPXTrack]) -> [TrackLine] {
        let maxPointsPerLine = 3000
        var lines: [TrackLine] = []
        for track in tracks {
            for segment in track.segments where segment.count > 1 {
                let step = max(1, segment.count / maxPointsPerLine)
                var coordinates = stride(from: 0, to: segment.count, by: step).map {
                    CLLocationCoordinate2D(latitude: segment[$0].latitude, longitude: segment[$0].longitude)
                }
                if let last = segment.last, (segment.count - 1) % step != 0 {
                    coordinates.append(CLLocationCoordinate2D(latitude: last.latitude, longitude: last.longitude))
                }
                lines.append(TrackLine(id: lines.count, coordinates: coordinates))
            }
        }
        return lines
    }

    // MARK: - Time matching

    func setCameraOffset(_ offset: Int) {
        offsetSource = .manual
        timeSettings.cameraOffset = offset
        settingsChanged(redetect: false)
    }

    func setPreferEmbeddedOffset(_ value: Bool) {
        timeSettings.preferEmbeddedOffset = value
        settingsChanged(redetect: true)
    }

    /// Goes back to choosing the camera time zone automatically.
    func autoDetectOffset() {
        offsetSource = .system
        settingsChanged(redetect: true)
    }

    /// Photos whose time depends on the camera time zone setting.
    var photosUsingCameraOffset: Int {
        photos.filter { photo in photo.metadata.time.map { !timeSettings.usesEmbeddedOffset($0) } ?? false }.count
    }

    private func settingsChanged(redetect: Bool) {
        if redetect, offsetSource != .manual {
            detectCameraOffset()
        }
        let index = trackIndex
        let settings = timeSettings
        let gap = maxGap
        for i in photos.indices {
            photos[i].outcome = Geotagger.match(photos[i].metadata.time, index: index, settings: settings, maxGap: gap)
        }
    }

    /// Picks the camera UTC offset under which the most photos land within `maxGap` of a track point.
    /// Falls back to the Mac's time zone (at the date of the photos) when nothing matches.
    private func detectCameraOffset() {
        let times = photos.compactMap(\.metadata.time)
        let systemOffset = Self.systemOffset(around: times.first?.wallClock)
        var settings = timeSettings
        settings.cameraOffset = systemOffset

        if !trackIndex.isEmpty,
           let suggestion = Geotagger.suggestCameraOffset(times: times, index: trackIndex, settings: settings, maxGap: maxGap) {
            timeSettings.cameraOffset = suggestion.offset
            offsetSource = .autoDetected
        } else {
            timeSettings.cameraOffset = systemOffset
            offsetSource = .system
        }
    }

    private static func systemOffset(around wallClock: Date?) -> Int {
        guard let wallClock else { return TimeZone.current.secondsFromGMT() }
        return TimeZone.current.secondsFromGMT(for: wallClock)
    }

    // MARK: - Writing

    /// Starts tagging; asks first when some matched photos already have a location.
    func requestApply() {
        guard canApply else { return }
        if summary.willReplace > 0 {
            isConfirmingOverwrite = true
        } else {
            apply(replaceExisting: false)
        }
    }

    func apply(replaceExisting: Bool) {
        var jobs: [WriteJob] = []
        var skipped = 0
        for photo in photos {
            guard let point = photo.newPoint else { continue }
            if photo.hasLocation && !replaceExisting {
                skipped += 1
                continue
            }
            jobs.append(WriteJob(url: photo.url, arguments: ExifToolCommands.writeLocationArguments(point)))
        }
        run(jobs, title: "Writing locations", reportTitle: "Locations written", successVerb: "tagged", skipped: skipped,
            failureTitle: "Couldn't Write Locations")
    }

    func requestRemoval() {
        guard canRemove else { return }
        isConfirmingRemoval = true
    }

    func removeLocations() {
        let jobs = photos.filter(\.hasLocation).map {
            WriteJob(url: $0.url, arguments: ExifToolCommands.removeLocationArguments)
        }
        run(jobs, title: "Removing locations", reportTitle: "Locations removed", successVerb: "cleaned", skipped: 0,
            failureTitle: "Couldn't Remove Locations")
    }

    func cancelOperation() {
        operation?.cancel.cancel()
    }

    private func run(_ jobs: [WriteJob], title: String, reportTitle: String, successVerb: String, skipped: Int,
                     failureTitle: String) {
        guard !jobs.isEmpty else {
            report = OperationReport(title: reportTitle, succeeded: 0, skipped: skipped, cancelled: 0,
                                     failures: [], successVerb: successVerb)
            return
        }
        let cancel = CancellationFlag()
        operation = OperationProgress(title: title, done: 0, total: jobs.count, cancel: cancel)

        Task { [weak self] in
            var result = WriteReport()
            var failure: Error?
            do {
                result = try await ExifToolService.write(jobs, cancel: cancel) { [weak self] count in
                    Task { @MainActor in self?.operation?.done += count }
                }
            } catch {
                failure = error
            }
            guard let self else { return }

            // Re-read the files that changed so the list and map show what is now in them.
            let changed = result.succeeded
            if !changed.isEmpty, let fresh = try? await ExifToolService.readMetadata(of: changed, progress: { _ in }) {
                self.metadataCache.merge(fresh) { _, new in new }
                for i in self.photos.indices {
                    if let metadata = fresh[self.photos[i].url] { self.photos[i].metadata = metadata }
                }
            }
            self.settingsChanged(redetect: false)
            self.operation = nil
            self.mapContentRevision += 1

            if let failure {
                self.alert = AppAlert(title: failureTitle, message: failure.localizedDescription)
            } else {
                self.report = OperationReport(title: reportTitle, succeeded: result.succeeded.count, skipped: skipped,
                                              cancelled: result.cancelled, failures: result.failed,
                                              successVerb: successVerb)
            }
        }
    }
}

/// An error shown in an alert: a title that says what failed, and the details.
struct AppAlert {
    var title: String
    var message: String
}
