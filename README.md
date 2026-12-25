# SharePath

**Is your Mac using Ethernet or Wi-Fi for the NAS? Can your editor still find its media?**

SharePath is a small Mac menu-bar app and command-line tool. It checks mounted SMB shares, compares them with paths you remember, and shows where macOS observed traffic. It works alongside Finder and existing mount managers. No passwords, admin rights, analytics or background repair.

![SharePath in light and dark mode with sample data](Docs/SharePath.png)

## Try it

macOS 14 or newer and Swift 6 are required to build. From a checkout, run the demo without touching a NAS.

```sh
swift run sharepath --demo
```

Check this Mac or build the menu-bar app.

```sh
swift run sharepath
./scripts/package.sh
open dist/SharePath.app
```

The app lives in the menu bar. Click the drive icon for a check. Choose **Preview** to inspect the exact text that **Copy redacted report** will put on your clipboard. **Paths** can show the local names on screen or remember the current mounts for later comparison. The app checks when opened or refreshed, with no scheduled scans.

## Why the main connection can be misleading

macOS can maintain several SMB channels for one server. In the example above, Wi-Fi is marked main but inactive. Four active channels share one 10 Gb/s Ethernet link. A second reading shows where socket counters actually changed. A 10 Gb/s link rating says nothing about your disk speed.

Run a check while you copy a large file normally. SharePath does not create a test file or start a transfer. Small counter changes can be background traffic. The sample covers all matching connections to the server, so it cannot identify the app, file or share responsible for a transfer.

## Catch broken paths before opening a project

Finder may show a volume named Media while your project still points at `/Volumes/Media`. A volume mounted at `/Volumes/Media-1` may be a second copy, a different server or simply a share named Media-1. SharePath compares the SMB server, account and share before calling it a numbered copy.

```sh
sharepath --expect /Volumes/Media        # Check one exact mount point
sharepath --remember                     # Save today's healthy layout on this Mac
sharepath                                # Check it again after docking or waking up
sharepath --paths                        # Include private paths locally
sharepath --json                         # Export only the redacted fields
sharepath --forget                       # Clear the local comparison
```

Repeat `--expect` for several paths. It checks for an SMB mount at each path. The optional baseline also flags changed servers, accounts or share names, missing mounts and matching shares found at a different path. Run `--remember` again to replace that baseline. Added shares are allowed. The baseline uses salted digests of the local identifiers in your Mac preferences. Those comparisons are private to the Mac and absent from exported reports.

The command exits with **0** when no path or responsiveness problem was detected, **1** for an affected share or expectation, and **2** for invalid input or an unsuccessful inspection. An empty table is fine unless you expected a mount. An unknown network route alone never fails the check.

## What it reads

- The macOS mount table and one filesystem status call per SMB mount. A response means macOS answered for that mount. It does not prove a specific file can be read.
- The system SMB channel report when available. Matching session records are grouped across shares. Some app launches cannot read this report before the deadline. The panel then says channel details are unavailable. Try the CLI for more detail.
- Two local `nettop` samples, taken about a second apart after the share checks. Current matching covers numeric IPv4 servers on TCP port 445. Hostname-only mounts, IPv6, tunnels, changed connections and inaccessible counters may report unknown. No traffic observed means the counters were unchanged during that interval.
- The default text, JSON and clipboard output exclude server addresses, accounts, paths, interface names, exact counters and raw error messages. Review reports before posting. The optional `--paths` output and screenshots with local paths visible are private.

SharePath never walks directories, reads your Keychain, mounts or ejects disks, changes network settings or sends reports. System status calls can cause normal SMB metadata traffic. Check deadlines release the caller even when the kernel is still waiting.

## Contributing

Run `swift test` and `./scripts/smoke.sh`. Reports from different NAS models and macOS versions are especially useful. Include the redacted report, macOS version, NAS family and expected result. Use invented names and documentation IP ranges for parser tests. Keep raw command output and local paths out of issues.

The first version is a local release candidate. See [packaging notes](Docs/Release.md) for signing and distribution. [MIT license](LICENSE).
