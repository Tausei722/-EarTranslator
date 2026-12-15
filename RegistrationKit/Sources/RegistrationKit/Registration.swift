import Foundation

public struct Registration: Codable, Equatable, Sendable {
    public enum Source: String, Codable, Sendable {
        case apple
        case manual
    }

    public let email: String
    public let source: Source
    public let appleUserID: String?
    public let deleteToken: String
    public let appVersion: String

    public init(email: String, source: Source, appleUserID: String?, deleteToken: String, appVersion: String) {
        self.email = email
        self.source = source
        self.appleUserID = appleUserID
        self.deleteToken = deleteToken
        self.appVersion = appVersion
    }
}
