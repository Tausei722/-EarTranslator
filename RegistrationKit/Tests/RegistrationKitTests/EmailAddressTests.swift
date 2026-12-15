import XCTest
@testable import RegistrationKit

final class EmailAddressTests: XCTestCase {
    func testNormalize() {
        XCTAssertEqual(EmailAddress.normalize("  Taro@Example.COM \n"), "taro@example.com")
    }

    func testValid() {
        XCTAssertTrue(EmailAddress.isValid("a@b.jp"))
        XCTAssertTrue(EmailAddress.isValid(" A@B.JP "))
    }

    func testInvalid() {
        for s in ["", "abc", "a@", "@b.jp", "a@b", "a b@c.jp", String(repeating: "a", count: 250) + "@b.jp"] {
            XCTAssertFalse(EmailAddress.isValid(s), s)
        }
    }
}
