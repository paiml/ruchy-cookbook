#!/usr/bin/env bash
set -euo pipefail

RUCHY="${RUCHY:-ruchy}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RECIPES="${1:-$ROOT/recipes}"

verify_dir() {
  local dir="$1"
  local count=0
  local f got want
  local files=()

  # every depth: a listing in a subfolder is verified like one on top
  mapfile -d '' files < <(find -L "$dir" -name '*.ruchy' -print0 | sort -z)

  for f in "${files[@]}"; do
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

# every chapter link in SUMMARY.md names a file; mdbook does not read HTML comments
check_links() {
  local src="$1"
  local links f missing=0
  # only what mdbook surely does not read is removed: a comment that starts a line
  # (up to 3 spaces) and ends on it, or one over several lines from column 0 in a
  # file without a code fence or other HTML. A link may close on the next line.
  links=$(perl -0pe '$long = /```|~~~|<(?!!--)/ ? qr/(?!)/ : qr/^<!--(?:-?>|(?s:.*?)-->)/m;
    s/$long|^ {0,3}<!--(?:-?>|.*?-->)//gm' "$src/SUMMARY.md" |
    grep -oP '\]\(\K[^)#]+?(?=\s*[)#]|\s*$|\s+["\x27(])' || true)
  if ! grep -q '\.md$' <<<"$links"; then
    echo "FAIL: no chapter links found in $src/SUMMARY.md" >&2
    return 1
  fi
  while IFS= read -r f; do
    if [ ! -f "$src/$f" ]; then
      echo "FAIL: broken link: $f" >&2
      missing=1
    fi
  done <<<"$links"
  return "$missing"
}

# mdbook's own link rule, over the whole page: an escaped link is text, any other
# include, rustdoc_include or playground reads a file next to the page.
# Not checked: the anchor or line range after the colon.
check_includes() {
  local src="$1"
  local md link target found=0 missing=0
  local words=()
  while IFS= read -r -d '' md; do
    while IFS= read -r -d '' link; do
      case "$link" in \\*) continue ;; esac
      link=${link#*\#}
      IFS=$' \t\n\r\f\v' read -r -d '' -a words <<<"${link%??}" || true
      [ "${#words[@]}" -ge 2 ] || continue
      case "${words[0]}" in
        include | rustdoc_include) target=${words[1]%%:*} ;;
        playground | playpen) target=${words[1]} ;; # mdbook keeps the colon here
        *) continue ;;
      esac
      found=$((found + 1))
      if [ ! -f "$(dirname "$md")/$target" ]; then
        echo "FAIL: missing include in $md: ${words[1]}" >&2
        missing=1
      fi
    done < <(grep -Pzo '\\\{\{#.*\}\}|\{\{\s*#[a-zA-Z0-9_]+\s+[^}]+\}\}' "$md" || true)
  done < <(find -L "$src" -name '*.md' -print0)
  if [ "$found" -eq 0 ]; then
    echo "FAIL: no include found under $src" >&2
    return 1
  fi
  echo "checked $found include targets"
  return "$missing"
}

check_book() {
  check_links "$1" && check_includes "$1"
}

# planted <dir> <pass|fail> <case> <SUMMARY.md text> <page text>
planted() {
  local got=pass
  mkdir -p "$1/sub"
  printf '%s\n' "$4" >"$1/SUMMARY.md"
  printf '%s\n' "$5" >"$1/sub/page.md"
  check_book "$1" >/dev/null 2>&1 || got=fail
  if [ "$got" != "$2" ]; then
    echo "SELF-TEST FAIL: $3 must $2" >&2
    return 1
  fi
}

self_test_book() {
  local d="$1"
  local toc='- [P](sub/page.md)' inc='{{#include page.md}}' nl=$'\n'
  planted "$d" pass "known good book" "$toc" "$inc" || return 1
  planted "$d" fail "no chapter link" "" "$inc" || return 1
  planted "$d" fail "no include at all" "$toc" "text" || return 1
  planted "$d" fail "missing target, space form" "$toc" "$inc$nl{{ #include gone}}" || return 1
  planted "$d" fail "missing target in a subfolder page" "$toc" "{{#include gone}}" || return 1
  planted "$d" pass "escaped include of no file" "$toc" "$inc$nl\\{{#include gone}}" || return 1
  planted "$d" fail "link to .mdx beside .md" "$toc$nl- [Q](sub/page.mdx)" "$inc" || return 1
  planted "$d" pass "links in comments" "$toc$nl<!-- [a](gone.md) -->$nl<!--${nl}[b](gone.md)$nl-->" "$inc" || return 1
  planted "$d" fail "link behind a stray comment opener" "[P](sub/page.md)$nl${nl}text <!-- open$nl$nl- [Q](gone.md)$nl$nl<!-- c -->" "$inc" || return 1
  planted "$d" fail "link behind an opener in a fence" "$toc$nl$nl\`\`\`$nl<!--$nl\`\`\`$nl$nl- [Q](gone.md)$nl<!-- c -->" "$inc" || return 1
  planted "$d" fail "link behind an opener in a list item" "$toc$nl  <!--$nl- [Q](gone.md)$nl<!-- c -->" "$inc" || return 1
  planted "$d" fail "link closed on the next line" "$toc$nl- [Q](gone.md$nl)" "$inc"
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
  mkdir "$tmp/sub"
  printf 'def main : Int := 1\n' > "$tmp/sub/uncovered.ruchy"
  if verify_dir "$tmp" >/dev/null 2>&1; then
    echo "SELF-TEST FAIL: listing without .out in a subfolder must fail" >&2
    return 1
  fi
  rm -r "$tmp/r01_vec_sum.ruchy" "$tmp/r01_vec_sum.out" "$tmp/sub"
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
  self_test_book "$tmp/book" || return 1
  echo "SELF-TEST PASS"
}

if [ "${1:-}" = "--self-test" ]; then
  self_test
else
  check_book "$ROOT/src"
  verify_dir "$RECIPES"
  unit_tests "$RECIPES/r05_unit_tests.ruchy"
fi
