// Whether this device is paired with the backend, and the pairing / sign-out actions.
import Foundation
import Observation

/// The backend calls SessionModel needs (APIClient in the app, a fake in tests).
protocol SessionAPI: Sendable {
    func pair(code: String, deviceName: String) async throws -> PairResponse
    func logout() async throws
}

extension APIClient: SessionAPI {}

@MainActor
@Observable
final class SessionModel {
    enum State: Equatable {
        case unpaired
        case paired
    }

    private(set) var state: State
    private(set) var errorMessage: String?
    private(set) var isPairing = false

    private let api: any SessionAPI
    private let tokenStore: KeychainStore

    /// Starts paired if a session token is already in the Keychain.
    init(api: any SessionAPI, tokenStore: KeychainStore) {
        self.api = api
        self.tokenStore = tokenStore
        state = tokenStore.load() == nil ? .unpaired : .paired
    }

    /// Exchanges a one-time pairing code for a session and stores its token in the Keychain.
    func pair(code: String, deviceName: String) async {
        isPairing = true
        errorMessage = nil
        defer { isPairing = false }
        do {
            let response = try await api.pair(code: code, deviceName: deviceName)
            try tokenStore.save(response.sessionToken)
            state = .paired
        } catch let error as APIError {
            errorMessage = error.userMessage
        } catch is KeychainStore.KeychainError {
            errorMessage = "Couldn't store the session securely on this device."
        } catch {
            errorMessage = "Pairing failed. Please try again."
        }
    }

    /// Revokes the session on the backend if it can be reached, and always forgets it locally.
    func signOut() async {
        do {
            try await api.logout()
        } catch {
            // Best effort: an unreachable backend must not keep the user signed in on this device.
        }
        tokenStore.delete()
        errorMessage = nil
        state = .unpaired
    }

    /// Called by every screen when an API call fails. Only a real 401 ends the session;
    /// offline, timeouts and an unreachable backend keep it.
    func handle(_ error: APIError) {
        guard error == .unauthorized else { return }
        tokenStore.delete()
        errorMessage = error.userMessage
        state = .unpaired
    }
}
