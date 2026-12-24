#!/usr/bin/env bash
set -euo pipefail

RUCHY="${RUCHY:-ruchy}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RECIPES="${1:-$ROOT/recipes}"

verify_dir() {
  local dir="$1"
  local count=0
  local f got want

  for f in "$dir"/*.ruchy; do
    if [ ! -e "$f" ]; then
      continue
    fi
    count=$((count + 1))
    # explicit return: set -e is off when the self-test calls this from `if`
    "$RUCHY" check "$f" >/dev/null || return 1
    got=$("$RUCHY" run "$f") || return 1
    if [ ! -f "${f%.ruchy}.out" ]; then
      echo "FAIL: missing ${f%.ruchy}.out" >&2
      return 1
    fi
    want=$(cat "${f%.ruchy}.out")
    if [ "$got" != "$want" ]; then
      echo "FAIL: $f: got '$got', want '$want'" >&2
      return 1
    fi
  done

  if [ "$count" -eq 0 ]; then
    echo "FAIL: zero .ruchy files in $dir (anti-vacuity)" >&2
    return 1
  fi

  echo "OK: verified $count recipes in $dir"
}

unit_tests() {
  if [ ! -f "$1" ]; then
    echo "FAIL: missing $1 (needed for ruchy test)" >&2
    return 1
  fi
  "$RUCHY" test "$1" >/dev/null
}

self_test() {
  local tmp
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' RETURN

  if verify_dir "$tmp" 2>/dev/null; then
    echo "SELF-TEST FAIL: empty dir must fail" >&2
    return 1
  fi
  # positive control: without it, a missing or broken ruchy passes every case below
  cp "$ROOT/recipes/r01_vec_sum.ruchy" "$ROOT/recipes/r01_vec_sum.out" "$tmp/"
  if ! verify_dir "$tmp" >/dev/null; then
    echo "SELF-TEST FAIL: known good recipe must pass (RUCHY=$RUCHY)" >&2
    return 1
  fi
  rm "$tmp/r01_vec_sum.ruchy" "$tmp/r01_vec_sum.out"
  printf 'def main : Int := 1\n' > "$tmp/bad.ruchy"
  printf '2\n' > "$tmp/bad.out"
  if verify_dir "$tmp" 2>/dev/null; then
    echo "SELF-TEST FAIL: wrong output must fail" >&2
    return 1
  fi
  printf 'def main : Int := (\n' > "$tmp/bad.ruchy"
  if verify_dir "$tmp" 2>/dev/null; then
    echo "SELF-TEST FAIL: syntax error must fail" >&2
    return 1
  fi
  echo "SELF-TEST PASS"
}

if [ "${1:-}" = "--self-test" ]; then
  self_test
else
  verify_dir "$RECIPES"
  unit_tests "$RECIPES/r05_unit_tests.ruchy"
fi
