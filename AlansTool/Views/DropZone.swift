import SwiftUI

/// A drop target card (boxes A and B of the sketch). Empty, it invites a drop with a large tinted badge
/// and a dashed border; filled, it becomes a compact card with a header and its contents.
struct DropZone<Actions: View, Filled: View>: View {
    let title: String
    /// Header text once filled, e.g. "214 Photos".
    let filledTitle: String
    let prompt: String
    let systemImage: String
    let tint: Color
    let isFilled: Bool
    /// The box is in the short top row (the preview is showing): an empty box lays out on one line.
    let isCompact: Bool
    let isEnabled: Bool
    let onDrop: ([URL]) -> Void
    @ViewBuilder let actions: () -> Actions
    @ViewBuilder let filled: () -> Filled

    /// A drag is over the box and the box accepts it.
    @State private var isTargeted = false
    /// A drag is over the box while it can't accept drops (an operation is running).
    @State private var isRefusing = false

    var body: some View {
        ZStack {
            if isFilled {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        badge(size: 30, symbolSize: 14)
                        Text(filledTitle)
                            .font(.headline)
                        Spacer(minLength: 8)
                        actions()
                    }
                    filled()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .clipped()
                }
                .padding(16)
                .card(tint: tint)
            } else if isCompact {
                HStack(spacing: 16) {
                    badge(size: 48, symbolSize: 20)
                        .scaleEffect(isTargeted ? 1.08 : 1)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.headline)
                        Text(prompt.replacingOccurrences(of: "\n", with: " · "))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    actions()
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .card(tint: tint, bordered: false)
                .overlay {
                    Theme.card
                        .strokeBorder(tint.opacity(isTargeted ? 0.9 : 0.5),
                                      style: StrokeStyle(lineWidth: isTargeted ? 2.5 : 1.5, dash: [8, 6]))
                }
            } else {
                VStack(spacing: 12) {
                    badge(size: 72, symbolSize: 30)
                        .scaleEffect(isTargeted ? 1.08 : 1)
                    VStack(spacing: 4) {
                        Text(title)
                            .font(.title2.weight(.semibold))
                        Text(prompt)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    actions()
                        .padding(.top, 4)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .card(tint: tint, bordered: false)
                .overlay {
                    Theme.card
                        .strokeBorder(tint.opacity(isTargeted ? 0.9 : 0.5),
                                      style: StrokeStyle(lineWidth: isTargeted ? 2.5 : 1.5, dash: [8, 6]))
                }
            }

            if isTargeted && isFilled {
                Theme.card.strokeBorder(tint, lineWidth: 2.5)
            }
            if isTargeted {
                Theme.card.fill(tint.opacity(0.10)).allowsHitTesting(false)
            }
            if isRefusing {
                Theme.card.fill(.regularMaterial)
                Label("Wait until the current operation finishes", systemImage: "circle.slash")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Theme.card)
        .dropDestination(for: URL.self) { urls, _ in
            guard isEnabled, !urls.isEmpty else { return false }
            onDrop(urls)
            return true
        } isTargeted: { targeted in
            isTargeted = targeted && isEnabled
            isRefusing = targeted && !isEnabled
        }
        .animation(.spring(duration: 0.25), value: isTargeted)
    }

    /// The box's symbol on a soft tinted circle.
    private func badge(size: CGFloat, symbolSize: CGFloat) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: symbolSize, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.16), in: Circle())
            .overlay { Circle().strokeBorder(tint.opacity(0.25), lineWidth: 1) }
            .accessibilityHidden(true)
    }
}

/// Box A: photos.
struct PhotosPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let isFilled = model.hasPhotos || model.isLoadingPhotos
        DropZone(title: "Photos",
                 filledTitle: model.photos.count == 1 ? "1 Photo" : "\(model.photos.count) Photos",
                 prompt: "Drop photos or a folder here\nJPEG, HEIC, PNG, TIFF and RAW",
                 systemImage: "photo.on.rectangle.angled",
                 tint: Theme.photos,
                 isFilled: isFilled,
                 isCompact: model.showsPreview,
                 isEnabled: model.operation == nil,
                 onDrop: model.addPhotoItems) {
            HStack(spacing: 8) {
                Toggle("Include subfolders", isOn: $model.includeSubfolders)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                Button("Choose…", systemImage: "folder", action: model.choosePhotos)
                    .glassButtonStyle()
                if isFilled {
                    Button("Clear Photos", systemImage: "xmark", action: model.clearPhotos)
                        .labelStyle(.iconOnly)
                        .glassButtonStyle()
                        .help("Clear Photos")
                        .disabled(model.photoSources.isEmpty)
                }
            }
            .disabled(model.operation != nil)
        } filled: {
            PhotosSummaryView()
        }
    }
}

private struct PhotosSummaryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if model.isLoadingPhotos {
                let progress = model.loadingProgress
                if progress.total > 0 {
                    ProgressView(value: Double(progress.done), total: Double(progress.total)) {
                        Text("Reading metadata… \(progress.done) of \(progress.total)")
                            .font(.callout)
                    }
                    .tint(Theme.photos)
                } else {
                    ProgressView("Looking for photos…")
                        .controlSize(.small)
                        .font(.callout)
                }
            } else {
                Text(formats)
                if let range = dateRange {
                    Text(range)
                        .foregroundStyle(.secondary)
                }
                Text(sourcesDescription)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .font(.callout)
    }

    private var formats: String {
        var counts: [String: Int] = [:]
        for photo in model.photos { counts[photo.url.pathExtension.uppercased(), default: 0] += 1 }
        let parts = counts.sorted { $0.value > $1.value }.map { "\($0.value) \($0.key)" }
        return parts.isEmpty ? "No supported photos found" : parts.joined(separator: " · ")
    }

    private var dateRange: String? {
        let dates = model.photos.compactMap { $0.metadata.time?.wallClock }
        guard let first = dates.min(), let last = dates.max() else { return nil }
        let start = Format.cameraTime(PhotoTime(wallClock: first))
        if last.timeIntervalSince(first) < 60 { return "Taken \(start)" }
        return "Taken \(start) – \(Format.cameraTime(PhotoTime(wallClock: last)))"
    }

    private var sourcesDescription: String {
        model.photoSources.map(\.lastPathComponent).joined(separator: ", ")
    }
}

/// Box B: GPX tracks.
struct TracksPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DropZone(title: "GPX Track",
                 filledTitle: model.tracks.count == 1 ? "1 Track" : "\(model.tracks.count) Tracks",
                 prompt: "Drop one or more GPX files here",
                 systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                 tint: Theme.track,
                 isFilled: model.hasTracks,
                 isCompact: model.showsPreview,
                 isEnabled: model.operation == nil,
                 onDrop: model.addTracks) {
            HStack(spacing: 8) {
                Button("Choose…", systemImage: "folder", action: model.chooseTracks)
                    .glassButtonStyle()
                if model.hasTracks {
                    Button("Clear Tracks", systemImage: "xmark", action: model.clearTracks)
                        .labelStyle(.iconOnly)
                        .glassButtonStyle()
                        .help("Clear Tracks")
                }
            }
            .disabled(model.operation != nil)
        } filled: {
            TracksListView()
        }
    }
}

private struct TracksListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(model.tracks) { track in
                    HStack(alignment: .center, spacing: 10) {
                        Capsule()
                            .fill(Theme.track)
                            .frame(width: 3, height: 26)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(track.name)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text(details(for: track))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            model.removeTrack(track)
                        } label: {
                            Label("Remove \(track.name)", systemImage: "xmark.circle.fill")
                                .labelStyle(.iconOnly)
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .help("Remove this track")
                        .disabled(model.operation != nil)
                    }
                }
            }
        }
        .font(.callout)
    }

    private func details(for track: GPXTrack) -> String {
        var parts = ["\(track.pointCount) points"]
        if let start = track.startTime, let end = track.endTime {
            parts.append("\(Format.trackTime(start)) – \(end.formatted(date: .omitted, time: .shortened))")
        }
        return parts.joined(separator: " · ")
    }
}
