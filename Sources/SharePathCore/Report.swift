import Foundation
import Network

public enum InspectionError: Error, LocalizedError {
    case unavailable, incomplete, invalidBaseline

    public var errorDescription: String? {
        switch self {
        case .unavailable: "Could not read the local mount table. No connections were changed."
        case .incomplete: "Only a healthy, identified set of SMB mounts can be remembered. Previous baseline unchanged."
        case .invalidBaseline: "The saved baseline could not be read. Use --forget to clear it."
        }
    }
}

public struct Share: Encodable, Sendable {
    public let number: Int
    public let server: Int
    public let responding: Bool
    public let duplicateOf: Int?
    public let identified: Bool
    public let session: Int?
}

// This is the entire export schema. It contains no local paths, command output or free-form error text.
public struct Report: Encodable, Sendable {
    public static let version = "0.1.2"
    public let version = Report.version
    public let shares: [Share]
    public let sessions: [[Channel]]
    public let traffic: [Traffic]
    public let baseline: [Finding]
    public let requestedPathsPresent: [Bool]

    public struct Traffic: Encodable, Sendable {
        public let server: Int
        public let observed: [Activity]?
        public let hint: String?

        // Keep the CLI's JSON schema independent of the wording in the menu and text report.
        private enum CodingKeys: CodingKey { case server, observed }

        init(server: Int, host: String, observed: [Activity]?) {
            self.server = server
            self.observed = observed
            guard observed == nil else {
                hint = nil
                return
            }

            // Classify the mount address locally. Resolving a name could select a different server.
            let address = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            switch NWEndpoint.Host(address) {
            case .name where !address.isEmpty && !address.contains(":"):
                hint = "Mounted by name. For traffic readings, use the server’s IPv4 address next time you connect in Finder (⌘K)."
            case .ipv6:
                hint = "Mounted using IPv6. SharePath can only measure traffic for IPv4 mounts."
            default:
                hint = "SharePath couldn’t match two readings for this server. Check again during a file copy."
            }
        }
    }

    public var needsAttention: Bool {
        shares.contains { !$0.responding || $0.duplicateOf != nil }
            || baseline.contains { $0 != .expected } || requestedPathsPresent.contains(false)
    }

    public var summary: String {
        if shares.isEmpty { return "No SMB shares mounted" }
        return "\(shares.filter(\.responding).count) of \(shares.count) SMB shares responding"
    }

    public var text: String {
        var lines = [summary]
        for share in shares {
            var status = share.responding ? "responding" : "no response or mount changed"
            if !share.identified { status += " · identity incomplete" }
            if let original = share.duplicateOf { status += " · numbered copy of share \(original)" }
            let session = share.session.map { " · session \($0)" } ?? " · channels unknown"
            lines.append("  Share \(share.number) · server \(share.server)\(session) · \(status)")
        }
        for (index, channels) in sessions.enumerated() {
            lines.append("\nSession \(index + 1)")
            for link in Link.allCases {
                let matching = channels.filter { $0.link == link }
                guard !matching.isEmpty else { continue }
                let active = matching.filter(\.active).count
                let rates = Set(matching.compactMap(\.gigabits))
                var label = "\(link.rawValue) · \(active) active"
                if active != matching.count { label += " · \(matching.count - active) inactive" }
                if let main = matching.first(where: \.main) {
                    label += main.active ? " · main is active" : " · main is inactive"
                }
                if rates.count == 1, let speed = rates.first, matching.allSatisfy({ $0.gigabits != nil }) {
                    label += " · \(speed.formatted()) Gb/s link"
                }
                lines.append("  " + label)
            }
        }
        if !sessions.isEmpty { lines.append("Link rate and channel state do not measure throughput.") }
        if !traffic.isEmpty { lines.append("\nOne-second socket sample, including background traffic") }
        for item in traffic {
            let prefix = "Server \(item.server) · "
            if let links = item.observed {
                let names = links.map { "\($0.link.rawValue) (\($0.amount.rawValue))" }.joined(separator: " + ")
                lines.append(prefix + (links.isEmpty ? "no traffic observed during sample" : "traffic observed on \(names)"))
            } else {
                lines.append(prefix + "traffic unknown")
                if let hint = item.hint { lines.append("  " + hint) }
            }
        }
        if !baseline.isEmpty {
            lines.append("\nRemembered paths")
            for (index, item) in baseline.enumerated() {
                lines.append("  \(index + 1) · \(item.explanation)")
            }
        }
        for (index, present) in requestedPathsPresent.enumerated() {
            lines.append("Requested path \(index + 1) · \(present ? "SMB mounted" : "missing")")
        }
        if needsAttention { lines.append("\nCheck the affected paths in Finder before reopening your project.") }
        return lines.joined(separator: "\n")
    }

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}

public struct Inspection: Sendable {
    public let report: Report
    public let localPaths: [String]
    private let mounts: [Mount]
    private static let key = "baseline-v1"
    private static var preferences: UserDefaults { UserDefaults(suiteName: "org.sharepath.diagnostics")! }

    public static func forget() { preferences.removeObject(forKey: key) }

    public func remember() throws {
        guard !mounts.isEmpty, report.shares.allSatisfy({ $0.responding && $0.identified && $0.duplicateOf == nil }),
              report.requestedPathsPresent.allSatisfy({ $0 }) else { throw InspectionError.incomplete }
        Self.preferences.set(try JSONEncoder().encode(Baseline(mounts)), forKey: Self.key)
    }

    public static func inspect(expected: [String] = [], replacingBaseline: Bool = false) throws -> Inspection {
        let baseline: Baseline?
        if !replacingBaseline, let data = preferences.data(forKey: key) {
            guard let saved = try? JSONDecoder().decode(Baseline.self, from: data) else { throw InspectionError.invalidBaseline }
            baseline = saved
        } else { baseline = nil }
        let mounts = try LocalSystem.mounts()
        if mounts.isEmpty { return Inspection(mounts: [], responding: [], baseline: baseline, expected: expected) }
        let channels = LocalSystem.channels()
        let healthy = LocalSystem.check(mounts)
        // Avoid counting traffic caused by the checks above in the observation interval.
        let before = LocalSystem.counters()
        Thread.sleep(forTimeInterval: 1)
        let after = LocalSystem.counters()
        let interfaces = LocalSystem.interfaces()
        return Inspection(mounts: mounts, responding: healthy, channels: channels,
                          baseline: baseline, expected: expected) { server in
            after.traffic(since: before, server: server, interfaces: interfaces)
        }
    }

    init(mounts: [Mount], responding: Set<String>, channels: [String: Session] = [:],
         baseline: Baseline? = nil, expected: [String] = [], traffic: (String) -> [Activity]? = { _ in nil }) {
        self.mounts = mounts
        self.localPaths = mounts.map(\.path)
        var servers: [String] = []
        var groups: [[String]: Int] = [:]
        var sessions: [[Channel]] = []
        var shares: [Share] = []
        for (index, mount) in mounts.enumerated() {
            let server: Int
            if let existing = servers.firstIndex(of: mount.server) {
                server = existing + 1
            } else {
                servers.append(mount.server)
                server = servers.count
            }
            var id: Int?
            if let snapshot = channels[mount.path] {
                let key = [mount.server, mount.account] + snapshot.identity
                if groups[key] == nil {
                    sessions.append(snapshot.channels)
                    groups[key] = sessions.count
                }
                id = groups[key]
            }
            let duplicate = mounts.firstIndex { mount.isNumberedCopy(of: $0) }.map { $0 + 1 }
            shares.append(Share(number: index + 1, server: server, responding: responding.contains(mount.path),
                                duplicateOf: duplicate, identified: mount.identified, session: id))
        }
        let readings = servers.enumerated().map { index, host in
            Report.Traffic(server: index + 1, host: host, observed: traffic(host))
        }
        report = Report(shares: shares, sessions: sessions, traffic: readings,
                        baseline: baseline?.compare(to: mounts) ?? [],
                        requestedPathsPresent: expected.map { path in mounts.contains { $0.path == path } })
    }

    public static var demo: Inspection {
        let mounts = ["Media", "Archive", "Projects"].map {
            Mount(path: "/Volumes/\($0)", source: "//editor@storage.example/\($0)")
        }
        let channels = Array(repeating: Channel(link: .ethernet, active: true, main: false, gigabits: 10), count: 4)
            + [Channel(link: .wifi, active: false, main: true, gigabits: nil)]
        let session = Session(identity: ["sample"], channels: channels)
        return Inspection(mounts: mounts, responding: Set(mounts.map(\.path)),
                          channels: Dictionary(uniqueKeysWithValues: mounts.map { ($0.path, session) })) { _ in [Activity(link: .ethernet, bytes: 1048576)] }
    }
}
