import Foundation
import XCTest
@testable import SharePathCore

final class SharePathTests: XCTestCase {
    let mount = Mount(path: "/Volumes/Video rushes", source: "//me@files.example/Video%20rushes")

    func testDemoGroupsSharedSession() throws {
        let report = Inspection.demo.report
        XCTAssertEqual(report.shares.count, 3)
        XCTAssertEqual(report.sessions.count, 1)
        XCTAssertEqual(report.sessions.first?.filter(\.active).count, 4)
        XCTAssertTrue(report.text.contains("main is inactive"))
        XCTAssertFalse(report.needsAttention)
    }

    func testEmptyMountTableIsNotAnErrorByItself() {
        let result = Inspection(mounts: [], responding: [])
        XCTAssertFalse(result.report.needsAttention)
        XCTAssertThrowsError(try result.remember())
        XCTAssertTrue(Inspection(mounts: [], responding: [], expected: [mount.path]).report.needsAttention)
    }

    func testUnresponsiveShareCannotBecomeBaseline() {
        let result = Inspection(mounts: [mount], responding: [])
        XCTAssertTrue(result.report.needsAttention)
        XCTAssertThrowsError(try result.remember())
    }

    func testDecodedNamesAndDuplicateOwnership() {
        let duplicate = Mount(path: mount.path + "-1", source: "//ME@FILES.EXAMPLE/Video%20rushes")
        XCTAssertEqual(mount.share, "Video rushes")
        XCTAssertTrue(duplicate.isNumberedCopy(of: mount))
        for source in ["//me@files.example/Video%20rushes-1", "//someone@files.example/Video%20rushes",
                       "//me@other.example/Video%20rushes", "//files.example/Video%20rushes"] {
            XCTAssertFalse(Mount(path: duplicate.path, source: source).isNumberedCopy(of: mount))
        }
        let result = Inspection(mounts: [mount, duplicate], responding: [mount.path, duplicate.path])
        XCTAssertEqual(result.report.shares.last?.duplicateOf, 1)
        XCTAssertTrue(result.report.needsAttention)
        XCTAssertThrowsError(try result.remember())
        let alone = Inspection(mounts: [duplicate], responding: [duplicate.path])
        XCTAssertFalse(alone.report.needsAttention)
    }

    func testSavedPathAndIdentity() throws {
        let saved = try JSONDecoder().decode(Baseline.self, from: JSONEncoder().encode(Baseline([mount])))
        XCTAssertEqual(saved.compare(to: []), [.missing])
        XCTAssertEqual(saved.compare(to: [mount]), [.expected])
        XCTAssertEqual(saved.compare(to: [Mount(path: mount.path + "-1", source: "//me@files.example/Video%20rushes")]), [.moved])
        XCTAssertEqual(saved.compare(to: [Mount(path: mount.path, source: "//me@other.example/Video%20rushes")]), [.differentServer])
        XCTAssertEqual(saved.compare(to: [Mount(path: mount.path, source: "//you@files.example/Video%20rushes")]), [.differentAccount])
        XCTAssertEqual(saved.compare(to: [Mount(path: mount.path, source: "//me@files.example/Other")]), [.differentShare])
    }

    func testUnicodeSpacesAndEscapedAccount() {
        let item = Mount(path: "/Volumes/Café", source: "//user%40domain@nas.example/Caf%C3%A9")
        let current = Mount(path: "/Volumes/Cafe\u{301}", source: "//user%40domain@nas.example/Cafe%CC%81")
        XCTAssertEqual(item.account, "user@domain")
        XCTAssertEqual(Baseline([item]).compare(to: [current]), [.expected])
    }

    func testExportExcludesPrivateFieldsIncludingUntrustedServerOutput() throws {
        let item = Mount(path: "/Volumes/PRIVATE-FOLDER", source: "//PRIVATE-ACCOUNT:PRIVATE-PASSWORD@private-host/PRIVATE-SHARE")
        let result = Inspection(mounts: [item], responding: [], expected: ["PRIVATE-REQUEST"])
        let outputs = [result.report.text, String(decoding: try result.report.json(), as: UTF8.self),
                       String(decoding: try JSONEncoder().encode(Baseline([item])), as: UTF8.self)]
        for output in outputs {
            XCTAssertFalse(output.lowercased().contains("private"))
            XCTAssertFalse(output.contains("/Volumes"))
        }
        XCTAssertFalse(item.account.contains("password"))
    }

    func testChannelReportUsesMediaAndStateNotMainOrInterfaceNumber() {
        let fixture = #"""
        {"/Volumes/Media":{
            "session_info":{"session_setup_time":"sample"},
            "client_interfaces":{"1":{"ifname":"en9","media_type":"wireless"},"2":{"ifname":"en8","media_type":"wired"}},
            "multi_channel_status":{
                "1":{"client_interface":"en9","state":"session inactive","flags":["main"],"iod_id":"7"},
                "2":{"client_interface":"en8","state":"session active","link_speed":"10000000000","iod_id":"8"}
            }
        }}
        """#
        let session = Session.parse(Data(fixture.utf8))["/Volumes/Media"]
        XCTAssertEqual(session?.channels, [Channel(link: .ethernet, active: true, main: false, gigabits: 10),
                                           Channel(link: .wifi, active: false, main: true, gigabits: nil)])
        XCTAssertTrue(Session.parse(Data("not json".utf8)).isEmpty)
        XCTAssertTrue(Session.parse(Data(fixture.replacingOccurrences(of: "session active", with: "new state").utf8)).isEmpty)
    }

    func testDifferentServersNeverShareASession() {
        let other = Mount(path: "/Volumes/Other", source: "//me@other.example/Other")
        let session = Session(identity: ["test"], channels: [.init(link: .other, active: false, main: true, gigabits: nil)])
        let report = Inspection(mounts: [mount, other], responding: [], channels: [mount.path: session, other.path: session]).report
        XCTAssertEqual(report.sessions.count, 2)
        XCTAssertEqual(report.shares.map(\.server), [1, 2])
    }

    private func sample(_ a: Int, _ b: Int, port: Int = 3030) -> Counters {
        Counters("""
        ,bytes_out,interface,state,bytes_in,
        tcp4 192.0.2.4:\(port)<->192.0.2.8:445,100,en4,Established,\(a),
        tcp4 192.0.2.5:5050<->192.0.2.8:445,\(b),en1,Established,10,
        tcp4 192.0.2.5:5051<->192.0.2.8:443,\(b),en1,Established,10,
        """)
    }

    func testTrafficUsesDeltasAndCorrectServer() {
        let old = sample(10, 989898)
        let labels: [String: Link] = ["en4": .ethernet, "en1": .wifi]
        let current = sample(1111111, 989898)
        XCTAssertEqual(current.traffic(since: old, server: "192.0.2.8", interfaces: labels),
                       [Activity(link: .ethernet, bytes: 1048576)])
        XCTAssertEqual(old.traffic(since: old, server: "192.0.2.8", interfaces: labels), [])
        XCTAssertNil(current.traffic(since: old, server: "192.0.2.9", interfaces: labels))
        XCTAssertNil(old.traffic(since: current, server: "192.0.2.8", interfaces: labels))
        XCTAssertNil(sample(20, 989898, port: 6666).traffic(since: old, server: "192.0.2.8", interfaces: labels))
        XCTAssertEqual(sample(11, 989899).traffic(since: old, server: "192.0.2.8", interfaces: labels)?.count, 2)
    }

    func testNamedMountExplainsUnknownTrafficWithoutExportingTheName() throws {
        let report = Inspection(mounts: [mount], responding: [mount.path]).report
        let hint = try XCTUnwrap(report.traffic.first?.hint)
        XCTAssertTrue(hint.contains("Mounted by name"))
        XCTAssertTrue(hint.contains("IPv4"))
        XCTAssertTrue(hint.contains("Finder"))
        XCTAssertTrue(report.text.contains(hint))
        XCTAssertFalse(report.text.contains(mount.server))
        XCTAssertFalse(report.needsAttention)
        let json = try JSONSerialization.jsonObject(with: report.json()) as? [String: Any]
        XCTAssertEqual(json?["traffic"] as? [[String: Int]], [["server": 1]])
    }

    func testTrafficHintsFollowEachServerAndOnlyAppearForUnknownReadings() throws {
        let hosts = ["studio.local", "[2001:db8::1]", "192.0.2.8", "192.0.2.9", "192.0.2.10"]
        let mounts = hosts.map { Mount(path: "/Volumes/\($0)", source: "//me@\($0)/Media") }
        let report = Inspection(mounts: mounts, responding: Set(mounts.map(\.path))) { host in
            switch host {
            case "192.0.2.9": []
            case "192.0.2.10": [Activity(link: .ethernet, bytes: 42)]
            default: nil
            }
        }.report
        XCTAssertTrue(try XCTUnwrap(report.traffic[0].hint).contains("Mounted by name"))
        XCTAssertTrue(try XCTUnwrap(report.traffic[1].hint).contains("IPv6"))
        XCTAssertTrue(try XCTUnwrap(report.traffic[2].hint).contains("Check again"))
        XCTAssertNil(report.traffic[3].hint)
        XCTAssertNil(report.traffic[4].hint)
        XCTAssertTrue(report.text.contains("no traffic observed"))
        XCTAssertFalse(hosts.contains(where: report.text.contains))
        XCTAssertNil(Inspection.demo.report.traffic.first?.hint)
    }

    func testChildDeadlineAndFailure() {
        XCTAssertNil(LocalSystem.output("/bin/sleep", ["5"], timeout: 0.02))
        XCTAssertNil(LocalSystem.output("/nonexistent-command", [], timeout: 0.5))
        XCTAssertNil(LocalSystem.output("/usr/bin/false", [], timeout: 0.5))
        XCTAssertEqual(LocalSystem.output("/bin/echo", ["ok"], timeout: 1), Data("ok\n".utf8))
    }
}
