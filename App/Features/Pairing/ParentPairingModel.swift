import BabyphoneCore
import BabyphoneTransport
import Foundation

/// Parent side of pairing: sends the scanned token or the typed code to the baby unit nearby.
@MainActor
final class ParentPairingModel: ObservableObject {
    enum Failure: Equatable {
        case wrongCode
        /// No baby unit showed up nearby: its pairing screen is closed, or its Wi-Fi is off.
        case babyNotFound
        /// This phone's Wi-Fi is off, so it cannot see any baby unit.
        case wifiOff
        /// A baby unit was found, but the exchange with it did not go through.
        case connectionFailed
        case localNetworkDenied
        case incompatibleVersion
    }

    @Published var code = ""
    @Published private(set) var isPairing = false
    @Published private(set) var failure: Failure?

    var canSubmitCode: Bool {
        PairingInvitation.isWellFormedCode(code) && !isPairing
    }

    func submitCode(onPaired: @escaping @MainActor (PairingKey) -> Void) {
        guard canSubmitCode else { return }
        pair(using: .code(code), onPaired: onPaired)
    }

    func handleScan(_ payload: String, onPaired: @escaping @MainActor (PairingKey) -> Void) {
        // The camera keeps reporting the same code many times a second.
        guard !isPairing, let credential = PairingInvitation.credential(fromQRPayload: payload) else { return }
        pair(using: credential, onPaired: onPaired)
    }

    private func pair(using credential: PairingCredential, onPaired: @escaping @MainActor (PairingKey) -> Void) {
        isPairing = true
        failure = nil
        Task {
            do {
                let key = try await PairingClient.pair(using: credential)
                // `isPairing` stays set: the scanner still sees the baby unit's QR code
                // and would otherwise pair a second time, with a second key.
                onPaired(key)
                return
            } catch PairingError.wrongCredential {
                failure = .wrongCode
            } catch PairingError.incompatibleVersion {
                failure = .incompatibleVersion
            } catch LocalNetworkError.permissionDenied {
                failure = .localNetworkDenied
            } catch LocalNetworkError.notFound {
                let isWiFiOn = NetworkStatus.isWiFiOn
                LinkLog.note("pairing: nothing found, Wi-Fi radio on: \(isWiFiOn)")
                failure = isWiFiOn ? .babyNotFound : .wifiOff
            } catch {
                failure = .connectionFailed
            }
            isPairing = false
        }
    }
}
