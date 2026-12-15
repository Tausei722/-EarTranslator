import Foundation

public protocol RegistrationAPI: Sendable {
    func register(_ registration: Registration) async throws
    func unregister(email: String, deleteToken: String) async throws
}

public enum RegistrationAPIError: Error, Equatable {
    case httpStatus(Int)
}

public struct SupabaseRegistrationAPI: RegistrationAPI {
    private let baseURL: URL
    private let anonKey: String
    private let session: URLSession

    public init(baseURL: URL, anonKey: String, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.anonKey = anonKey
        self.session = session
    }

    public func register(_ registration: Registration) async throws {
        let body: [String: Any] = [
            "p_email": registration.email,
            "p_source": registration.source.rawValue,
            "p_apple_user_id": registration.appleUserID.map { $0 as Any } ?? NSNull(),
            "p_delete_token": registration.deleteToken,
            "p_app_version": registration.appVersion,
            "p_platform": "ios",
        ]
        try await call("register_email", body: body)
    }

    /// The RPC's boolean result is ignored: no matching row (already deleted,
    /// or token overwritten by another device) is treated as success.
    public func unregister(email: String, deleteToken: String) async throws {
        try await call("unregister_email", body: ["p_email": email, "p_delete_token": deleteToken])
    }

    private func call(_ function: String, body: [String: Any]) async throws {
        let url = baseURL.appendingPathComponent("rest/v1/rpc/\(function)")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (_, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw RegistrationAPIError.httpStatus(http.statusCode)
        }
    }
}
