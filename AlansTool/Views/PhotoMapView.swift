import MapKit
import SwiftUI

/// Map of the GPX tracks and of where each photo is (or will be) placed.
struct PhotoMapView: View {
    @Environment(AppModel.self) private var model
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        @Bindable var model = model
        Map(position: $position, selection: $model.selection) {
            ForEach(model.trackLines) { line in
                MapPolyline(coordinates: line.coordinates)
                    .stroke(.blue.opacity(0.85), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
            ForEach(pins) { pin in
                Marker(pin.title, systemImage: pin.symbol, coordinate: pin.coordinate)
                    .tint(pin.tint)
                    .tag(pin.id)
            }
        }
        .mapStyle(.standard(elevation: .realistic))
        .mapControls {
            MapZoomStepper()
            MapCompass()
            MapScaleView()
        }
        .overlay(alignment: .bottomLeading) {
            legend
        }
        .overlay {
            if model.trackLines.isEmpty && pins.isEmpty {
                ContentUnavailableView("Nothing to Show Yet",
                                       systemImage: "map",
                                       description: Text("Photo locations and GPX tracks appear here."))
                    .background(.ultraThinMaterial)
            }
        }
        .onChange(of: model.mapContentRevision) {
            withAnimation { position = .automatic }
        }
        .onChange(of: model.selection) {
            guard let photo = model.selectedPhoto, let coordinate = Self.coordinate(of: photo) else { return }
            withAnimation {
                position = .camera(MapCamera(centerCoordinate: coordinate, distance: 2500))
            }
        }
    }

    private var pins: [PhotoPin] {
        model.photos.compactMap { photo in
            guard let coordinate = Self.coordinate(of: photo) else { return nil }
            let isNew = photo.outcome.point != nil
            return PhotoPin(id: photo.id,
                            title: photo.name,
                            coordinate: coordinate,
                            symbol: "camera.fill",
                            tint: isNew ? .green : .orange)
        }
    }

    /// The new position when the photo matches the track, otherwise the position already in the photo.
    static func coordinate(of photo: PhotoItem) -> CLLocationCoordinate2D? {
        if let point = photo.outcome.point {
            return CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
        }
        if let existing = photo.metadata.location {
            return CLLocationCoordinate2D(latitude: existing.latitude, longitude: existing.longitude)
        }
        return nil
    }

    @ViewBuilder
    private var legend: some View {
        let hasNew = model.photos.contains { $0.outcome.point != nil }
        let hasExisting = model.photos.contains { $0.outcome.point == nil && $0.hasLocation }
        if hasNew || hasExisting || !model.trackLines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                if !model.trackLines.isEmpty {
                    legendRow(color: .blue, text: "GPX track", isLine: true)
                }
                if hasNew {
                    legendRow(color: .green, text: "New location", isLine: false)
                }
                if hasExisting {
                    legendRow(color: .orange, text: "Location already in photo", isLine: false)
                }
            }
            .font(.caption)
            .padding(8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(10)
        }
    }

    private func legendRow(color: Color, text: String, isLine: Bool) -> some View {
        HStack(spacing: 6) {
            if isLine {
                Capsule().fill(color).frame(width: 14, height: 3)
            } else {
                Circle().fill(color).frame(width: 9, height: 9)
            }
            Text(text)
        }
    }
}

private struct PhotoPin: Identifiable {
    let id: URL
    let title: String
    let coordinate: CLLocationCoordinate2D
    let symbol: String
    let tint: Color
}
