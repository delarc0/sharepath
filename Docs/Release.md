# Building a Mac release

Run `swift test`, `./scripts/smoke.sh` and `./scripts/package.sh`. The output under `dist/` contains a universal CLI, a native menu-bar app and a ZIP with both. This builds locally with ad hoc signing by default. It neither uploads nor installs anything.

Before distributing to other Macs, use a Developer ID Application identity via `SIGN_IDENTITY`, sign with a secure timestamp and notarize the archive. Staple the accepted app ticket, recreate the ZIP with the stapled app, original signed CLI and documentation, and verify the downloaded artifacts on a clean Mac. Validate the menu and CLI independently. Keep signing credentials outside the repository.

For a Homebrew tap, use `./scripts/formula.sh owner/repository` with the final ZIP in `dist/`. The generated formula expects the archive under the GitHub release tag matching the version prefixed with v. Save its output as `Formula/sharepath.rb` in the tap. Verify a fresh install and run the formula test. The formula installs the CLI only.

Open the installed menu, wait for a result and select Preview. Dismiss and reopen it. Verify the panel returns to the summary and samples again without pressing Check Again. Repeat with Show local paths enabled and verify the paths disappear on reopen.

Check an idle share, an ordinary copy, a missing expected mount, a volume with a legitimate numeric suffix and a name containing spaces or Unicode. Test a second NAS and macOS version. Do not publish real mount tables, private baseline data or screenshots containing original share names.
