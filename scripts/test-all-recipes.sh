#!/usr/bin/env bash
# Test all recipes in the cookbook
# Part of EXTREME TDD quality system (fail-closed, anti-vacuous).

set -euo pipefail

CYAN='\033[0;36m'
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m' # No Color

SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"

run_self_test() {
    local st_dir
    st_dir="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-cookbook-tar-selftest.XXXXXX")"
    local st_failed=0

    # 1. Empty recipes directory must fail (anti-vacuity)
    mkdir -p "$st_dir/empty/recipes"
    if (cd "$st_dir/empty" && bash "$SCRIPT_PATH" >/dev/null 2>&1); then
        echo "SELF-TEST FAIL: 0 recipes exited 0" >&2
        st_failed=$((st_failed + 1))
    fi

    # 2. Failing recipe test must exit non-zero
    mkdir -p "$st_dir/fail/recipes/ch01/recipe-001/tests"
    cat > "$st_dir/fail/recipes/ch01/recipe-001/tests/unit_tests.ruchy" <<'EOF'
@test("failing assertion")
fun test_broken() {
    assert_eq(1, 2, "expected failure")
}
EOF
    if (cd "$st_dir/fail" && bash "$SCRIPT_PATH" >/dev/null 2>&1); then
        echo "SELF-TEST FAIL: failing recipe exited 0" >&2
        st_failed=$((st_failed + 1))
    fi

    # 3. Passing recipe test must exit 0
    mkdir -p "$st_dir/pass/recipes/ch01/recipe-001/tests"
    cat > "$st_dir/pass/recipes/ch01/recipe-001/tests/unit_tests.ruchy" <<'EOF'
@test("passing assertion")
fun test_ok() {
    assert_eq(2 + 2, 4, "2 + 2 should equal 4")
}
EOF
    if ! (cd "$st_dir/pass" && bash "$SCRIPT_PATH" >/dev/null 2>&1); then
        echo "SELF-TEST FAIL: valid passing recipe failed" >&2
        st_failed=$((st_failed + 1))
    fi

    case "$st_dir" in
        ""|"/"|"/tmp"|"/home"|"/root") ;;
        *) rm -rf "${st_dir:?}" ;;
    esac

    if [ "$st_failed" -ne 0 ]; then
        echo "test-all-recipes self-test: FAIL ($st_failed assertion(s) failed)" >&2
        return 1
    fi
    echo "test-all-recipes self-test: PASS (3/3 assertions)"
    return 0
}

if [ "${1:-}" = "--self-test" ]; then
    run_self_test
    exit $?
fi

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

shopt -s nullglob
recipe_dirs=(recipes/ch*/recipe-*/)
shopt -u nullglob

for recipe_dir in "${recipe_dirs[@]}"; do
    if [ ! -d "$recipe_dir" ]; then
        continue
    fi

    total=$((total + 1))
    recipe_name="$(basename "$(dirname "$recipe_dir")")/$(basename "$recipe_dir")"

    echo -e "${CYAN}Testing: $recipe_name${NC}"

    if (cd "$recipe_dir" && ruchy test >/dev/null 2>&1); then
        echo -e "${GREEN}✅ PASSED${NC}"
        passed=$((passed + 1))
    else
        echo -e "${RED}❌ FAILED${NC}"
        failed=$((failed + 1))
    fi

    echo ""
done

# Summary
echo "======================="
echo -e "${CYAN}Test Summary${NC}"
echo "======================="
echo "Total:  $total"
echo -e "${GREEN}Passed: $passed${NC}"

if [ "$total" -eq 0 ]; then
    echo -e "${RED}❌ FAILED: 0 recipes found (anti-vacuity gate)${NC}" >&2
    exit 1
fi

if [ "$failed" -gt 0 ]; then
    echo -e "${RED}Failed: $failed${NC}"
    exit 1
else
    echo -e "${GREEN}Failed: 0${NC}"
    echo ""
    echo -e "${GREEN}✅ All tests passed!${NC}"
    exit 0
fi
