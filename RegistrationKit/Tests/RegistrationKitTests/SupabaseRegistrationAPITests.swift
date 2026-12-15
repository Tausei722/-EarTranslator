import XCTest
@testable import RegistrationKit

final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (Int, Data))?
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var lastBody: Data?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        Self.lastBody = Self.readBody(request)
        do {
            guard let handler = Self.handler else { throw URLError(.unknown) }
            let (status, data) = try handler(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    override func stopLoading() {}

    static func readBody(_ request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let n = stream.read(&buffer, maxLength: buffer.count)
            if n <= 0 { break }
            data.append(buffer, count: n)
        }
        return data
    }
}

final class SupabaseRegistrationAPITests: XCTestCase {
    private var api: SupabaseRegistrationAPI!

    override func setUp() {
        super.setUp()
        StubURLProtocol.handler = { _ in (204, Data()) }
        StubURLProtocol.lastRequest = nil
        StubURLProtocol.lastBody = nil
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        api = SupabaseRegistrationAPI(
            baseURL: URL(string: "https://example.supabase.co")!,
            anonKey: "ANON",
            session: URLSession(configuration: config))
    }

    private func jsonBody() throws -> NSDictionary {
        let data = try XCTUnwrap(StubURLProtocol.lastBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    func testRegisterPostsRPC() async throws {
        try await api.register(Registration(email: "a@b.jp", source: .apple, appleUserID: "001.abc", deleteToken: "T", appVersion: "1.6"))
        let req = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(req.httpMethod, "POST")
        XCTAssertEqual(req.url?.absoluteString, "https://example.supabase.co/rest/v1/rpc/register_email")
        XCTAssertEqual(req.value(forHTTPHeaderField: "apikey"), "ANON")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer ANON")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(try jsonBody(), ["p_email": "a@b.jp", "p_source": "apple", "p_apple_user_id": "001.abc", "p_delete_token": "T", "p_app_version": "1.6", "p_platform": "ios"])
    }

    func testRegisterManualSendsNullAppleUserID() async throws {
        try await api.register(Registration(email: "a@b.jp", source: .manual, appleUserID: nil, deleteToken: "T", appVersion: "1.6"))
        let body = try jsonBody()
        XCTAssertEqual(body["p_apple_user_id"] as? NSNull, NSNull())
        XCTAssertEqual(body["p_source"] as? String, "manual")
        XCTAssertEqual(body["p_platform"] as? String, "ios")
        XCTAssertEqual(body.count, 6)
    }

    func testUnregisterPostsRPC() async throws {
        StubURLProtocol.handler = { _ in (200, Data("true".utf8)) }
        try await api.unregister(email: "a@b.jp", deleteToken: "T")
        let req = try XCTUnwrap(StubURLProtocol.lastRequest)
        XCTAssertEqual(req.httpMethod, "POST")
        XCTAssertEqual(req.url?.absoluteString, "https://example.supabase.co/rest/v1/rpc/unregister_email")
        XCTAssertEqual(req.value(forHTTPHeaderField: "apikey"), "ANON")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer ANON")
        XCTAssertEqual(try jsonBody(), ["p_email": "a@b.jp", "p_delete_token": "T"])
    }

    func testNon2xxThrows() async {
        StubURLProtocol.handler = { _ in (500, Data()) }
        do {
            try await api.register(Registration(email: "a@b.jp", source: .manual, appleUserID: nil, deleteToken: "T", appVersion: "1.6"))
            XCTFail("expected throw")
        } catch {
            XCTAssertEqual(error as? RegistrationAPIError, .httpStatus(500))
        }
        do {
            try await api.unregister(email: "a@b.jp", deleteToken: "T")
            XCTFail("expected throw")
        } catch {
            XCTAssertEqual(error as? RegistrationAPIError, .httpStatus(500))
        }
    }

    func testNetworkErrorPropagates() async {
        StubURLProtocol.handler = { _ in throw URLError(.notConnectedToInternet) }
        do {
            try await api.unregister(email: "a@b.jp", deleteToken: "T")
            XCTFail("expected throw")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet)
        }
    }
}
