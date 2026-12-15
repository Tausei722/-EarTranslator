import Foundation

public enum EmailAddress {
    public static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Must stay in sync with the `translator_emails_email_shape` CHECK in supabase/translator_emails.sql.
    public static func isValid(_ raw: String) -> Bool {
        let s = normalize(raw)
        let scalars = s.unicodeScalars
        guard scalars.count <= 254, let first = scalars.first else { return false }
        guard !"=+-@".unicodeScalars.contains(first) else { return false }
        guard !scalars.contains(where: { $0.properties.isWhitespace || $0.properties.generalCategory == .control }) else {
            return false
        }
        let parts = s.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty else { return false }
        // Domain needs a "." with at least one character before and after it.
        let domain = Array(parts[1].unicodeScalars)
        guard domain.count >= 3 else { return false }
        return domain.indices.dropFirst().dropLast().contains { domain[$0] == "." }
    }
}
