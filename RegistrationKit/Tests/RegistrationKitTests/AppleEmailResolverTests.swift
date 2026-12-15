import XCTest
@testable import RegistrationKit

final class AppleEmailResolverTests: XCTestCase {
    private func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func jwt(payload: [String: Any]) -> String {
        let json = try! JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        return "e30." + base64URL(json) + ".sig"
    }

    private func jwtData(_ payload: [String: Any]) -> Data {
        Data(jwt(payload: payload).utf8)
    }

    func testResolvePrefersCredentialEmail() {
        XCTAssertEqual(AppleEmailResolver.resolve(email: "X@Y.jp", identityToken: jwtData(["email": "other@y.jp"])), "x@y.jp")
    }

    func testResolveFallsBackToIdentityToken() {
        XCTAssertEqual(AppleEmailResolver.resolve(email: nil, identityToken: jwtData(["email": "abc@privaterelay.appleid.com"])), "abc@privaterelay.appleid.com")
    }

    func testResolveReturnsNilWhenBothMissing() {
        XCTAssertNil(AppleEmailResolver.resolve(email: nil, identityToken: nil))
        XCTAssertNil(AppleEmailResolver.resolve(email: "", identityToken: jwtData(["sub": "1"])))
    }

    func testEmailClaimHandlesBase64URLWithoutPadding() {
        // "???>>>" style bytes force '-' / '_' in base64url; the "~" and "?" chars in a
        // non-email field produce them. Length is chosen so padding is required.
        let payload: [String: Any] = ["note": "???>>>~~~", "email": "u@e.jp"]
        let token = jwt(payload: payload)
        let segment = token.split(separator: ".")[1]
        XCTAssertTrue(segment.contains("-") || segment.contains("_"), String(segment))
        XCTAssertNotEqual(segment.count % 4, 0, String(segment))
        XCTAssertEqual(AppleEmailResolver.emailClaim(fromJWT: token), "u@e.jp")
    }

    func testEmailClaimRejectsGarbage() {
        XCTAssertNil(AppleEmailResolver.emailClaim(fromJWT: "not-a-jwt"))
    }
}
