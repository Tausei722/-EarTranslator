import SwiftUI
import RegistrationKit

struct AccountSection: View {
    @EnvironmentObject var store: RegistrationStore
    @Environment(\.dismiss) private var dismiss

    @State private var showRegistration = false
    @State private var showDeleteConfirm = false
    @State private var showDeleteFailure = false
    @State private var isDeleting = false

    var body: some View {
        Section {
            if let registration = store.current {
                LabeledContent(
                    registration.source == .apple ? "Appleで登録" : "メールで登録",
                    value: registration.email
                )

                Button("ログアウト") {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        store.logout()
                    }
                }
                .disabled(isDeleting)

                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    HStack {
                        Text("アカウントを削除")
                        if isDeleting {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isDeleting)
            } else {
                Button("メールアドレスを登録") {
                    showRegistration = true
                }
            }
        } header: {
            Text("アカウント")
        } footer: {
            if store.current?.source == .apple {
                Text("Apple との連携は iPhone の 設定 > [ユーザ名] > サインインとセキュリティ > Apple でサインイン から解除できます")
            }
        }
        .sheet(isPresented: $showRegistration) {
            RegistrationView(onFinished: { showRegistration = false })
                .environmentObject(store)
        }
        .onChange(of: store.current) { _, newValue in
            if newValue != nil { showRegistration = false }
        }
        .confirmationDialog(
            "登録したメールアドレスを削除します。元に戻せません",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("削除", role: .destructive) {
                Task { await delete() }
            }
            Button("キャンセル", role: .cancel) {}
        }
        .alert(
            "削除できませんでした。通信状況を確認してもう一度お試しください",
            isPresented: $showDeleteFailure
        ) {
            Button("OK", role: .cancel) {}
        }
    }

    private func delete() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await store.deleteAccount()
        } catch {
            showDeleteFailure = true
        }
    }
}
