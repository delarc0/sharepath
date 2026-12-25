import Darwin
import Foundation
import SystemConfiguration

enum LocalSystem {
    static func mounts() throws -> [Mount] {
        var table: UnsafeMutablePointer<statfs>?
        let count = getmntinfo_r_np(&table, MNT_NOWAIT)
        guard count > 0, let table else { throw InspectionError.unavailable }
        defer { free(table) }
        return UnsafeBufferPointer(start: table, count: Int(count)).compactMap { entry in
            guard string(entry.f_fstypename) == "smbfs" else { return nil }
            return Mount(path: string(entry.f_mntonname), source: string(entry.f_mntfromname),
                         fsid: [entry.f_fsid.val.0, entry.f_fsid.val.1])
        }.sorted { $0.path < $1.path }
    }

    private static func string<T>(_ field: T) -> String {
        withUnsafeBytes(of: field) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    private static let inFlight = Locked<Set<String>>([])

    static func check(_ mounts: [Mount], timeout: TimeInterval = 3) -> Set<String> {
        let answers = Locked<Set<String>>([])
        let workers = DispatchGroup()
        for mount in mounts {
            guard inFlight.update({ $0.insert(mount.path).inserted }) else { continue }
            DispatchQueue.global(qos: .utility).async(group: workers) {
                defer { _ = inFlight.update { $0.remove(mount.path) } }
                var info = statfs()
                guard statfs(mount.path, &info) == 0,
                      mount.fsid == [info.f_fsid.val.0, info.f_fsid.val.1] else { return }
                _ = answers.update { $0.insert(mount.path) }
            }
        }
        // A deadline releases the inspector. Further checks skip paths still blocked in the kernel.
        _ = workers.wait(timeout: .now() + timeout)
        return answers.value
    }

    static func interfaces() -> [String: Link] {
        let devices = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []
        var labels: [String: Link] = [:]
        for device in devices {
            guard let name = SCNetworkInterfaceGetBSDName(device) as String?,
                  let type = SCNetworkInterfaceGetInterfaceType(device) else { continue }
            if CFEqual(type, kSCNetworkInterfaceTypeEthernet) { labels[name] = .ethernet }
            if CFEqual(type, kSCNetworkInterfaceTypeIEEE80211) { labels[name] = .wifi }
        }
        return labels
    }

    static func counters() -> Counters {
        let data = output("/usr/bin/nettop", ["-m", "tcp", "-L", "1", "-n", "-x", "-J",
                                              "state,interface,bytes_in,bytes_out"], timeout: 2)
        return Counters(String(decoding: data ?? Data(), as: UTF8.self))
    }

    static func channels() -> [String: Session] {
        guard let data = output("/usr/bin/smbutil", ["multichannel", "-a", "-f", "json"], timeout: 3) else { return [:] }
        return Session.parse(data)
    }

    // Drain stdout while the child runs. Never pass a path, server name or user input as an argument.
    static func output(_ program: String, _ arguments: [String], timeout: TimeInterval) -> Data? {
        let task = Process()
        let pipe = Pipe()
        let completed = DispatchGroup()
        let buffer = Locked<Data?>(nil)
        task.executableURL = URL(fileURLWithPath: program)
        task.arguments = arguments
        task.standardInput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        task.standardOutput = pipe
        completed.enter()
        task.terminationHandler = { _ in completed.leave() }
        do { try task.run() } catch { completed.leave(); return nil }
        DispatchQueue.global(qos: .utility).async(group: completed) {
            let bytes = try? pipe.fileHandleForReading.readToEnd()
            buffer.update { $0 = bytes }
        }
        guard completed.wait(timeout: .now() + timeout) == .success else {
            if task.isRunning { task.terminate() }
            if completed.wait(timeout: .now() + 0.1) == .timedOut, task.isRunning {
                kill(task.processIdentifier, SIGKILL)
            }
            return nil
        }
        return task.terminationStatus == 0 ? buffer.value : nil
    }
}

private final class Locked<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: Value
    init(_ initial: Value) { storage = initial }
    var value: Value { lock.withLock { storage } }
    @discardableResult func update<T>(_ body: (inout Value) -> T) -> T { lock.withLock { body(&storage) } }
}
