import SwiftUI
import Core
import AppleServices
import DesignSystem

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens
    @Environment(\.dismiss) private var dismiss
    @State private var confirmLogout = false
    @State private var serviceChecks: [AppleServices.CheckResult] = []
    @State private var isChecking = false
    @State private var confirmClearTelemetry = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        NavigationStack {
            Form {
                if let user = model.user {
                    Section {
                        HStack(spacing: tokens.spacing.l) {
                            Text(String(user.username.prefix(1)).uppercased())
                                .font(tokens.typography.pageTitle)
                                .foregroundStyle(tokens.palette.onPrimary)
                                .frame(width: 56, height: 56)
                                .background(tokens.palette.cyan, in: Circle())
                            VStack(alignment: .leading, spacing: tokens.spacing.xxs) {
                                Kicker(user.isAdmin ? "Admin" : "Nutzer")
                                Text(user.username)
                                    .font(tokens.typography.cardTitle)
                                    .foregroundStyle(tokens.palette.text)
                                Text(model.environment.host)
                                    .font(tokens.typography.meta)
                                    .foregroundStyle(tokens.palette.textMuted)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                Section("Verbindung") {
                    LabeledContent("Server", value: model.environment.host)
                    LabeledContent("Tools", value: "\(model.tools.count)")
                    LabeledContent("Tailnet", value: tailnetText)
                }
                Section {
                    LabeledContent("Animationen", value: reduceMotion ? "reduziert (System)" : "wie System")
                    LabeledContent("Transparenz", value: reduceTransparency ? "reduziert (System)" : "wie System")
                } header: {
                    Text("Darstellung")
                } footer: {
                    Text("Folgt den Bedienungshilfen von iOS (Bewegung reduzieren, Transparenz reduzieren); eine eigene Einstellung gibt es nicht.")
                }
                Section {
                    LabeledContent("Mitteilungen", value: "ab v0.3 (Geräte-Token)")
                } header: {
                    Text("Mitteilungen")
                } footer: {
                    Text("Job fertig, Dienst ausgefallen und Briefing brauchen Push vom Server; das kommt mit dem Geräte-Token.")
                }
                Section {
                    LabeledContent("Sitzung", value: "Cookie, 30 min ohne Aktivität")
                    LabeledContent("Passkey", value: "ab v0.2")
                    LabeledContent("Geräte-Token", value: "ab v0.3")
                } header: {
                    Text("Passkeys & Sitzung")
                } footer: {
                    Text("Bis dahin meldet sich die App mit dem Passwort aus dem Schlüsselbund still neu an.")
                }
                Section {
                    ForEach(serviceChecks) { check in
                        LabeledContent {
                            Text(check.detail).font(.caption).multilineTextAlignment(.trailing)
                        } label: {
                            Label(check.title, systemImage: check.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(check.ok ? .green : .orange)
                        }
                    }
                    Button(isChecking ? "Prüfe …" : "WeatherKit und CloudKit prüfen") {
                        isChecking = true
                        Task {
                            serviceChecks = await AppleServices.checkAll()
                            isChecking = false
                        }
                    }
                    .disabled(isChecking)
                } header: {
                    Text("Apple-Dienste")
                } footer: {
                    Text("Apple Karten braucht keine Einrichtung.")
                }
                Section {
                    LabeledContent("Version", value: Self.version)
                    Button("Lokale Messwerte löschen", role: .destructive) { confirmClearTelemetry = true }
                } header: {
                    Text("App")
                } footer: {
                    Text("Die Telemetrie der Tool-Seiten misst die App selbst und speichert sie nur auf diesem Gerät.")
                }
                Section {
                    Button("Abmelden", role: .destructive) { confirmLogout = true }
                }
            }
            .scrollContentBackground(.hidden)
            .background(SchaltwerkBackground().ignoresSafeArea())
            .navigationTitle("Profil")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fertig", systemImage: "xmark") { dismiss() }
                }
            }
            .confirmationDialog("Lokale Messwerte löschen?", isPresented: $confirmClearTelemetry, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) { model.telemetry.clear() }
            }
            .confirmationDialog("Abmelden und gespeichertes Passwort löschen?", isPresented: $confirmLogout,
                                titleVisibility: .visible) {
                Button("Abmelden", role: .destructive) {
                    Task { await model.logout() }
                }
            }
        }
    }

    private var tailnetText: String {
        switch model.tailnetReachable {
        case true?: "verbunden"
        case false?: "getrennt"
        case nil: "nicht geprüft"
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
