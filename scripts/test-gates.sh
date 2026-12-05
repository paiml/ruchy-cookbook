#!/usr/bin/env bash
# RED/GREEN test suite for ruchy-cookbook gate scripts and Makefile (fail-closed, anti-vacuity, --self-test).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-cookbook-gate-tests.XXXXXX")"
cleanup() {
    case "${WORK_DIR:-}" in
        ""|"/"|"/tmp"|"/home"|"/root") return 0 ;;
    esac
    if [ -d "$WORK_DIR" ]; then
        rm -rf "${WORK_DIR:?}"
    fi
}
trap cleanup EXIT

PASSED=0
FAILED=0

assert_fails() {
    local label="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        echo "FAIL: expected non-zero exit for: $label"
        FAILED=$((FAILED + 1))
    else
        echo "PASS: $label"
        PASSED=$((PASSED + 1))
    fi
}

assert_passes() {
    local label="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        echo "PASS: $label"
        PASSED=$((PASSED + 1))
    else
        echo "FAIL: expected exit 0 for: $label"
        FAILED=$((FAILED + 1))
    fi
}

# 1. Makefile fail-closed checks when required tools are absent from PATH
MIN_PATH="/usr/bin:/bin"
assert_fails "Makefile test fails closed when ruchy is missing" \
    env PATH="$MIN_PATH" make -C "$REPO_ROOT" test
assert_fails "Makefile coverage fails closed when ruchy is missing" \
    env PATH="$MIN_PATH" make -C "$REPO_ROOT" coverage
assert_fails "Makefile mutation-test fails closed when cargo-mutants is missing" \
    env PATH="$MIN_PATH" make -C "$REPO_ROOT" mutation-test
assert_fails "Makefile pmat-analyze fails closed when pmat is missing" \
    env PATH="$MIN_PATH" make -C "$REPO_ROOT" pmat-analyze

# 2. test-all-recipes.sh anti-vacuity (0 recipes MUST fail)
EMPTY_WS="$WORK_DIR/empty_ws"
mkdir -p "$EMPTY_WS/recipes"
assert_fails "test-all-recipes.sh rejects 0 recipes (anti-vacuity)" \
    bash -c 'cd "$1" && bash "$2"' _ "$EMPTY_WS" "$REPO_ROOT/scripts/test-all-recipes.sh"

# 3. test-all-recipes.sh accepts real ruchy test pass (no cargo 'test result: ok' false negative)
GOOD_WS="$WORK_DIR/good_ws"
mkdir -p "$GOOD_WS/recipes/ch01/recipe-001/tests"
cat > "$GOOD_WS/recipes/ch01/recipe-001/tests/unit_tests.ruchy" <<'EOF'
@test("addition works")
fun test_addition() {
    assert_eq(1 + 1, 2, "1 + 1 should equal 2")
}
EOF
assert_passes "test-all-recipes.sh passes on valid ruchy test recipe" \
    bash -c 'cd "$1" && bash "$2"' _ "$GOOD_WS" "$REPO_ROOT/scripts/test-all-recipes.sh"

# 4. test-all-recipes.sh --self-test
TAR_ST_OUT="$(bash "$REPO_ROOT/scripts/test-all-recipes.sh" --self-test 2>&1 || true)"
if bash "$REPO_ROOT/scripts/test-all-recipes.sh" --self-test >/dev/null 2>&1 \
    && printf '%s\n' "$TAR_ST_OUT" | grep -q "test-all-recipes self-test: PASS"; then
    echo "PASS: test-all-recipes.sh --self-test passes"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: test-all-recipes.sh --self-test failed"
    FAILED=$((FAILED + 1))
fi

# 5. coverage.sh anti-vacuity (0 recipes MUST fail)
assert_fails "coverage.sh rejects 0 recipes (anti-vacuity)" \
    bash -c 'cd "$1" && bash "$2"' _ "$EMPTY_WS" "$REPO_ROOT/scripts/coverage.sh"

# 6. coverage.sh must fail when any recipe fails coverage (even if another recipe has 95%)
MIXED_WS="$WORK_DIR/mixed_ws"
MOCK_BIN="$WORK_DIR/mock_bin"
mkdir -p "$MIXED_WS/recipes/ch01/recipe-001" "$MIXED_WS/recipes/ch01/recipe-002" "$MOCK_BIN"
cat > "$MOCK_BIN/ruchy" <<'EOF'
#!/usr/bin/env bash
case "$PWD" in
    *recipe-001) echo "Coverage: 95.0%"; exit 0 ;;
    *) echo "error: parse failure" >&2; exit 1 ;;
esac
EOF
chmod +x "$MOCK_BIN/ruchy"
assert_fails "coverage.sh fails when 1 of 2 recipes fails coverage" \
    bash -c 'cd "$1" && PATH="$2:$PATH" bash "$3"' _ "$MIXED_WS" "$MOCK_BIN" "$REPO_ROOT/scripts/coverage.sh"

# 7. coverage.sh writes report to docs/quality/coverage-reports/ and leaves no coverage_output.txt cruft
OK_WS="$WORK_DIR/ok_ws"
mkdir -p "$OK_WS/recipes/ch01/recipe-001"
assert_passes "coverage.sh passes when all recipes meet >=85% coverage" \
    bash -c 'cd "$1" && PATH="$2:$PATH" bash "$3"' _ "$OK_WS" "$MOCK_BIN" "$REPO_ROOT/scripts/coverage.sh"
if [ -f "$OK_WS/docs/quality/coverage-reports/ch01-recipe-001.txt" ] \
    && [ ! -e "$OK_WS/recipes/ch01/recipe-001/coverage_output.txt" ]; then
    echo "PASS: coverage.sh saves report to docs/quality/coverage-reports/ without recipe cruft"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: coverage.sh missed report file or left coverage_output.txt cruft"
    FAILED=$((FAILED + 1))
fi

# 8. coverage.sh --self-test
COV_ST_OUT="$(bash "$REPO_ROOT/scripts/coverage.sh" --self-test 2>&1 || true)"
if bash "$REPO_ROOT/scripts/coverage.sh" --self-test >/dev/null 2>&1 \
    && printf '%s\n' "$COV_ST_OUT" | grep -q "coverage self-test: PASS"; then
    echo "PASS: coverage.sh --self-test passes"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: coverage.sh --self-test failed"
    FAILED=$((FAILED + 1))
fi

echo ""
echo "Cookbook gate test summary: $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
