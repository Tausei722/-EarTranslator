import Foundation

enum AppConfig {
    static let supabaseURL = URL(string: "https://xilrpvnierjjuouduqsg.supabase.co")!
    // Supabase publishable key (designed to ship in apps; access is restricted by RLS / RPC).
    // Never put the secret key (sb_secret_...) here.
    static let supabasePublishableKey = "sb_publishable_B_nUqfHGdH-GMAVQomcTuQ_dzYTPq1S"

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }
}
