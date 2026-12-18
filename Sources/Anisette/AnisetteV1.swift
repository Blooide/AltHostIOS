import CryptoKit
import Foundation

/// Retrieves the v1 Anisette headers AltStore expects from an HTTPS Anisette service.
/// This is a remote provider, not on-device AuthKit generation.
enum AnisetteV1 {
    static let defaultServers = [
        "https://ani.sidestore.io",
        "https://win.ani.sidestore.io",
        "https://ani.jkcoxson.com"
    ]

    static func fetchFirst(_ servers: [String] = defaultServers) async throws -> [String: String] {
        var lastError: Error = AnisetteError.noUsableServer
        for server in servers {
            do {
                return try await fetch(from: server)
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    static func fetch(from address: String) async throws -> [String: String] {
        guard let baseURL = URL(string: address),
              baseURL.scheme?.lowercased() == "https",
              let host = baseURL.host else {
            throw AnisetteError.invalidServer
        }

        var request = URLRequest(url: baseURL)
        request.httpMethod = "GET"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AnisetteError.invalidResponse(host)
        }

        var headers: [String: String] = [:]
        for (key, value) in raw {
            if let string = value as? String {
                headers[key.lowercased()] = string
            } else if let number = value as? NSNumber {
                headers[key.lowercased()] = number.stringValue
            }
        }

        func value(_ key: String) -> String? {
            guard let result = headers[key.lowercased()], !result.isEmpty else { return nil }
            return result
        }

        guard let machineID = value("X-Apple-I-MD-M"),
              let oneTimePassword = value("X-Apple-I-MD") else {
            throw AnisetteError.invalidResponse(host)
        }

        let deviceID = value("X-Mme-Device-Id") ?? UUID().uuidString.uppercased()
        let localUserID = value("X-Apple-I-MD-LU")
            ?? SHA256.hash(data: Data(deviceID.utf8)).map { String(format: "%02X", $0) }.joined()

        return [
            "machineID": machineID,
            "oneTimePassword": oneTimePassword,
            "localUserID": localUserID,
            "routingInfo": value("X-Apple-I-MD-RINFO") ?? "17106176",
            "deviceUniqueIdentifier": deviceID,
            "deviceSerialNumber": value("X-Apple-I-SRL-NO") ?? "0",
            "deviceDescription": value("X-MMe-Client-Info")
                ?? "<iPad> <iOS;18.0> <com.apple.AuthKit/1>",
            "date": value("X-Apple-I-Client-Time") ?? ISO8601DateFormatter().string(from: .now),
            "locale": value("X-Apple-Locale") ?? Locale.current.identifier,
            "timeZone": value("X-Apple-I-TimeZone") ?? (TimeZone.current.abbreviation() ?? "UTC")
        ]
    }

    private enum AnisetteError: LocalizedError {
        case invalidServer
        case noUsableServer
        case invalidResponse(String)

        var errorDescription: String? {
            switch self {
            case .invalidServer:
                return "The Anisette server URL must use HTTPS."
            case .noUsableServer:
                return "No configured Anisette server returned usable data."
            case .invalidResponse(let host):
                return "The Anisette server at \(host) returned an invalid response."
            }
        }
    }
}
