import Foundation

enum AppConfig {
    static let supabaseURL = URL(string: "https://xilrpvnierjjuouduqsg.supabase.co")!
    // Public anon key (safe to ship; access is restricted by RLS / RPC).
    static let supabaseAnonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InhpbHJwdm5pZXJqanVvdWR1cXNnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzU2NDkwMTYsImV4cCI6MjA5MTIyNTAxNn0.PYzS3cvJ6ZRIxgVYzaBYa9emsNg8aw4hlhs5gyeFOoE"

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }
}
