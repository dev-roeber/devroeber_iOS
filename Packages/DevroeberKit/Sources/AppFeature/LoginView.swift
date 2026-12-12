import SwiftUI
import Core
import DesignSystem

struct LoginView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.designTokens) private var tokens
    @State private var username = ""
    @State private var password = ""
    @State private var isWorking = false
    @State private var errorText: String?
    @FocusState private var focusedField: Field?

    private enum Field { case username, password }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: tokens.spacing.s) {
                        ToolIcon("square.stack.3d.up", size: 52)
                        Text("devroeber")
                            .font(.largeTitle.weight(.bold))
                        Text("Alle Tools deines Servers an einem Ort.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, tokens.spacing.s)
                }
                .listRowBackground(Color.clear)

                Section("Zugang") {
                    TextField("Benutzername", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .username)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .password }
                    SecureField("Passwort", text: $password)
                        .textContentType(.password)
                        .focused($focusedField, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(submit)
                }

                Section {
                    LabeledContent("Server", value: model.environment.host)
                } footer: {
                    Text("Das Passwort liegt nur im Schlüsselbund dieses iPhones und dient der automatischen Neuanmeldung nach dem 30-Minuten-Timeout.")
                }

                if let message = errorText ?? model.lastError {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(tokens.palette.offline)
                    }
                }
            }
            .navigationTitle("Anmelden")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: tokens.spacing.s) {
                    Button(action: submit) {
                        Group {
                            if isWorking {
                                ProgressView()
                            } else {
                                Text("Anmelden")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(!canSubmit)

                    Button {
                    } label: {
                        Label("Mit Passkey anmelden (ab v0.2)", systemImage: "person.badge.key")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                    .disabled(true)
                }
                .padding(.horizontal, tokens.spacing.l)
                .padding(.bottom, tokens.spacing.s)
            }
            .onAppear { focusedField = .username }
        }
    }

    private var canSubmit: Bool {
        !isWorking && !username.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty
    }

    private func submit() {
        guard canSubmit else { return }
        isWorking = true
        errorText = nil
        Task {
            defer { isWorking = false }
            do {
                try await model.login(username: username.trimmingCharacters(in: .whitespaces), password: password)
                password = ""
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}
