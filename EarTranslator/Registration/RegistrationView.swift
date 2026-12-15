import SwiftUI
import AuthenticationServices
import RegistrationKit

struct RegistrationView: View {
    @EnvironmentObject var store: RegistrationStore
    @Environment(\.colorScheme) private var colorScheme
    var onFinished: () -> Void = {}

    @State private var showEmailField = false
    @State private var email = ""
    @State private var message: String?
    @State private var isRegistering = false
    @FocusState private var emailFocused: Bool

    private let guidance = "メールアドレスを取得できませんでした。入力して登録してください"

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            VStack(spacing: 12) {
                Image(systemName: "envelope.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.tint)
                Text("最新情報をお届けします")
                    .font(.title2.weight(.semibold))
            }

            VStack(spacing: 16) {
                SignInWithAppleButton(.signUp, onRequest: { request in
                    request.requestedScopes = [.email]
                }, onCompletion: handleApple)
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(width: 280, height: 50)

                if showEmailField {
                    TextField("メールアドレス", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($emailFocused)
                        .submitLabel(.done)
                        .onSubmit(submitEmail)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 280)

                    Button("同意して登録", action: submitEmail)
                        .buttonStyle(.borderedProminent)
                        .disabled(!EmailAddress.isValid(email) || isRegistering)
                } else {
                    Button("メールアドレスで登録 ›") {
                        withAnimation { showEmailField = true }
                        emailFocused = true
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .disabled(isRegistering)
                }

                if let message {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .frame(width: 280)
                }
            }

            Text("登録するとお知らせ（広告・宣伝を含む）メールの受け取りに同意したものとみなします")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: 280)

            Spacer()

            Button("スキップ") {
                store.skip()
                onFinished()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .disabled(isRegistering)
        }
        .padding()
        .disabled(isRegistering)
    }

    private func showGuidance() {
        message = guidance
        withAnimation { showEmailField = true }
    }

    private func handleApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            showGuidance()
        case .success(let auth):
            guard let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                  let resolved = AppleEmailResolver.resolve(
                    email: credential.email, identityToken: credential.identityToken)
            else {
                showGuidance()
                return
            }
            register(email: resolved, source: .apple, appleUserID: credential.user)
        }
    }

    private func submitEmail() {
        guard EmailAddress.isValid(email), !isRegistering else { return }
        register(email: email, source: .manual, appleUserID: nil)
    }

    private func register(email: String, source: Registration.Source, appleUserID: String?) {
        isRegistering = true
        message = nil
        Task {
            await store.register(email: email, source: source, appleUserID: appleUserID)
            isRegistering = false
            onFinished()
        }
    }
}
