import SwiftUI
import RegistrationKit

@main
struct EarTranslatorApp: App {
    @StateObject private var store = RegistrationStore(
        defaults: .standard,
        api: SupabaseRegistrationAPI(
            baseURL: AppConfig.supabaseURL,
            anonKey: AppConfig.supabasePublishableKey
        ),
        appVersion: AppConfig.appVersion
    )

    var body: some Scene {
        WindowGroup {
            Group {
                if store.shouldShowPrompt {
                    RegistrationView()
                } else {
                    ContentView()
                }
            }
            .environmentObject(store)
            .task { await store.retryPendingUpload() }
        }
    }
}
