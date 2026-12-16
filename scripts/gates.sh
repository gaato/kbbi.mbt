#!/usr/bin/env bash
# Runs the checks of AGENTS.md; CI and the toolchain canary run this script, so
# the three cannot drift. Run `moon fmt` first: this only checks formatting.
set -euo pipefail
cd "$(dirname "$0")/.."

run() { echo "+ $*"; "$@"; }

# The command and the User-Agent name the version in moon.mod.
version="$(sed -nE 's/^version = "(.*)"$/\1/p' moon.mod)"
grep -Fq "let version : String = \"$version\"" cmd/kbbi/cli.mbt || {
  echo "cmd/kbbi/cli.mbt: version does not equal $version from moon.mod" >&2
  exit 1
}
grep -Fq "let version : String = \"$version\"" lookup.mbt || {
  echo "lookup.mbt: version does not equal $version from moon.mod" >&2
  exit 1
}
# Select this module's two packages explicitly: a local moon.work may also
# contain dependencies whose tests and generated interfaces we do not own.
run moon fmt --check . cmd/kbbi
run moon check --target wasm --deny-warn . cmd/kbbi
run moon test --target wasm . cmd/kbbi
run moon build --target wasm . cmd/kbbi
run moon check --target native --deny-warn . cmd/kbbi
run moon test --target native . cmd/kbbi
run moon build --target native . cmd/kbbi
run moon check --target js --deny-warn .
run moon test --target js --package gaato/kbbi
run moon build --target js .
run moon run scripts/docs_audit.mbtx
run moon info . cmd/kbbi
# Only meaningful in CI: in a jj working copy `git diff` compares against the
# parent change, so uncommitted edits would look stale. Set CHECK_MBTI=1 to
# enforce locally.
if [ "${CI:-}" = true ] || [ "${CHECK_MBTI:-}" = 1 ]; then
  # Nightly changed just the generated banner. Keep the pinned check exact
  # and compare every declaration even when the compiler is different.
  compiler=$(moonc -v)
  diff_opts=()
  if [[ $compiler != "v$(<moonbit-version) "* ]]; then
    diff_opts+=("-I^// Generated (using \`moon info\`|file), DON'T EDIT IT$")
  fi
  git diff --exit-code "${diff_opts[@]}" -- '*.mbti' || {
    echo "pkg.generated.mbti is stale: run 'moon info' and commit" >&2
    exit 1
  }
fi
echo "gates: OK"
