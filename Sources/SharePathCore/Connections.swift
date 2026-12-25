import Foundation

public enum Link: String, Encodable, Sendable, CaseIterable {
    case ethernet = "Ethernet"
    case wifi = "Wi-Fi"
    case tunnel = "Tunnel"
    case other = "Unknown"
}

public struct Channel: Encodable, Equatable, Sendable {
    public let link: Link
    public let active: Bool
    public let main: Bool
    public let gigabits: Double?
}

struct Session: Sendable {
    let identity: [String]
    let channels: [Channel]

    // A session can serve several mounts. Match by path, then group repeated session records.
    static func parse(_ data: Data) -> [String: Session] {
        typealias Object = [String: Any]
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Object] else { return [:] }
        var result: [String: Session] = [:]
        for (path, info) in root {
            guard let statuses = info["multi_channel_status"] as? [String: Object], !statuses.isEmpty else { continue }
            let interfaces = info["client_interfaces"] as? [String: Object] ?? [:]
            let session = info["session_info"] as? Object
            let setup = session?["session_setup_time"] as? String
            var identities: [String] = []
            var channels: [Channel] = []
            for connection in statuses.values {
                guard let state = connection["state"] as? String,
                      state == "session active" || state == "session inactive" else { continue }
                let name = connection["client_interface"] as? String
                let media = interfaces.values.first { name != nil && $0["ifname"] as? String == name }
                let link: Link = switch media?["media_type"] as? String {
                case "wired": .ethernet
                case "wireless": .wifi
                case "tunnel": .tunnel
                default: .other
                }
                let flags = connection["flags"] as? [String] ?? []
                let bps = (connection["link_speed"] as? String).flatMap(Double.init)
                    ?? (connection["link_speed"] as? NSNumber)?.doubleValue
                // Only report standard Ethernet link classes. Wi-Fi negotiating rates are not throughput.
                let rating = bps.map { $0 / 1e9 }.flatMap { rate in
                    link == .ethernet && [0.1, 1, 2.5, 5, 10, 25, 40, 50, 100].contains(rate) ? rate : nil
                }
                channels.append(Channel(link: link, active: state == "session active",
                                        main: flags.contains("main"), gigabits: rating))
                if let id = connection["iod_id"] as? String { identities.append(id) }
            }
            guard !channels.isEmpty, channels.count == statuses.count else { continue }
            let key: [String]
            if let setup, !setup.isEmpty, identities.count == channels.count {
                key = [setup] + identities.sorted()
            } else {
                key = [path]
            }
            result[path] = Session(identity: key, channels: channels.sorted {
                if $0.link != $1.link { return $0.link.rawValue < $1.link.rawValue }
                if $0.active != $1.active { return $0.active }
                if $0.main != $1.main { return $0.main }
                return ($0.gigabits ?? 0) > ($1.gigabits ?? 0)
            })
        }
        return result
    }
}

public struct Activity: Sendable, Encodable, Equatable {
    public let link: Link
    public let amount: Amount
    public enum Amount: String, Sendable, Encodable {
        case small = "under 64 KiB"
        case moderate = "64 KiB to under 1 MiB"
        case large = "at least 1 MiB"
    }

    init(link: Link, bytes: UInt64) {
        self.link = link
        self.amount = bytes < 65536 ? .small : (bytes < 1048576 ? .moderate : .large)
    }
}

struct Counters: Sendable {
    struct Flow: Hashable, Sendable {
        let sockets: String
        let server: String
        let interface: String
    }

    var bytes: [Flow: (received: UInt64, sent: UInt64)] = [:]

    init(_ output: String) {
        let lines = output.split(whereSeparator: \.isNewline)
        guard let header = lines.first?.split(separator: ",", omittingEmptySubsequences: false),
              let state = header.firstIndex(of: "state"), let device = header.firstIndex(of: "interface"),
              let incoming = header.firstIndex(of: "bytes_in"), let outgoing = header.firstIndex(of: "bytes_out") else { return }
        let last = max(state, device, incoming, outgoing)
        for line in lines.dropFirst() {
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count > last, fields[state] == "Established", fields[0].hasPrefix("tcp4 "),
                  let target = fields[0].range(of: "<->"), fields[0].hasSuffix(":445"),
                  let rx = UInt64(fields[incoming]), let tx = UInt64(fields[outgoing]) else { continue }
            let host = String(fields[0][target.upperBound...].dropLast(4))
            bytes[Flow(sockets: String(fields[0]), server: host, interface: String(fields[device]))] = (rx, tx)
        }
    }

    // Only compare the same socket across two samples. Missing rows and resets are inconclusive.
    func traffic(since old: Counters, server: String, interfaces: [String: Link]) -> [Activity]? {
        let before = old.bytes.filter { $0.key.server == server }
        let after = bytes.filter { $0.key.server == server }
        guard !before.isEmpty, before.keys == after.keys else { return nil }
        var moving: [Link: UInt64] = [:]
        for (flow, now) in after {
            guard let prior = before[flow], now.received >= prior.received, now.sent >= prior.sent else { return nil }
            if now.received > prior.received || now.sent > prior.sent {
                let type = interfaces[flow.interface] ?? (flow.interface.hasPrefix("utun") ? .tunnel : .other)
                // Only coarse buckets are exported. Cap the arithmetic at the largest threshold.
                moving[type] = min(1048576, moving[type, default: 0]
                    + min(1048576, now.received - prior.received) + min(1048576, now.sent - prior.sent))
            }
        }
        return Link.allCases.compactMap { link in moving[link].map { Activity(link: link, bytes: $0) } }
    }
}
