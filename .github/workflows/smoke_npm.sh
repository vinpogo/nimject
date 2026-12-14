#!/usr/bin/env bash
# Installs a packed @vingy/nimject into a scratch repository, starts it, and
# files a task with it.
#
#   .github/workflows/smoke_npm.sh <path to vingy-nimject-*.tgz>

set -euo pipefail

tarball="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
# npm is a Windows program there, and does not read MSYS paths.
if command -v cygpath > /dev/null; then tarball="$(cygpath -w "$tarball")"; fi

cd "$(mktemp -d)"
git init -q
echo '{"name": "smoke", "private": true}' > package.json
npm install --no-audit --no-fund "$tarball"
if command -v nimject > /dev/null; then
  echo "nimject is on PATH, so the smoke test would not run the package" >&2
  exit 1
fi

# The binary must say the version the package carries: both come from the
# same release commit.
expected="$(node -p 'require("./node_modules/@vingy/nimject/package.json").version')"
actual="$(npx --no-install nimject version | tr -d '\r')"
if [ "$actual" != "$expected" ]; then
  echo "the binary says version '$actual', the package '$expected'" >&2
  exit 1
fi

npx --no-install nimject init
id="$(npx --no-install nimject add "Smoke test" | tail -n 1 | tr -d '\r')"
if [ ! -f ".tasks/$id-smoke-test.md" ]; then
  echo "nimject add said '$id', but .tasks/$id-smoke-test.md is not there" >&2
  ls -la .tasks >&2
  exit 1
fi
