#!/usr/bin/env bash
# Install the `ocr` (Open Code Review) release binary into bin/ — gitignored,
# per-platform, same convention as build-sgrep.sh.
#
#   ./shell/get-ocr.sh                 # pin below
#   OCR_VERSION=v1.14.0 ./shell/get-ocr.sh
#   OCR_CHECK=0 ./shell/get-ocr.sh     # skip checksum (NOT recommended)
#
# Why a pinned download instead of `npm i -g @alibaba-group/open-code-review`:
# the npm wrapper auto-updates itself in the background every ~18 min unless
# OCR_NO_UPDATE is set, which is not something a shared dev container wants.
# The static Go binary has no self-update path, needs no Node, and is
# checksum-verifiable. It's the same artifact the npm package downloads.
#
# Delegation mode (`ocr delegate …`) needs no LLM provider config at all, so
# this install alone is enough for the ocr-review skill to work in every dev
# container. Native mode (`ocr review`) needs a provider — see the skill.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
version="${OCR_VERSION:-v1.13.11}"
dest="${OCR_INSTALL_DIR:-$here/bin}"
check="${OCR_CHECK:-1}"

os="$(uname -s | tr '[:upper:]' '[:lower:]')"
arch="$(uname -m)"
case "$os" in linux) ;; *) echo "get-ocr.sh: unsupported OS '$os' (macOS users can brew install open-code-review)" >&2; exit 1 ;; esac
case "$arch" in
  x86_64|amd64) asset="opencodereview-linux-amd64" ;;
  aarch64|arm64) asset="opencodereview-linux-arm64" ;;
  *) echo "get-ocr.sh: unsupported arch '$arch'" >&2; exit 1 ;;
esac

base="https://github.com/alibaba/open-code-review/releases/download/$version"
mkdir -p "$dest"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

echo "downloading $asset $version (~62 MB)"
curl -fsSL --retry 3 -o "$tmp/ocr" "$base/$asset"

if [ "$check" = 1 ]; then
  curl -fsSL --retry 3 -o "$tmp/sha256sum.txt" "$base/sha256sum.txt"
  expected="$(awk -v a="$asset" '$2==a || $1==a {print $1}' "$tmp/sha256sum.txt" | head -1)"
  if [ -z "$expected" ]; then
    echo "get-ocr.sh: $asset not found in sha256sum.txt — wrong version tag?" >&2
    exit 1
  fi
  actual="$(sha256sum "$tmp/ocr" | cut -d' ' -f1)"
  [ "$actual" = "$expected" ] || { echo "get-ocr.sh: CHECKSUM MISMATCH expected=$expected actual=$actual" >&2; exit 1; }
  echo "checksum verified: $actual"
else
  echo "WARNING: OCR_CHECK=0 — installed without verifying the checksum" >&2
fi

install -m 755 "$tmp/ocr" "$dest/ocr"
echo "installed: $dest/ocr"
"$dest/ocr" version
