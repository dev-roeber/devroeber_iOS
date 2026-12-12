import SwiftUI
import Core
import AppleServices

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmLogout = false
    @State private var serviceChecks: [AppleServices.CheckResult] = []
    @State private var isChecking = false

    var body: some View {
        NavigationStack {
            Form {
                if let user = model.user {
                    Section("Konto") {
                        LabeledContent("Benutzer", value: user.username)
                        LabeledContent("Rolle", value: user.isAdmin ? "Admin" : "Nutzer")
                    }
                }
                Section("Server") {
                    LabeledContent("Adresse", value: model.environment.host)
                    LabeledContent("Tools", value: "\(model.tools.count)")
                }
                Section {
                    LabeledContent("Passkey", value: "ab v0.2")
                    LabeledContent("Geräte-Token", value: "ab v0.3")
                } header: {
                    Text("Anmeldung")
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
                Section("App") {
                    LabeledContent("Version", value: Self.version)
                }
                Section {
                    Button("Abmelden", role: .destructive) { confirmLogout = true }
                }
            }
            .navigationTitle("Einstellungen")
            .confirmationDialog("Abmelden und gespeichertes Passwort löschen?", isPresented: $confirmLogout,
                                titleVisibility: .visible) {
                Button("Abmelden", role: .destructive) {
                    Task { await model.logout() }
                }
            }
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
