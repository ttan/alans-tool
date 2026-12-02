import MapKit
import SwiftUI

/// Map of the GPX tracks and of where each photo is (or will be) placed.
struct PhotoMapView: View {
    @Environment(AppModel.self) private var model
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position, selection: Binding(
            get: { model.selection.count == 1 ? model.selection.first : nil },
            set: { model.selection = $0.map { [$0] } ?? [] }
        )) {
            ForEach(model.trackLines) { line in
                MapPolyline(coordinates: line.coordinates)
                    .stroke(Theme.track, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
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
            // Shape as well as colour tells new and existing positions apart (green/orange alone fails colour blindness).
            let isNew = photo.newPoint != nil
            return PhotoPin(id: photo.id,
                            title: photo.name,
                            coordinate: coordinate,
                            symbol: isNew ? Self.newSymbol : Self.existingSymbol,
                            tint: isNew ? .green : .orange)
        }
    }

    /// The new position when the photo matches the track, otherwise the position already in the photo.
    static let newSymbol = "checkmark"
    static let existingSymbol = "location.fill"

    static func coordinate(of photo: PhotoItem) -> CLLocationCoordinate2D? {
        if let point = photo.newPoint {
            return CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
        }
        if let existing = photo.metadata.location {
            return CLLocationCoordinate2D(latitude: existing.latitude, longitude: existing.longitude)
        }
        return nil
    }

    @ViewBuilder
    private var legend: some View {
        let hasNew = model.photos.contains { $0.newPoint != nil }
        let hasExisting = model.photos.contains { $0.newPoint == nil && $0.hasLocation }
        if hasNew || hasExisting || !model.trackLines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                if !model.trackLines.isEmpty {
                    legendRow(color: Theme.track, text: "GPX track", symbol: nil)
                }
                if hasNew {
                    legendRow(color: .green, text: "New location", symbol: Self.newSymbol)
                }
                if hasExisting {
                    legendRow(color: .orange, text: "Location already in photo", symbol: Self.existingSymbol)
                }
            }
            .font(.caption)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .glassSurface(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(12)
        }
    }

    /// A legend key drawn like the map: a line for the track, a coloured badge with the marker's glyph for photos.
    private func legendRow(color: Color, text: String, symbol: String?) -> some View {
        HStack(spacing: 6) {
            Group {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 15, height: 15)
                        .background(color, in: Circle())
                } else {
                    Capsule().fill(color).frame(width: 15, height: 3)
                }
            }
            .frame(width: 15)
            .accessibilityHidden(true)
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
