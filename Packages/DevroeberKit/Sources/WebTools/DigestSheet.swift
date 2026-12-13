import SwiftUI
import AppleIntelligence
import DesignSystem

/// Diktat-Auswertung auf dem Gerät: Titel, Zusammenfassung, Aufgaben.
public struct DigestSheet: View {
    let text: String

    public init(text: String) { self.text = text }
    @Environment(\.designTokens) private var tokens
    @Environment(\.dismiss) private var dismiss
    @State private var digest: TranscriptDigest?
    @State private var errorText: String?

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: tokens.spacing.l) {
                    Kicker("Apple Intelligence · auf dem Gerät")
                    content
                }
                .padding(tokens.spacing.page)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(SchaltwerkBackground().ignoresSafeArea())
            .navigationTitle("Zusammenfassung")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig", systemImage: "xmark") { dismiss() }
                }
                if let digest {
                    ToolbarItem(placement: .bottomBar) {
                        ShareLink(item: shareText(digest))
                    }
                }
            }
            .task { await run() }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var content: some View {
        let availability = OnDeviceAssistant.availability
        if !availability.isAvailable {
            message(availability.explanation)
        } else if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            message("Kein Text gefunden. Markiere das Transkript in Diktat oder öffne es, dann erneut tippen.")
        } else if let errorText {
            message(errorText)
        } else if let digest {
            Text(digest.title)
                .font(tokens.typography.pageTitle)
                .foregroundStyle(tokens.palette.text)
            SurfaceCard {
                Text(digest.summary)
                    .font(tokens.typography.body)
                    .foregroundStyle(tokens.palette.textSecondary)
                    .textSelection(.enabled)
            }
            if !digest.tasks.isEmpty {
                Kicker("Aufgaben · \(digest.tasks.count)")
                SurfaceCard {
                    VStack(alignment: .leading, spacing: tokens.spacing.s) {
                        ForEach(digest.tasks, id: \.self) { task in
                            Label(task, systemImage: "circle")
                                .font(tokens.typography.body)
                                .foregroundStyle(tokens.palette.text)
                        }
                    }
                }
            }
        } else {
            HStack(spacing: tokens.spacing.s) {
                ProgressView()
                Text("Wird auf dem iPhone ausgewertet …")
                    .font(tokens.typography.caption)
                    .foregroundStyle(tokens.palette.textSecondary)
            }
        }
    }

    private func message(_ text: String) -> some View {
        SurfaceCard {
            Text(text)
                .font(tokens.typography.body)
                .foregroundStyle(tokens.palette.textSecondary)
        }
    }

    private func run() async {
        guard OnDeviceAssistant.availability.isAvailable, digest == nil,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        do {
            digest = try await OnDeviceAssistant.digest(text)
        } catch {
            errorText = "Auswertung fehlgeschlagen: \(error.localizedDescription)"
        }
    }

    private func shareText(_ digest: TranscriptDigest) -> String {
        var lines = [digest.title, "", digest.summary]
        if !digest.tasks.isEmpty {
            lines.append("")
            lines.append(contentsOf: digest.tasks.map { "– \($0)" })
        }
        return lines.joined(separator: "\n")
    }
}
