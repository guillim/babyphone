import BabyphoneCore
import BabyphoneTransport
import Foundation

/// Baby side of pairing: shows an invitation and waits for the parent unit to answer it.
@MainActor
final class BabyPairingModel: ObservableObject {
    @Published private(set) var invitation: PairingInvitation?
    enum Problem: Equatable {
        case localNetworkDenied
        case wifiOff
    }

    /// Set when the parent unit cannot find this phone.
    @Published private(set) var problem: Problem?

    private let host = PairingHost()
    private var listener: PairingListener?
    private var invitationUpdates: Task<Void, Never>?

    func start(onPaired: @escaping @MainActor (PairingKey) -> Void) {
        guard listener == nil else { return }
        invitationUpdates = Task { [weak self, host] in
            for await invitation in host.invitations {
                self?.invitation = invitation
            }
        }
        let listener = PairingListener(
            host: host,
            onPaired: { key in Task { @MainActor in onPaired(key) } },
            onReachChange: { [weak self] reach in
                Task { @MainActor [weak self] in
                    switch reach {
                    case .ready:
                        // Wi-Fi is back, or the permission was given: the message goes away.
                        self?.problem = nil
                    case .unavailable(let isPermissionDenied):
                        self?.problem = isPermissionDenied ? .localNetworkDenied : .wifiOff
                    }
                }
            }
        )
        listener.start()
        self.listener = listener
    }

    func stop() {
        listener?.stop()
        listener = nil
        invitationUpdates?.cancel()
    }
}
