# Building a Mac release

Run `swift test`, `./scripts/smoke.sh` and `./scripts/package.sh`. The output under `dist/` contains a universal CLI, a native menu-bar app and a ZIP with both. This builds locally with ad hoc signing by default. It neither uploads nor installs anything.

## Public release

Set `SIGN_IDENTITY` to your Developer ID Application identity and store notarization credentials in a Keychain profile. Keep credentials outside the repository. Update the version and download links before building. The ZIP is an intermediate archive for Apple. Distribute the signed disk image so the standalone CLI travels with a stapled ticket.

1. Run `./scripts/package.sh` with the signing identity exported. Check the version and secure timestamps on the app and CLI.
2. Submit the ZIP with `xcrun notarytool submit` using your Keychain profile and `--wait`. Review the log and confirm acceptance for both binaries on both architectures.
3. Run `xcrun stapler staple dist/SharePath.app`, then `./scripts/dmg.sh`. The latter builds and signs a disk image without uploading it.
4. Submit the DMG to the notary service as well. After acceptance, staple the DMG and validate both tickets with `xcrun stapler validate`. Generate the SHA-256 checksum from the final stapled DMG.
5. Check the downloaded disk image with Gatekeeper, mount it read-only and test both the menu and the CLI on a clean Mac. Publish the DMG and its checksum under the matching `v` tag.

For a Homebrew tap, run `./scripts/formula.sh owner/repository` with the final DMG in `dist/`. Save its output as `Formula/sharepath.rb` in the tap. Verify a fresh install and run the formula test. The formula installs the CLI only.

## Manual checks

Open the installed menu, wait for a result and select Preview. Dismiss and reopen it. Verify the panel returns to the summary and samples again without pressing Check Again. Repeat with Show local paths enabled and verify the paths disappear on reopen.

Check an idle share, an ordinary copy, a missing expected mount, a volume with a legitimate numeric suffix and a name containing spaces or Unicode. Test a second NAS and macOS version. Do not publish real mount tables, private baseline data or screenshots containing original share names.
