#if canImport(SwiftUI) && os(iOS)
import SwiftUI
import MapKit
import DesignSystem

struct MapDetail: Identifiable {
    let id = UUID()
    let title: String
    let snapshot: DawarichTrack?
}

private extension DawarichAPI.Point {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct Layers {
    var raw = false
    var satellite = false
    var accuracy = true
    var stops = true
    var line = true
}

struct TrackMap: View {
    let track: DawarichTrack
    @Binding var layers: Layers
    var expand: (() -> Void)? = nil
    @Environment(\.designTokens) private var tokens
    @State private var position: MapCameraPosition = .automatic

    private var lines: [[DawarichAPI.Point]] { layers.raw ? track.lines : track.filtered.lines }

    var body: some View {
        Map(position: $position, interactionModes: [.pan, .zoom]) {
            if layers.line {
                ForEach(lines.indices, id: \.self) { index in
                    MapPolyline(coordinates: lines[index].map(\.coordinate))
                        .stroke(tokens.palette.cyan, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
            }
            if layers.stops && !layers.raw {
                ForEach(Array(track.filtered.stops.suffix(100)), id: \.center.id) { stop in
                    MapCircle(center: stop.center.coordinate, radius: stop.radius)
                        .foregroundStyle(tokens.palette.gold.opacity(0.24))
                        .stroke(tokens.palette.gold, lineWidth: 1)
                }
            }
            if let last = track.points.last {
                if let first = track.points.first, DawarichAPI.haversineKm(first, last) > 0.05 {
                    Marker("Start", coordinate: first.coordinate).tint(tokens.palette.gold)
                }
                if layers.accuracy, let meters = last.accuracy, meters.isFinite, meters > 0 {
                    MapCircle(center: last.coordinate, radius: meters)
                        .foregroundStyle(tokens.palette.cyan.opacity(0.2))
                        .stroke(tokens.palette.cyan, lineWidth: 1)
                }
                Annotation("Zuletzt", coordinate: last.coordinate) {
                    Circle().fill(tokens.palette.signalRed).frame(width: 14, height: 14)
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                }
            }
        }
        .mapStyle(layers.satellite ? MapStyle.hybrid(elevation: .flat) : MapStyle.standard(elevation: .flat, pointsOfInterest: .excludingAll))
        .colorScheme(.dark)
        .overlay(alignment: .topTrailing) { GlassEffectContainer(spacing: 4) { controls } }
    }

    private var controls: some View {
        VStack {
            if let expand {
                Button("Vollbild", systemImage: "arrow.up.left.and.arrow.down.right", action: expand)
            }
            Menu {
                Toggle("Satellit mit Beschriftung", isOn: $layers.satellite)
                Toggle("Strecke", isOn: $layers.line)
                Toggle("Rohspur", isOn: $layers.raw)
                Toggle("Ruhebereiche (letzte 100)", isOn: $layers.stops).disabled(layers.raw)
                Toggle("GPS-Genauigkeit", isOn: $layers.accuracy)
            } label: { Label("Kartenebenen", systemImage: "square.3.layers.3d") }
            Button("Gesamte Spur", systemImage: "map") { position = .automatic }
            if let last = track.points.last {
                Button("Letzten Punkt zentrieren", systemImage: "scope") {
                    position = .region(MKCoordinateRegion(center: last.coordinate,
                                                        latitudinalMeters: 500, longitudinalMeters: 500))
                }
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.glass)
        .controlSize(.large)
        .padding(8)
    }
}
#endif
