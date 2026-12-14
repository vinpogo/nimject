# Every script of the repository. Run `just` to list them.
# Recipes expect the dev shell's tools: a terminal where direnv has loaded `.envrc`,
# or `nix develop`.

set shell := ["bash", "-euo", "pipefail", "-c"]

# List the recipes
default:
    @just --list --unsorted

# Fetch the locked dependencies and write nimble.paths for plain `nim`
setup:
    nimble setup -y

version := `sed -n 's/^version *= *"\(.*\)"$/\1/p' nimject.nimble`

# Build ./nimject
build:
    nim c --hints:off -d:NimblePkgVersion={{ version }} -o:nimject src/nimject.nim

# Build ./nimject, then run every test suite, or only those given; fails when any suite fails
test *suites: build
    #!/usr/bin/env bash
    set -uo pipefail
    suites=({{ if suites == "" { "tests/test_*.nim" } else { suites } }})
    failed=()
    for suite in "${suites[@]}"; do
      echo "== $suite"
      nim c -r --hints:off --verbosity:0 --path:src "$suite" || failed+=("$suite")
    done
    if ((${#failed[@]})); then
      printf 'failed: %s\n' "${failed[@]}" >&2
      exit 1
    fi

# Format the Nim and Nix sources
fmt:
    nph src tests
    nix fmt flake.nix

# Fail if a source is not formatted
fmt-check:
    nph --check src tests
    nix fmt -- --check flake.nix

# Build the package with nix, which runs every suite again in the sandbox, and check the pins
nix-check:
    nix flake check

# Everything a commit should pass
ci: fmt-check test build

# Release with nimver: bump the version, write the changelog, commit and tag
bump *arguments:
    nimver bump {{ arguments }}

# Remove build output
clean:
    rm -f nimject
    rm -rf dist result nimcache
    find tests -maxdepth 1 -type f -name 'test_*' ! -name '*.nim' -delete
