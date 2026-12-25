# Contributing to SharePath

## Report a problem

Tell us what happened just before the reading, such as waking the Mac, connecting a dock or opening a project. Include the SharePath version, macOS version, NAS family and the connection you expected to see. You can get the app version with `./dist/sharepath --version` after building.

If a report helps, choose **Preview**, review the text and use **Copy redacted report**. Leave out anything you would prefer to keep private, including details about your network layout.

- Keep raw `mount`, `nettop` and `smbutil` output, `--paths` output and screenshots of real local paths out of public issues.
- Use invented examples like `/Volumes/Media`, `storage.example` and `192.0.2.8`.
- If you suspect a privacy leak, keep the affected report private. Use GitHub's private vulnerability reporting option when available.

## Work on the code

Use a Mac with macOS 14 or later, Xcode and Swift 6. You can exercise the parsers, menu and CLI without a server.

```sh
swift test
./scripts/smoke.sh
swift run sharepath --demo --json
./scripts/package.sh
open -n dist/SharePath.app --args --demo
```

The demo uses three invented mounts and a single SMB session. Open the drive icon and look for the **Demo** label. The demo leaves your saved paths alone. Quit the demo when you finish.

| Area | Where to start |
| --- | --- |
| Mount identity and saved paths | `Sources/SharePathCore/Mount.swift` |
| SMB channels and traffic counters | `Sources/SharePathCore/Connections.swift` |
| macOS calls and time limits | `Sources/SharePathCore/System.swift` |
| Redacted text, JSON and demo data | `Sources/SharePathCore/Report.swift` |
| Menu bar and command line | `Sources/SharePathMenu/` and `Sources/sharepath/` |

Keep a pull request focused on one behavior and describe how you checked it. For parser changes, add a small synthetic example to `Tests/SharePathCoreTests/`. For interface changes, capture the affected state with sample data. For changes to exports, check both text and JSON for private details.
