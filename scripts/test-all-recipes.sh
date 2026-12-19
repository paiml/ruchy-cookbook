#!/usr/bin/env bash
# Test all recipes in the cookbook
# Part of EXTREME TDD quality system

set -euo pipefail

CYAN='\033[0;36m'
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
NC='\033[0m' # No Color

# Fail closed: without ruchy no recipe can pass, so refuse to run at all.
if ! command -v ruchy >/dev/null 2>&1; then
    echo -e "${RED}❌ Error: ruchy not installed (fail-closed)${NC}" >&2
    exit 1
fi

echo -e "${CYAN}🧪 Testing All Recipes${NC}"
echo "======================="
echo ""

total=0
passed=0
failed=0

# Find all recipe directories
for recipe_dir in recipes/ch*/recipe-*/; do
    if [ ! -d "$recipe_dir" ]; then
        continue
    fi

    total=$((total + 1))
    recipe_name=$(basename "$(dirname "$recipe_dir")")/$(basename "$recipe_dir")

    echo -e "${CYAN}Testing: $recipe_name${NC}"

    # Pass only on exit 0 AND positive evidence in the real output: a "Passed: N" line in the
    # Test Results block with N >= 1 (ruchy counts test files there). Exit 0 with no count fails.
    if out="$(cd "$recipe_dir" && ruchy test 2>&1)"; then
        rc=0
    else
        rc=$?
    fi
    printf '%s\n' "$out"
    passed_n="$(printf '%s\n' "$out" | awk '/^[[:space:]]*Passed:[[:space:]]*[0-9]+[[:space:]]*$/ { n = $2; c++ } END { print (c == 1 ? n : 0) }')"
    if [ "$rc" -eq 0 ] && [ "$passed_n" -ge 1 ]; then
        echo -e "${GREEN}✅ PASSED${NC}"
        passed=$((passed + 1))
    else
        echo -e "${RED}❌ FAILED${NC}"
        failed=$((failed + 1))
    fi

    echo ""
done

# Anti-vacuity: a run that found no recipes proves nothing and must not pass.
if [ "$total" -eq 0 ]; then
    echo -e "${RED}❌ FAILED: No recipes found (anti-vacuity gate)${NC}" >&2
    exit 1
fi

# Summary
echo "======================="
echo -e "${CYAN}Test Summary${NC}"
echo "======================="
echo "Total:  $total"
echo -e "${GREEN}Passed: $passed${NC}"

if [ $failed -gt 0 ]; then
    echo -e "${RED}Failed: $failed${NC}"
    exit 1
else
    echo -e "${GREEN}Failed: 0${NC}"
    echo ""
    echo -e "${GREEN}✅ All tests passed!${NC}"
    exit 0
fi
