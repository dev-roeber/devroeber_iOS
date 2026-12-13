#if canImport(SwiftUI) && os(iOS)
import SwiftUI
import MapKit
import DesignSystem

struct MapDetail: Identifiable {
    let id = UUID()
    let title: String
    let track: DawarichTrack
}

private extension DawarichAPI.Point {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct TrackMap: View {
    let track: DawarichTrack
    var expand: (() -> Void)? = nil
    @Environment(\.designTokens) private var tokens
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position, interactionModes: [.pan, .zoom]) {
            ForEach(track.lines.indices, id: \.self) { index in
                MapPolyline(coordinates: track.lines[index].map(\.coordinate))
                    .stroke(tokens.palette.cyan, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
            if let first = track.points.first, track.points.count > 1 {
                Marker("Start", coordinate: first.coordinate).tint(tokens.palette.gold)
            }
            if let last = track.points.last {
                Annotation("Zuletzt", coordinate: last.coordinate) {
                    Circle().fill(tokens.palette.signalRed).frame(width: 14, height: 14)
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
        .colorScheme(.dark)
        .overlay(alignment: .topTrailing) {
            VStack {
                if let expand {
                    Button("Vollbild", systemImage: "arrow.up.left.and.arrow.down.right", action: expand)
                }
                Button("Gesamte Spur", systemImage: "map") { position = .automatic }
                if let last = track.points.last {
                    Button("Letzten Punkt zentrieren", systemImage: "scope") {
                        position = .region(MKCoordinateRegion(center: last.coordinate,
                                                            latitudinalMeters: 500, longitudinalMeters: 500))
                    }
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderedProminent)
            .tint(.black.opacity(0.75))
            .padding(8)
        }
    }
}
#endif
