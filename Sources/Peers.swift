import Foundation

struct Peer: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let os: String
    let host: String
    var latency: Int?
    var url: URL { URL(string: "https://\(host):7443")! }
}

/// Finds online Tailscale machines that answer as TailRemote hosts.
enum PeerFinder {
    enum Failure: LocalizedError {
        case noCLI, notRunning
        var errorDescription: String? {
            switch self {
            case .noCLI: return "Tailscale isn't installed."
            case .notRunning: return "Tailscale isn't connected."
            }
        }
    }

    private struct Status: Decodable {
        struct Node: Decodable {
            let ID: String
            let HostName: String
            let DNSName: String
            let OS: String
            let Online: Bool?
        }
        let BackendState: String
        let Peer: [String: Node]?
    }

    static func find() async throws -> [Peer] {
        let data = try await Task.detached { try statusJSON() }.value
        guard let status = try? JSONDecoder().decode(Status.self, from: data),
              status.BackendState == "Running" else { throw Failure.notRunning }
        let candidates = (status.Peer ?? [:]).values.compactMap { node -> Peer? in
            let host = node.DNSName.trimmingCharacters(in: CharacterSet(charactersIn: "."))
            guard node.Online == true, ["macOS", "windows", "linux"].contains(node.OS),
                  !host.isEmpty, URL(string: "https://\(host):7443") != nil else { return nil }
            return Peer(id: node.ID, name: node.HostName, os: node.OS, host: host)
        }
        return await withTaskGroup(of: Peer?.self) { group in
            for peer in candidates { group.addTask { await probe(peer) } }
            var found: [Peer] = []
            for await peer in group { if let peer { found.append(peer) } }
            return found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    private static func statusJSON() throws -> Data {
        let paths = ["/opt/homebrew/bin/tailscale", "/usr/local/bin/tailscale",
                     "/Applications/Tailscale.app/Contents/MacOS/Tailscale"]
        guard let cli = paths.first(where: FileManager.default.isExecutableFile) else { throw Failure.noCLI }
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: cli)
        process.arguments = ["status", "--json"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return data
    }

    /// Nil unless the machine is a TailRemote host. The second request reuses the connection, so its time is close to a ping.
    private static func probe(_ peer: Peer) async -> Peer? {
        let request = URLRequest(url: peer.url.appendingPathComponent("api/device"),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["service"] as? String == "tailremote" else { return nil }
        var found = peer
        let start = ContinuousClock.now
        if (try? await URLSession.shared.data(for: request)) != nil {
            let elapsed = (ContinuousClock.now - start).components
            found.latency = max(1, Int(elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000))
        }
        return found
    }
}
