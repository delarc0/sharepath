import Darwin
import Foundation
import SharePathCore

let usage = """
Usage: sharepath [--json | --paths] [--expect /Volumes/Media] [--remember]
       sharepath --demo [--json | --paths]
       sharepath --forget

Check existing macOS SMB mounts without changing any connection.
  --json       Machine-readable, redacted output
  --paths      Also print local paths. Keep this output private.
  --expect     Check an exact SMB mount path. May be repeated.
  --remember   Replace the local comparison baseline with today's healthy mounts
  --forget     Remove the saved baseline and exit
  --demo       Use sample data without inspecting this Mac
  --version    Show version
  --help       Show help

Exit codes: 0 no issues found, 1 mount or path issue, 2 invalid input or check failed.
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(2)
}

var args = CommandLine.arguments.dropFirst()
if args.count == 1 {
    switch args.first {
    case "--help", "-h": print(usage); exit(0)
    case "--version": print(Report.version); exit(0)
    case "--forget": Inspection.forget(); print("Baseline removed."); exit(0)
    default: break
    }
}
var flags: Set<String> = []
var requested: [String] = []
while let option = args.popFirst() {
    switch option {
    case "--expect":
        guard let path = args.popFirst(), path.hasPrefix("/"), path != "/" else { fail(usage) }
        requested.append(path.hasSuffix("/") ? String(path.dropLast()) : path)
    case "--json", "--paths", "--demo", "--remember": flags.insert(option)
    default: fail(usage)
    }
}
if flags.contains("--paths") && flags.contains("--json") { fail(usage) }
if flags.contains("--demo") && (flags.contains("--remember") || !requested.isEmpty) { fail(usage) }

do {
    let inspection = flags.contains("--demo") ? Inspection.demo :
        try Inspection.inspect(expected: requested, replacingBaseline: flags.contains("--remember"))
    if flags.contains("--remember") {
        try inspection.remember()
        FileHandle.standardError.write(Data("Baseline saved on this Mac.\n".utf8))
    }
    if flags.contains("--json") {
        FileHandle.standardOutput.write(try inspection.report.json() + Data([10]))
    } else {
        print(inspection.report.text)
        if flags.contains("--paths") {
            print("\nLocal paths · keep private")
            for (index, path) in inspection.localPaths.enumerated() {
                print("  Share \(index + 1) · \(path.debugDescription)")
            }
        }
    }
    exit(inspection.report.needsAttention ? 1 : 0)
} catch let error as InspectionError {
    fail(error.localizedDescription)
} catch {
    fail("Could not complete the check.")
}
