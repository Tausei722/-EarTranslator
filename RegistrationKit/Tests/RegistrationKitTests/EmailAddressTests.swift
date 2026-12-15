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

    func testRejectsDangerousLeadingCharacters() {
        for s in ["=a@b.jp", "+a@b.jp", "-a@b.jp", "@a@b.jp"] {
            XCTAssertFalse(EmailAddress.isValid(s), s)
        }
    }

    func testRejectsEmptyDomainLabelAtEdges() {
        for s in ["a@.jp", "a@b.", "a@."] {
            XCTAssertFalse(EmailAddress.isValid(s), s)
        }
    }

    func testRejectsControlCharacters() {
        XCTAssertFalse(EmailAddress.isValid("a\u{0007}b@c.jp"))
        XCTAssertFalse(EmailAddress.isValid("a@b\u{0000}.jp"))
    }

    func testLengthCountedInUnicodeScalars() {
        let tail = "@b.jp"
        XCTAssertTrue(EmailAddress.isValid(String(repeating: "a", count: 254 - tail.count) + tail))
        XCTAssertFalse(EmailAddress.isValid(String(repeating: "a", count: 255 - tail.count) + tail))
        // Combining sequence: 1 Character but 2 scalars.
        let combining = "e\u{0301}"
        XCTAssertFalse(EmailAddress.isValid(String(repeating: combining, count: (254 - tail.count) / 2 + 1) + tail))
    }

    func testAcceptsInnerDots() {
        XCTAssertTrue(EmailAddress.isValid("a@b..jp"))
        XCTAssertTrue(EmailAddress.isValid("a.b@c.d.jp"))
    }
}
