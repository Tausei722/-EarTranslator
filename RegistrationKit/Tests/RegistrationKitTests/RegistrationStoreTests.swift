import XCTest
@testable import RegistrationKit

final class FakeRegistrationAPI: RegistrationAPI, @unchecked Sendable {
    private let lock = NSLock()
    private var _registered: [Registration] = []
    private var _unregistered: [(email: String, token: String)] = []
    private var _failNext: Error?

    var registered: [Registration] { lock.withLock { _registered } }
    var unregistered: [(email: String, token: String)] { lock.withLock { _unregistered } }
    var failNext: Error? {
        get { lock.withLock { _failNext } }
        set { lock.withLock { _failNext = newValue } }
    }

    private func takeFailure() -> Error? {
        lock.withLock {
            let e = _failNext
            _failNext = nil
            return e
        }
    }

    func register(_ registration: Registration) async throws {
        if let e = takeFailure() { throw e }
        lock.withLock { _registered.append(registration) }
    }

    func unregister(email: String, deleteToken: String) async throws {
        if let e = takeFailure() { throw e }
        lock.withLock { _unregistered.append((email, deleteToken)) }
    }
}

@MainActor
final class RegistrationStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var api: FakeRegistrationAPI!
    private var store: RegistrationStore!

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: UUID().uuidString)!
        api = FakeRegistrationAPI()
        store = RegistrationStore(defaults: defaults, api: api, appVersion: "1.6")
    }

    private func makeStore(tokens: [String]) -> RegistrationStore {
        var remaining = tokens
        return RegistrationStore(defaults: defaults, api: api, appVersion: "1.6") { remaining.removeFirst() }
    }

    func testInitialStateShowsPrompt() {
        XCTAssertTrue(store.shouldShowPrompt)
    }

    func testRegisterSavesNormalizedAndUploads() async {
        await store.register(email: " A@B.JP ", source: .manual, appleUserID: nil)
        XCTAssertEqual(store.current?.email, "a@b.jp")
        XCTAssertEqual(api.registered.count, 1)
        XCTAssertFalse(store.shouldShowPrompt)
        XCTAssertFalse(defaults.bool(forKey: "registration.pendingUpload"))
    }

    func testRegisterOfflineStillRegistersAndRetriesLater() async {
        api.failNext = URLError(.notConnectedToInternet)
        await store.register(email: "a@b.jp", source: .apple, appleUserID: "u")
        XCTAssertNotNil(store.current)
        XCTAssertTrue(defaults.bool(forKey: "registration.pendingUpload"))
        XCTAssertEqual(api.registered.count, 0)

        let relaunched = RegistrationStore(defaults: defaults, api: api, appVersion: "1.6")
        XCTAssertEqual(relaunched.current?.email, "a@b.jp")
        await relaunched.retryPendingUpload()
        XCTAssertEqual(api.registered.count, 1)
        XCTAssertEqual(api.registered.first?.deleteToken, store.current?.deleteToken)
        XCTAssertFalse(defaults.bool(forKey: "registration.pendingUpload"))
    }

    func testRetryDoesNothingWhenNotPending() async {
        await store.retryPendingUpload()
        XCTAssertEqual(api.registered.count, 0)
    }

    func testSkipPersists() {
        store.skip()
        XCTAssertTrue(store.hasSkipped)
        XCTAssertFalse(RegistrationStore(defaults: defaults, api: api, appVersion: "1.6").shouldShowPrompt)
    }

    func testLogoutClearsEverythingButKeepsServer() async {
        api.failNext = URLError(.notConnectedToInternet)
        await store.register(email: "a@b.jp", source: .manual, appleUserID: nil)
        store.skip()
        store.logout()
        XCTAssertNil(store.current)
        XCTAssertFalse(store.hasSkipped)
        XCTAssertTrue(store.shouldShowPrompt)
        XCTAssertFalse(defaults.bool(forKey: "registration.pendingUpload"))
        XCTAssertNil(defaults.data(forKey: "registration.current"))
        XCTAssertEqual(api.unregistered.count, 0)
    }

    func testLogoutThenRegisterUsesNewToken() async {
        let s = makeStore(tokens: ["T1", "T2"])
        await s.register(email: "a@b.jp", source: .manual, appleUserID: nil)
        XCTAssertEqual(s.current?.deleteToken, "T1")
        s.logout()
        await s.register(email: "a@b.jp", source: .manual, appleUserID: nil)
        XCTAssertEqual(s.current?.deleteToken, "T2")
        XCTAssertEqual(api.registered.map(\.deleteToken), ["T1", "T2"])
    }

    func testDeleteAccountCallsUnregisterThenLogsOut() async throws {
        let s = makeStore(tokens: ["T1"])
        await s.register(email: "a@b.jp", source: .manual, appleUserID: nil)
        try await s.deleteAccount()
        XCTAssertEqual(api.unregistered.count, 1)
        XCTAssertEqual(api.unregistered.first?.email, "a@b.jp")
        XCTAssertEqual(api.unregistered.first?.token, "T1")
        XCTAssertNil(s.current)
        XCTAssertTrue(s.shouldShowPrompt)
    }

    func testDeleteAccountFailureKeepsState() async {
        await store.register(email: "a@b.jp", source: .manual, appleUserID: nil)
        api.failNext = URLError(.notConnectedToInternet)
        do {
            try await store.deleteAccount()
            XCTFail("expected throw")
        } catch {}
        XCTAssertNotNil(store.current)
        XCTAssertFalse(store.shouldShowPrompt)
        XCTAssertEqual(api.unregistered.count, 0)
    }
}
