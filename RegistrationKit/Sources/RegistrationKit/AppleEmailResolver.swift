import Foundation

public enum AppleEmailResolver {
    /// Returns the normalized email from the credential, falling back to the identity token's `email` claim.
    public static func resolve(email: String?, identityToken: Data?) -> String? {
        var candidates: [String] = []
        if let email, !email.isEmpty { candidates.append(email) }
        if let identityToken,
           let jwt = String(data: identityToken, encoding: .utf8),
           let claim = emailClaim(fromJWT: jwt) {
            candidates.append(claim)
        }
        for candidate in candidates {
            let normalized = EmailAddress.normalize(candidate)
            if EmailAddress.isValid(normalized) { return normalized }
        }
        return nil
    }

    static func emailClaim(fromJWT jwt: String) -> String? {
        let segments = jwt.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count >= 2 else { return nil }
        var b64 = segments[1]
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return obj["email"] as? String
    }
}
