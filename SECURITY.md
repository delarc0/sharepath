# SharePath security policy

[Report a vulnerability privately on GitHub](https://github.com/delarc0/sharepath/security/advisories/new) after signing in. Keep suspected vulnerabilities and privacy leaks out of public issues and pull requests. If you're unsure, report privately.

Examples include a real share name appearing in a redacted report, a read-only check changing files on a share, or signs that someone tampered with an official SharePath download.

## Supported versions

Security fixes target the menu bar app and CLI in the [latest stable release](https://github.com/delarc0/sharepath/releases/latest). Older releases do not receive separate patches. You can still report a problem in an older version if you can't safely retest it.

## What to include

- Your SharePath and macOS versions, where you got SharePath, and whether you used the app or CLI.
- The steps that led to the problem, what you expected and what happened. Use invented names such as `storage.example` and `/Volumes/Media`.
- Who could trigger the problem and what they could see or change.

If you spot a leak in **Copy redacted report**, the default CLI output or `--json`, describe which field leaked and replace its value with an example. **Show local paths** and `--paths` display mount paths by design.

Leave out credentials, real network details, saved path data and raw command output. Use demo data for screenshots whenever possible.

## Coordinated disclosure

The maintainer reviews the impact and follows up in the private GitHub report. For confirmed vulnerabilities, please use that thread to coordinate a fix and agree on when to publish the details.
