import SwiftUI

/// A dashed drop target (boxes A and B of the sketch).
struct DropZone<Filled: View>: View {
    let title: String
    let prompt: String
    let systemImage: String
    let isFilled: Bool
    let isEnabled: Bool
    let onDrop: ([URL]) -> Void
    @ViewBuilder let filled: () -> Filled

    /// A drag is over the box and the box accepts it.
    @State private var isTargeted = false
    /// A drag is over the box while it can't accept drops (an operation is running).
    @State private var isRefusing = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isTargeted ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.035))
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isTargeted ? Color.accentColor : Color.secondary.opacity(0.45),
                              style: StrokeStyle(lineWidth: isTargeted ? 2.5 : 1.5, dash: [7, 5]))

            if isFilled {
                filled()
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
            } else {
                VStack(spacing: 10) {
                    Image(systemName: systemImage)
                        .font(.system(size: 38))
                        .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary)
                    Text(title)
                        .font(.title3.weight(.semibold))
                    Text(prompt)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }

            if isRefusing {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.regularMaterial)
                Label("Wait until the current operation finishes", systemImage: "circle.slash")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            guard isEnabled, !urls.isEmpty else { return false }
            onDrop(urls)
            return true
        } isTargeted: { targeted in
            isTargeted = targeted && isEnabled
            isRefusing = targeted && !isEnabled
        }
        .animation(.easeOut(duration: 0.15), value: isTargeted)
    }
}

/// Box A: photos.
struct PhotosPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 10) {
            DropZone(title: "Photos",
                     prompt: "Drop photos or a folder here\nJPEG, HEIC, PNG, TIFF and RAW",
                     systemImage: "photo.on.rectangle.angled",
                     isFilled: model.hasPhotos || model.isLoadingPhotos,
                     isEnabled: model.operation == nil,
                     onDrop: model.addPhotoItems) {
                PhotosSummaryView()
            }

            HStack(spacing: 8) {
                Button("Choose…", systemImage: "folder", action: model.choosePhotos)
                Button("Clear", systemImage: "xmark", action: model.clearPhotos)
                    .disabled(model.photoSources.isEmpty)
                Spacer()
                Toggle("Include subfolders", isOn: $model.includeSubfolders)
                    .toggleStyle(.checkbox)
            }
            .disabled(model.operation != nil)
        }
    }
}

private struct PhotosSummaryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.photos.count == 1 ? "1 photo" : "\(model.photos.count) photos")
                .font(.title3.weight(.semibold))

            if model.isLoadingPhotos {
                let progress = model.loadingProgress
                if progress.total > 0 {
                    ProgressView(value: Double(progress.done), total: Double(progress.total)) {
                        Text("Reading metadata… \(progress.done) of \(progress.total)")
                            .font(.callout)
                    }
                } else {
                    ProgressView("Looking for photos…")
                        .controlSize(.small)
                        .font(.callout)
                }
            } else {
                Text(formats)
                    .foregroundStyle(.secondary)
                if let range = dateRange {
                    Text(range)
                        .foregroundStyle(.secondary)
                }
                Text(sourcesDescription)
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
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
        VStack(alignment: .leading, spacing: 10) {
            DropZone(title: "GPX Track",
                     prompt: "Drop one or more GPX files here",
                     systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                     isFilled: model.hasTracks,
                     isEnabled: model.operation == nil,
                     onDrop: model.addTracks) {
                TracksListView()
            }

            HStack(spacing: 8) {
                Button("Choose…", systemImage: "folder", action: model.chooseTracks)
                Button("Clear", systemImage: "xmark", action: model.clearTracks)
                    .disabled(!model.hasTracks)
                Spacer()
            }
            .disabled(model.operation != nil)
        }
    }
}

private struct TracksListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.tracks.count == 1 ? "1 track" : "\(model.tracks.count) tracks")
                .font(.title3.weight(.semibold))
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(model.tracks) { track in
                        HStack(alignment: .center) {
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
        }
    }

    private func details(for track: GPXTrack) -> String {
        var parts = ["\(track.pointCount) points"]
        if let start = track.startTime, let end = track.endTime {
            parts.append("\(Format.trackTime(start)) – \(end.formatted(date: .omitted, time: .shortened))")
        }
        return parts.joined(separator: " · ")
    }
}
