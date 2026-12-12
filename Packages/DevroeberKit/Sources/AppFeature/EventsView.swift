import SwiftUI
import DesignSystem

/// Ereignisse (Design 2.5): Zustandswechsel, die die App beim Abrufen von /api/tools/health beobachtet.
/// Der Server führt kein Ereignisprotokoll; Wechsel zwischen zwei Abrufen der App fehlen daher.
struct EventsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: tokens.spacing.l) {
                PageHeader(kicker: "Ereignisse · \(model.events.count)", title: "Ereignisse",
                           subtitle: "beobachtet von der App, nicht vom Server")
                if model.events.isEmpty {
                    SurfaceCard {
                        Text("keine Daten · noch kein Zustandswechsel beobachtet")
                            .font(tokens.typography.meta)
                            .foregroundStyle(tokens.palette.textMuted)
                    }
                } else {
                    SurfaceCard(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(model.events) { event in
                                row(event)
                                Rectangle()
                                    .fill(tokens.palette.surfaceLine.opacity(0.6))
                                    .frame(height: 0.5)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, verticalSizeClass == .compact ? tokens.spacing.pageLandscape : tokens.spacing.page)
            .padding(.bottom, tokens.spacing.xxl)
        }
        .background(SchaltwerkBackground().ignoresSafeArea())
        .navigationTitle("Ereignisse")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if !model.events.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Leeren", systemImage: "trash") { model.clearEvents() }
                }
            }
        }
    }

    private func row(_ event: ToolEvent) -> some View {
        HStack(spacing: tokens.spacing.m) {
            Text(event.date.formatted(date: .omitted, time: .shortened))
                .font(tokens.typography.meta)
                .foregroundStyle(tokens.palette.textMuted)
                .monospacedDigit()
            PartTag(event.part)
            VStack(alignment: .leading, spacing: 0) {
                Text(event.toolTitle)
                    .font(tokens.typography.rowTitle)
                    .foregroundStyle(tokens.palette.text)
                Text("\(event.from) → \(event.to)" + (event.httpStatus.map { " · HTTP \($0)" } ?? ""))
                    .font(tokens.typography.meta)
                    .foregroundStyle(color(event.to))
            }
            Spacer()
        }
        .padding(.horizontal, tokens.spacing.l)
        .padding(.vertical, tokens.spacing.m)
        .accessibilityElement(children: .combine)
    }

    private func color(_ label: String) -> Color {
        switch label {
        case StatusLevel.online.label: tokens.palette.mint
        case StatusLevel.degraded.label: tokens.palette.amber
        case StatusLevel.offline.label: tokens.palette.coral
        default: tokens.palette.textMuted
        }
    }
}
