import BabyphoneCore
import Foundation
@preconcurrency import Network

/// Baby side: advertises the pairing service while the pairing screen is open.
public final class PairingListener: @unchecked Sendable {
    /// Whether a parent unit can find this device.
    public enum Reach: Sendable, Equatable {
        case ready
        /// The service cannot be advertised. `isPermissionDenied` says whether the
        /// local network permission is what stands in the way.
        case unavailable(isPermissionDenied: Bool)
    }

    /// How long a listener that failed stays down before a new one takes its place.
    private static let reopenDelay: DispatchTimeInterval = .seconds(2)

    private let host: PairingHost
    private let onPaired: @Sendable (PairingKey) -> Void
    private let onReachChange: @Sendable (Reach) -> Void
    private let lock = NSLock()
    // Guarded by `lock`.
    private var listener: NWListener?
    private var isRunning = false
    /// One pairing per pairing screen. A second parent unit is added from Réglages, on a new screen.
    private var isPaired = false

    /// - Parameter onReachChange: called each time the service becomes visible to parent
    ///   units or stops being so: Wi-Fi turned off and on again, the permission refused.
    public init(
        host: PairingHost,
        onPaired: @escaping @Sendable (PairingKey) -> Void,
        onReachChange: @escaping @Sendable (Reach) -> Void
    ) {
        self.host = host
        self.onPaired = onPaired
        self.onReachChange = onReachChange
    }

    /// Advertises the service until `stop()`, through whatever happens to the network.
    public func start() {
        lock.withLock { isRunning = true }
        open()
    }

    private func open() {
        guard lock.withLock({ isRunning && !isPaired }) else { return }
        guard let listener = try? NWListener(using: LocalTransport.pairingParameters) else {
            onReachChange(.unavailable(isPermissionDenied: false))
            reopenSoon()
            return
        }
        listener.service = NWListener.Service(type: LocalTransport.pairingService)
        listener.stateUpdateHandler = { [weak self, onReachChange] state in
            LinkLog.note("pairing listener: \(state)")
            switch state {
            case .ready:
                onReachChange(.ready)
            case .waiting(let error):
                // A waiting listener comes back by itself when the network does.
                onReachChange(.unavailable(isPermissionDenied: LocalDiscovery.isPermissionDenied(error)))
            case .failed(let error):
                onReachChange(.unavailable(isPermissionDenied: LocalDiscovery.isPermissionDenied(error)))
                // A failed listener never comes back: a new one takes its place.
                self?.reopenSoon()
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self, host, onPaired] connection in
            LinkLog.note("pairing listener: connection from \(connection.endpoint)")
            // Refused before the exchange, so the parent unit does not end up with a key this device dropped.
            guard let self, !self.lock.withLock({ self.isPaired }) else {
                LinkLog.note("pairing listener: already paired, connection refused")
                connection.cancel()
                return
            }
            let channel = NetworkFrameChannel(connection: connection)
            Task {
                do {
                    try await channel.open(timeout: .seconds(5))
                } catch {
                    LinkLog.note("pairing listener: connection not opened: \(error)")
                    channel.close()
                    return
                }
                if let key = await host.serve(channel) {
                    let isFirst = self.lock.withLock { () -> Bool in
                        defer { self.isPaired = true }
                        return !self.isPaired
                    }
                    guard isFirst else { return }
                    LinkLog.note("pairing listener: paired")
                    self.stop()
                    onPaired(key)
                } else {
                    LinkLog.note("pairing listener: exchange failed")
                }
            }
        }
        // Stopped while this one was being made: it must not outlive the pairing screen.
        let isWanted = lock.withLock { () -> Bool in
            guard isRunning, !isPaired else { return false }
            self.listener?.cancel()
            self.listener = listener
            return true
        }
        guard isWanted else { return }
        listener.start(queue: LocalTransport.queue)
    }

    private func reopenSoon() {
        LocalTransport.queue.asyncAfter(deadline: .now() + Self.reopenDelay) { [weak self] in
            self?.open()
        }
    }

    public func stop() {
        let listener = lock.withLock { () -> NWListener? in
            isRunning = false
            defer { self.listener = nil }
            return self.listener
        }
        listener?.cancel()
    }
}

/// Parent side: finds a baby unit in pairing mode nearby and runs the pairing exchange with it.
public enum PairingClient {
    public static func pair(using credential: PairingCredential) async throws -> PairingKey {
        let parameters = LocalTransport.pairingParameters
        let endpoints: [NWEndpoint]
        do {
            endpoints = try await LocalDiscovery.endpoints(
                of: LocalTransport.pairingService,
                tag: nil,
                parameters: parameters,
                timeout: .seconds(8),
                settle: .milliseconds(400)
            )
        } catch {
            LinkLog.note("pairing: no baby unit found: \(error)")
            throw error
        }
        LinkLog.note("pairing: found \(endpoints)")
        // Several baby units may be pairing at once, in a nursery for instance. Only ours accepts the credential.
        var lastError: any Error = LocalNetworkError.notFound
        for endpoint in endpoints {
            let connection = NWConnection(to: endpoint, using: parameters)
            let channel = NetworkFrameChannel(connection: connection)
            defer { channel.close() }
            do {
                try await channel.open(timeout: .seconds(5))
                LinkLog.note("pairing: connected to \(endpoint) through \(connection.currentPath?.availableInterfaces.first?.name ?? "?")")
                return try await PairingProtocol.initiate(over: channel, credential: credential)
            } catch {
                LinkLog.note("pairing: \(endpoint) failed: \(error), path \(String(describing: connection.currentPath))")
                lastError = error
            }
        }
        throw lastError
    }
}
