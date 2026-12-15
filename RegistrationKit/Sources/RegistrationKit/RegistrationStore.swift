import Foundation

@MainActor
public final class RegistrationStore: ObservableObject {
    private enum Key {
        static let current = "registration.current"
        static let pendingUpload = "registration.pendingUpload"
        static let skipped = "registration.skipped"
    }

    private let defaults: UserDefaults
    private let api: RegistrationAPI
    private let appVersion: String
    private let makeToken: () -> String
    private var inFlightUpload: Task<Void, Never>?

    @Published public private(set) var current: Registration?
    @Published public private(set) var hasSkipped: Bool

    public var shouldShowPrompt: Bool { current == nil && !hasSkipped }

    public init(
        defaults: UserDefaults,
        api: RegistrationAPI,
        appVersion: String,
        makeToken: @escaping () -> String = { UUID().uuidString }
    ) {
        self.defaults = defaults
        self.api = api
        self.appVersion = appVersion
        self.makeToken = makeToken
        self.current = defaults.data(forKey: Key.current)
            .flatMap { try? JSONDecoder().decode(Registration.self, from: $0) }
        self.hasSkipped = defaults.bool(forKey: Key.skipped)
    }

    /// Saves on device first, then uploads. An upload failure leaves the registration pending for retry.
    public func register(email: String, source: Registration.Source, appleUserID: String?) async {
        let registration = Registration(
            email: EmailAddress.normalize(email),
            source: source,
            appleUserID: appleUserID,
            deleteToken: makeToken(),
            appVersion: appVersion
        )
        current = registration
        defaults.set(try? JSONEncoder().encode(registration), forKey: Key.current)
        defaults.set(true, forKey: Key.pendingUpload)
        await upload(registration)
    }

    public func skip() {
        hasSkipped = true
        defaults.set(true, forKey: Key.skipped)
    }

    public func retryPendingUpload() async {
        guard defaults.bool(forKey: Key.pendingUpload), let registration = current else { return }
        await upload(registration)
    }

    /// Clears local state only; the server record is left untouched.
    public func logout() {
        current = nil
        hasSkipped = false
        defaults.removeObject(forKey: Key.current)
        defaults.removeObject(forKey: Key.pendingUpload)
        defaults.removeObject(forKey: Key.skipped)
    }

    /// Deletes the server record, then logs out. On failure throws and keeps local state.
    /// Waits for any in-flight upload first so it cannot re-create the row after deletion.
    public func deleteAccount() async throws {
        await inFlightUpload?.value
        guard let registration = current else { return }
        try await api.unregister(email: registration.email, deleteToken: registration.deleteToken)
        // The user may have logged out / re-registered while we were waiting.
        if current == registration {
            logout()
        }
    }

    private func upload(_ registration: Registration) async {
        let previous = inFlightUpload
        let task = Task { @MainActor [weak self] in
            await previous?.value
            await self?.performUpload(registration)
        }
        inFlightUpload = task
        await task.value
    }

    private func performUpload(_ registration: Registration) async {
        do {
            try await api.register(registration)
            // Ignore the result if the user logged out or re-registered meanwhile.
            if current == registration {
                defaults.set(false, forKey: Key.pendingUpload)
            }
        } catch RegistrationAPIError.httpStatus(400) {
            // The server will never accept this registration; stop retrying.
            if current == registration {
                defaults.set(false, forKey: Key.pendingUpload)
            }
        } catch {
            // Stays pending; retried on next launch.
        }
    }
}
