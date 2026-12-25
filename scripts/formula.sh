#!/bin/bash
# Print a formula for the final release artifact after signing and notarization.
set -euo pipefail
cd "$(dirname "$0")/.."
repo="${1:-}"
[[ "$repo" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] || { echo "Expected owner/repository" >&2; exit 2; }
version="$(dist/sharepath --version)"
archive="SharePath-$version-macos.dmg"
digest="$(shasum -a 256 "dist/$archive" | cut -d' ' -f1)"
cat <<RUBY
class Sharepath < Formula
  desc "Check SMB paths, responsiveness and network traffic on a Mac"
  homepage "https://github.com/$repo"
  url "https://github.com/$repo/releases/download/v$version/$archive"
  version "$version"
  sha256 "$digest"
  license "MIT"
  depends_on macos: :sonoma

  def install
    bin.install "CLI/sharepath"
  end

  test do
    assert_match "SMB shares responding", shell_output("#{bin}/sharepath --demo")
  end
end
RUBY
