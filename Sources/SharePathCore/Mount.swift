import CryptoKit
import Foundation

// Only the information already present in the local mount table. Never retain a password.
struct Mount: Sendable {
    let path: String
    let server: String
    let account: String
    let share: String
    let fsid: [Int32]

    init(path: String, source: String, fsid: [Int32] = []) {
        self.path = path
        self.fsid = fsid
        let parts = source.drop(while: { $0 == "/" }).split(separator: "/", maxSplits: 1)
        let authority = parts.first.map(String.init) ?? ""
        let separator = authority.lastIndex(of: "@")
        let user = separator.map { String(authority[..<$0].prefix(while: { $0 != ":" })) } ?? ""
        let host = separator.map { String(authority[authority.index(after: $0)...]) } ?? authority
        let name = parts.count == 2 ? String(parts[1]) : ""
        account = (user.removingPercentEncoding ?? user).lowercased()
        server = host.lowercased()
        share = (name.removingPercentEncoding ?? name).precomposedStringWithCanonicalMapping
    }

    var identified: Bool { !server.isEmpty && !share.isEmpty && !account.isEmpty }

    func isNumberedCopy(of original: Mount) -> Bool {
        guard identified, server == original.server, account == original.account, share == original.share,
              path.hasPrefix(original.path + "-") else { return false }
        let suffix = path.dropFirst(original.path.count + 1)
        return !suffix.isEmpty && suffix.allSatisfy { $0.isASCII && $0.isNumber }
    }
}

// Remember comparisons, not names. The random salt changes on each explicit snapshot.
struct Baseline: Codable, Sendable {
    struct Entry: Codable, Sendable {
        let path: Data
        let server: Data
        let account: Data
        let share: Data
    }

    let salt: String
    let entries: [Entry]

    init(_ mounts: [Mount]) {
        let salt = UUID().uuidString
        self.salt = salt
        entries = mounts.map { mount in
            Entry(path: Self.digest(mount.path, salt), server: Self.digest(mount.server, salt),
                  account: Self.digest(mount.account, salt), share: Self.digest(mount.share, salt))
        }
    }

    private static func digest(_ value: String, _ salt: String) -> Data {
        Data(SHA256.hash(data: Data((salt + value.precomposedStringWithCanonicalMapping).utf8)))
    }

    func compare(to mounts: [Mount]) -> [Finding] {
        entries.map { expected in
            func matches(_ mount: Mount) -> Bool {
                Self.digest(mount.server, salt) == expected.server &&
                    Self.digest(mount.share, salt) == expected.share &&
                    Self.digest(mount.account, salt) == expected.account
            }
            if let current = mounts.first(where: { Self.digest($0.path, salt) == expected.path }) {
                if Self.digest(current.server, salt) != expected.server { return .differentServer }
                if Self.digest(current.account, salt) != expected.account { return .differentAccount }
                if Self.digest(current.share, salt) != expected.share { return .differentShare }
                return .expected
            }
            return mounts.contains(where: matches) ? .moved : .missing
        }
    }
}

public enum Finding: String, Encodable, Sendable {
    case expected, differentServer, differentAccount, differentShare, missing, moved

    public var explanation: String {
        switch self {
        case .expected: "expected path and identity"
        case .differentServer: "another server occupies this path"
        case .differentAccount: "another account occupies this path"
        case .differentShare: "a different share occupies this path"
        case .missing: "missing from the SMB mount table"
        case .moved: "same share and account mounted at a different path"
        }
    }
}
