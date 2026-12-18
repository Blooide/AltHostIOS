import Foundation
import SwiftUI
import UIKit
import IDeviceSwift

@Observable
@MainActor
final class RemotePairingManager: NSObject, NetServiceDelegate {
    enum State: Equatable {
        case idle
        case preparing
        case advertising
        case showingCode
        case paired(name: String, model: String, udid: String)
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var pin: String?
    private(set) var serviceName: String?

    private var host: PairableHost?
    private var service: NetService?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    var isActive: Bool {
        switch state {
        case .preparing, .advertising, .showingCode: return true
        default: return false
        }
    }

    func start() {
        guard !isActive else { return }
        pin = nil
        serviceName = nil
        state = .preparing

        let pairingHost = PairableHost(name: UIDevice.current.name)
        host = pairingHost
        let fileURL = Self.pairingFileURL
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "AltHostRemotePairing") { [weak self] in
            Task { @MainActor in
                self?.cancel()
                self?.state = .failed("iOS ended the background pairing task. Keep AltHost open and try again.")
            }
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let result = try pairingHost.run(
                    pairingFileURL: fileURL,
                    onReady: { advertisement in
                        let netService = NetService(
                            domain: "local.",
                            type: PairableHost.serviceType,
                            name: advertisement.serviceID,
                            port: Int32(advertisement.port)
                        )
                        netService.delegate = self
                        netService.setTXTRecord(NetService.data(fromTXTRecord: advertisement.txtRecord))
                        Task { @MainActor [weak self] in
                            guard let self else { netService.stop(); return }
                            self.service = netService
                            self.serviceName = advertisement.serviceID
                            self.state = .advertising
                            netService.publish(options: [.listenForConnections])
                        }
                    },
                    onPin: { code in
                        Task { @MainActor [weak self] in
                            self?.pin = code
                            self?.state = .showingCode
                        }
                    }
                )
                try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: fileURL.path)
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.service?.stop()
                    self.service = nil
                    self.pin = nil
                    self.state = .paired(name: result.deviceName, model: result.model, udid: result.udid)
                    self.finishBackgroundTask()
                }
            } catch {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.service?.stop()
                    self.service = nil
                    self.state = .failed(error.localizedDescription)
                    self.finishBackgroundTask()
                }
            }
        }
    }

    func cancel() {
        host?.cancel()
        host = nil
        service?.stop()
        service = nil
        pin = nil
        state = .idle
        finishBackgroundTask()
    }

    func resetStatus() {
        if case .paired = state { state = .idle }
        if case .failed = state { state = .idle }
    }

    nonisolated func netServiceDidPublish(_ sender: NetService) {
        // The host listener is active and its Bonjour record is now published.
    }

    nonisolated func netService(_ sender: NetService, didNotPublish errorDict: [String: NSNumber]) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.state = .failed("Bonjour registration failed: \(errorDict)")
            self.host?.cancel()
            self.finishBackgroundTask()
        }
    }

    private func finishBackgroundTask() {
        if backgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTask)
            backgroundTask = .invalid
        }
    }

    private static var pairingFileURL: URL {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AltHost", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("remote-pairing.plist")
    }
}
