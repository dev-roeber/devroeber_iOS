import SwiftUI

/// Heatmap-Streifen: ein Feld = 30 min, 48 Felder = 24 h. `nil` = keine Daten (gestrichelt).
public struct HeatmapStrip: View {
    @Environment(\.designTokens) private var tokens
    let values: [Double?]

    /// - Parameter values: Werte 0…1 je Feld; `nil` für fehlende Messwerte.
    public init(values: [Double?]) {
        self.values = values
    }

    /// Ohne Daten: 48 leere Felder.
    public static var noData: HeatmapStrip { HeatmapStrip(values: Array(repeating: nil, count: 48)) }

    public var body: some View {
        GeometryReader { proxy in
            let count = max(values.count, 1)
            let gap: CGFloat = 1.5
            let width = (proxy.size.width - gap * CGFloat(count - 1)) / CGFloat(count)
            HStack(spacing: gap) {
                ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                    cell(value)
                        .frame(width: max(width, 1))
                }
            }
        }
        .frame(height: 14)
        .accessibilityElement()
        .accessibilityLabel(values.allSatisfy { $0 == nil } ? "Keine Messdaten" : "Verlauf der letzten 24 Stunden")
    }

    @ViewBuilder
    private func cell(_ value: Double?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 2, style: .continuous)
        if let value {
            let scale = tokens.palette.heatmap
            let index = min(scale.count - 1, max(0, Int((value * Double(scale.count - 1)).rounded())))
            shape.fill(scale[index])
        } else {
            shape
                .strokeBorder(tokens.palette.amber.opacity(0.35), style: StrokeStyle(lineWidth: 0.6, dash: [2, 1.5]))
        }
    }
}
