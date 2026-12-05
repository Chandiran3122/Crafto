import Foundation
import Combine
import Network

/// Observes live device network reachability so CraftStock can display its centered monochrome state when offline.
@MainActor
final class NetworkMonitor: ObservableObject {
    @Published private(set) var isConnected: Bool = true

    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "com.craftstock.networkmonitor")

    init(startMonitoring: Bool = true) {
        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        guard startMonitoring, !isRunningTests else { return }
        start()
    }

    deinit {
        monitor?.cancel()
    }

    func start() {
        guard monitor == nil else { return }
        let pathMonitor = NWPathMonitor()
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let reachable = path.status == .satisfied
            Task { @MainActor [weak self] in
                self?.isConnected = reachable
            }
        }
        pathMonitor.start(queue: queue)
        monitor = pathMonitor
    }

    func refreshStatus() {
        if let currentPath = monitor?.currentPath {
            isConnected = currentPath.status == .satisfied
        }
    }

    func setConnectedForTesting(_ connected: Bool) {
        isConnected = connected
    }
}
