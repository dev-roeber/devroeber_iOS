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
        ScrollView {
            VStack(alignment: .leading, spacing: tokens.spacing.xl) {
                VStack(alignment: .leading, spacing: tokens.spacing.s) {
                    Kicker(model.sessionExpired ? "Sitzung abgelaufen" : "Schaltwerk · \(model.environment.host)",
                           color: model.sessionExpired ? tokens.palette.amber : nil)
                    Text(model.sessionExpired ? "Neu anmelden" : "devroeber")
                        .font(tokens.typography.display)
                        .tracking(-1)
                        .foregroundStyle(tokens.palette.text)
                    Text(model.sessionExpired
                         ? "Die stille Neuanmeldung war nicht möglich. Bitte melde dich erneut an."
                         : "Alle Tools deines Servers an einem Ort.")
                        .font(tokens.typography.body)
                        .foregroundStyle(tokens.palette.textSecondary)
                }

                SurfaceCard(padding: 0) {
                    VStack(spacing: 0) {
                        TextField("Benutzername", text: $username)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focusedField, equals: .username)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .password }
                            .padding(tokens.spacing.l)
                        Rectangle().fill(tokens.palette.surfaceLine.opacity(0.6)).frame(height: 0.5)
                        SecureField("Passwort", text: $password)
                            .textContentType(.password)
                            .focused($focusedField, equals: .password)
                            .submitLabel(.go)
                            .onSubmit(submit)
                            .padding(tokens.spacing.l)
                    }
                    .font(tokens.typography.body)
                }

                if let message = errorText ?? model.lastError {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(tokens.typography.caption)
                        .foregroundStyle(tokens.palette.coral)
                }

                Text("Das Passwort liegt nur im Schlüsselbund dieses iPhones und dient der automatischen Neuanmeldung nach dem 30-Minuten-Timeout.")
                    .font(tokens.typography.meta)
                    .foregroundStyle(tokens.palette.textMuted)
            }
            .padding(tokens.spacing.page)
            .padding(.top, tokens.spacing.xxl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(SchaltwerkBackground().ignoresSafeArea())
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
