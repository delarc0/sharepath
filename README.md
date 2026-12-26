<h1 align="center">
  <img src="Docs/Images/icon.png" width="92" height="92" alt=""><br>
  SharePath
</h1>

<p align="center">
  <strong>Is your Mac using Ethernet or Wi-Fi?</strong><br>
  Check SMB traffic to your NAS and catch moved shares before you open a project.
</p>

<p align="center">
  <strong><a href="https://github.com/delarc0/sharepath/releases/download/v0.1.2/SharePath-0.1.2-macos.dmg">Download for macOS</a></strong> ·
  <a href="https://delarc0.github.io/sharepath/">Demo</a> ·
  <a href="#use-the-cli">CLI</a> ·
  <a href="#privacy">Privacy</a>
</p>

<p align="center">
  <img src="Docs/Images/traffic.png" width="360" alt="SharePath in light mode. Four Ethernet channels are active. Ethernet carried at least 1 MiB while the main Wi-Fi channel was inactive.">
  &nbsp;
  <img src="Docs/Images/moved.png" width="360" alt="SharePath in dark mode. Both shares respond, but the remembered Media share is now mounted at /Volumes/Media-1.">
</p>

SharePath checks network shares from the **macOS menu bar or Terminal**. It works alongside Finder and your mount manager. Checks are read-only and run on demand, without admin access or passwords.

### Reading the two sample screenshots

- **An idle main channel.** macOS marks Wi-Fi as Main. The one-second sample shows Ethernet carrying at least 1 MiB of traffic.
- **[A moved share](#check-a-project).** Both shares respond. SharePath warns that the share your project expects at `/Volumes/Media` is now at `/Volumes/Media-1`.

## Get started

**macOS 14 or later · Apple silicon and Intel**

1. [Download SharePath 0.1.2 for macOS](https://github.com/delarc0/sharepath/releases/download/v0.1.2/SharePath-0.1.2-macos.dmg) and open the disk image.
2. Drag `SharePath.app` to Applications and open it.
3. Click the **drive icon** in the menu bar. Use **Check again** during a normal file copy to see which connection carried traffic.

The [release](https://github.com/delarc0/sharepath/releases/latest) includes the signed, Apple-notarized app and CLI. SharePath takes a fresh reading each time you open the menu.

<details>
<summary>Build from source with Xcode and Swift 6</summary>

Clone the repository or choose **Code → Download ZIP**. There are no external Swift packages. Open Terminal in the source folder to try the demo without a NAS.

```sh
swift run sharepath --demo
```

Build both tools and open the menu bar app.

```sh
./scripts/package.sh
open dist/SharePath.app
```

</details>

## Check a project

1. Mount the shares you need in Finder. Choose **Paths → Show local paths** to check their names.
2. Once everything is in place, choose **Paths → Remember current paths…** and confirm.
3. After waking your Mac or switching docks, open SharePath before opening the project. It checks each saved path, server, account and share.

A numbered name alone is fine. SharePath flags a numbered copy only when the original is also mounted and the server, account and share match. Extra shares are allowed. If you change your setup on purpose, remember the new layout to replace the old one.

## Use the CLI

Open Terminal in the disk image’s `CLI` folder, or in `dist` if you built from source. Copy `sharepath` to a directory on your `PATH` to keep using it after ejecting the disk image. Run `./sharepath` to check every mounted SMB share. To require specific mount points before starting a job, substitute your own paths below.

```sh
./sharepath \
  --expect /Volumes/Media \
  --expect "/Volumes/Project Files"
```

- `--expect PATH` checks for an SMB mount at that exact path. Repeat as needed.
- `--remember` saves the current healthy mounts for both tools. `--forget` clears the saved comparison.
- `--json` prints a redacted report for scripts. Try `./sharepath --demo --json` first.
- `--paths` adds local paths to the text report. Keep this output private.

**Exit codes** are `0` for a clean check, `1` for a mount or path issue and `2` for invalid input or a failed inspection. An empty mount table passes unless you expected or remembered a share. Unknown traffic alone never fails a check.

## Read the results

| Reading | What it means |
| --- | --- |
| Responding | macOS answered a filesystem status check for the same mount. Individual files could still be inaccessible. |
| Active channel | macOS reports an active SMB connection. Several channels can share one physical link. |
| 10 Gb/s link | The Ethernet link rating. Actual transfer speed depends on the rest of the system. |
| No traffic observed | Matching socket counters stayed flat during the sample. Try again during a copy. |
| Traffic unknown | SharePath couldn't match the mount to a stable IPv4 connection. Mount and path checks still work. |

If Finder mounted the share by name, SharePath can't match that name to the numeric addresses in the traffic sample. For traffic readings, use **Finder → Go → Connect to Server** (⌘K) the next time you connect. Enter the server's IPv4 address, for example `smb://192.0.2.8/Media`. Leave active transfers alone. If you remembered this share by name, the new address will count as a different server.

<details>
<summary>How the traffic sample works</summary>

SharePath reads the local mount table, checks each SMB filesystem and asks `smbutil` for channel details. If the channel report is unavailable or takes too long, the mount checks still work. Try the CLI if the menu shows missing channel details.

After the mount checks, SharePath takes two `nettop` readings about a second apart. It compares counters for matching TCP connections to numeric IPv4 servers on port 445. Hostname-only mounts, IPv6, tunnels and connections that change mid-sample can give an unknown result.

The sample includes background traffic to the same server. It cannot attribute bytes to a particular app, file or share. SharePath starts no test transfer. A filesystem status check can cause normal SMB metadata traffic.

</details>

## Privacy

**Preview** shows the text that **Copy redacted report** puts on the clipboard. The default text and JSON reports use numbered shares and servers. They omit paths, accounts, addresses, interface names and exact byte counters. Review the report before posting it.

<details>
<summary>See a redacted report in the app</summary>

<p align="center">
  <img src="Docs/Images/preview.png" width="428" alt="The report preview lists three numbered shares on server 1, Ethernet and Wi-Fi channel counts, and a coarse traffic estimate.">
</p>

</details>

Local paths hide again when the menu closes. Remembered paths and identities are stored as salted hashes in local preferences. Reports include comparison results without the saved hashes. SharePath never reads your Keychain, browses folders, mounts or ejects disks, changes network settings or uploads reports.

If you spot a privacy leak or another security issue, [report it privately](SECURITY.md).

## Contributing

Have a NAS or a dock that behaves differently? A short report with your macOS version, NAS family and what you expected helps us reproduce it. See [contributing](CONTRIBUTING.md) for safe examples and local checks.

[Build and release notes](Docs/Release.md) · [MIT license](LICENSE)
