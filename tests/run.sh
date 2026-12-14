#!/usr/bin/env bash
# Runs rc's tests: `@rc` on Lute and on neoc (the same code, the same results), and `@rc/simd` on neoc, which loads
# native modules. LUTE and NEOC name the binaries (default: lute and neoc on PATH). `@rc/simd` needs simd_json's
# library at .deps/simd_json.so (.dylib on macOS): see the README's "Develop". RC_NATIVE=0 skips it, on Windows only,
# where native modules aren't supported.
set -eu
cd "$(dirname "$0")/.."
LUTE="${LUTE:-lute}"
NEOC="${NEOC:-neoc}"

echo "== Lute: @rc"
"$LUTE" run tests/rc.test.luau std
echo "== neoc: @rc"
"$NEOC" run --allow @lute/fs,@lute/process,@lute/system tests/rc.test.luau std
if [ "${RC_NATIVE:-1}" = 0 ]; then echo "== neoc: @rc/simd skipped (RC_NATIVE=0)"; exit 0; fi
echo "== neoc: @rc/simd"
"$NEOC" run --allow simd_json,@lute/fs,@lute/process,@lute/system tests/rc.test.luau simd
