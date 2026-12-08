#!/usr/bin/env bash
# Runs rc's tests: `@rc` on Lute and on neoc (the same code, the same results), and `@rc/simd` on neoc, which loads
# native modules. LUTE and NEOC name the binaries (default: lute and neoc on PATH).
#
# `@rc/simd` reads JSON with simd_json: this fetches simd_json's v0.1.0 release for this machine, checks it against the
# release's .sha256, and the root .luaurc's simd_json alias points at it.
set -eu
cd "$(dirname "$0")/.."
LUTE="${LUTE:-lute}"
NEOC="${NEOC:-neoc}"

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) triple=x86_64-unknown-linux-gnu; ext=so ;;
  Linux-aarch64) triple=aarch64-unknown-linux-gnu; ext=so ;;
  Darwin-arm64) triple=aarch64-apple-darwin; ext=dylib ;;
  *) echo "no simd_json build for $(uname -s)-$(uname -m)" >&2; exit 1 ;;
esac
if [ ! -f ".deps/simd_json.$ext" ]; then
  base=https://github.com/flying-dice/neoc-vnd-simd-json/releases/download/v0.1.0
  archive="neoc-simd_json-0.1.0-$triple.tar.gz"
  mkdir -p .deps
  curl -fsSL -o ".deps/$archive" "$base/$archive"
  curl -fsSL -o ".deps/$archive.sha256" "$base/$archive.sha256"
  [ "$(shasum -a 256 ".deps/$archive" | cut -d' ' -f1)" = "$(cut -d' ' -f1 ".deps/$archive.sha256")" ] \
    || { echo "simd_json archive does not match its .sha256" >&2; exit 1; }
  tar xzf ".deps/$archive" -C .deps "neoc-simd_json.$ext"
  mv ".deps/neoc-simd_json.$ext" ".deps/simd_json.$ext"
fi

echo "== Lute: @rc"
"$LUTE" run tests/rc.test.luau std
echo "== neoc: @rc"
"$NEOC" run --allow @lute/fs,@lute/process,@lute/system tests/rc.test.luau std
echo "== neoc: @rc/simd"
"$NEOC" run --allow simd_json,@lute/fs,@lute/process,@lute/system tests/rc.test.luau simd
