import SwiftUI

/// The preview list: every photo with its capture time, what will happen to it, and its location.
struct PhotoTableView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Table(model.photos, selection: $model.selection) {
            TableColumn("Photo") { photo in
                HStack(spacing: 8) {
                    ThumbnailView(url: photo.url)
                    Text(photo.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .help(photo.url.path)
            }
            .width(min: 150, ideal: 220)

            TableColumn("Taken") { photo in
                if let time = photo.metadata.time {
                    Text(Format.cameraTime(time))
                        .monospacedDigit()
                } else {
                    Text("—").foregroundStyle(.tertiary)
                }
            }
            .width(min: 120, ideal: 170)

            TableColumn("Status") { photo in
                StatusLabel(status: photo.status, maxGap: model.maxGap, outcome: photo.outcome)
            }
            .width(min: 140, ideal: 180)

            TableColumn("Location") { photo in
                LocationCell(photo: photo)
            }
            .width(min: 160, ideal: 230)
        }
        .overlay {
            if model.photos.isEmpty && !model.isLoadingPhotos {
                ContentUnavailableView("No Photos",
                                       systemImage: "photo.on.rectangle.angled",
                                       description: Text("Add photos to preview where they will be placed."))
            }
        }
    }
}

struct StatusLabel: View {
    let status: PhotoStatus
    let maxGap: TimeInterval
    let outcome: MatchOutcome

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(color)
        }
        .help(explanation)
    }

    private var title: String {
        switch status {
        case .willTag: return "Will be tagged"
        case .willReplace: return "Has location — will ask"
        case .tooFar(let delta): return "Off track (\(Format.duration(delta)))"
        case .noTimestamp: return "No capture date"
        case .hasLocation: return "Has location"
        case .noLocation: return "No location"
        }
    }

    private var symbol: String {
        switch status {
        case .willTag: return "checkmark.circle.fill"
        case .willReplace: return "exclamationmark.triangle.fill"
        case .tooFar: return "clock.badge.xmark"
        case .noTimestamp: return "calendar.badge.exclamationmark"
        case .hasLocation: return "location.fill"
        case .noLocation: return "location.slash"
        }
    }

    private var color: Color {
        switch status {
        case .willTag: return .green
        case .willReplace: return .orange
        case .tooFar: return .secondary
        case .noTimestamp: return .red
        case .hasLocation: return .blue
        case .noLocation: return .secondary
        }
    }

    private var explanation: String {
        switch outcome {
        case .matched(_, let delta):
            let base = "Nearest track point is \(Format.duration(delta)) from the photo."
            return status == .willReplace ? base + " The photo already has a location." : base
        case .tooFar(let delta):
            return "The nearest track point is \(Format.duration(delta)) away; the limit is \(Format.duration(maxGap)). Check the camera time zone."
        case .noTimestamp:
            return "The photo has no capture date, so it cannot be matched to the track."
        case .noTrack:
            return status == .hasLocation ? "The photo contains location data." : "The photo has no location data."
        }
    }
}

private struct LocationCell: View {
    let photo: PhotoItem

    var body: some View {
        if let point = photo.outcome.point {
            VStack(alignment: .leading, spacing: 0) {
                Text(Format.coordinate(latitude: point.latitude, longitude: point.longitude))
                if let elevation = point.elevation {
                    Text(Format.altitude(elevation)).font(.caption).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
        } else if let existing = photo.metadata.location {
            Text(Format.coordinate(latitude: existing.latitude, longitude: existing.longitude))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        } else {
            Text("—").foregroundStyle(.tertiary)
        }
    }
}
